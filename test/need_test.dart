// The need score: how likely the driver wants a usual stop today, and what
// SawAI does with it (speak, defer, stay quiet).

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/need.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/suggest/views.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

final firstFriday = DateTime(2026, 12, 4);

TripRecord drive(int from, int to, DateTime start, int minutes) => TripRecord(
  fromPlace: from,
  toPlace: to,
  start: start,
  end: start.add(Duration(minutes: minutes)),
);

DateTime fridayAt(int week, int hour, int minute) =>
    DateTime(firstFriday.year, firstFriday.month, firstFriday.day + 7 * week, hour, minute);

/// One Friday per letter: `s` stops at the pharmacy, `-` goes straight home.
List<TripRecord> fridays(String pattern) => [
  for (final (week, c) in pattern.split('').indexed)
    if (c == 's') ...[
      drive(campusId, pharmacyId, fridayAt(week, 15, 35), 60),
      drive(pharmacyId, homeId, fridayAt(week, 16, 43), 18),
    ] else
      drive(campusId, homeId, fridayAt(week, 15, 50), 70),
];

final stop = Routine(
  type: RoutineType.stop,
  place: pharmacyId,
  nextPlace: homeId,
  weekdays: const {DateTime.friday},
  minuteOfDay: 16 * 60 + 35,
  typical: const Duration(minutes: 8),
  count: 3,
  lastSeen: fridayAt(2, 16, 35),
);

final plan = Routine(
  type: RoutineType.trip,
  fromPlace: campusId,
  place: homeId,
  weekdays: const {DateTime.friday},
  minuteOfDay: 15 * 60 + 40,
  typical: const Duration(minutes: 70),
  count: 3,
  lastSeen: fridayAt(2, 15, 40),
);

SuggestionRecord told(
  int week, {
  SuggestionResponse? response,
  bool? useful,
  bool held = false,
  int id = 1,
  int stopPlace = pharmacyId,
}) => SuggestionRecord(
  id: id,
  madeAt: fridayAt(week, 15, 10),
  at: campusId,
  stop: stopPlace,
  dest: homeId,
  departAt: fridayAt(week, 15, 35),
  arriveAt: fridayAt(week, 17, 1),
  promised: fridayAt(week, 17, 10),
  dwell: const Duration(minutes: 8),
  weekdays: const {DateTime.friday},
  response: response,
  useful: useful,
  held: held,
);

/// The score on the Friday after [pattern].
Need needAfter(String pattern, {List<SuggestionRecord> past = const [], List<TripRecord>? trips}) =>
    needFor(
      stop,
      from: campusId,
      minuteOfDay: plan.minuteOfDay,
      now: fridayAt(pattern.length, 15, 10),
      trips: trips ?? fridays(pattern),
      past: past,
    );

Decision decideAfter(
  String pattern, {
  List<SuggestionRecord> past = const [],
  SuggestRule rule = SuggestRule.need,
}) {
  final trips = fridays(pattern);
  return decide(
    SuggestInput(
      at: campusId,
      now: fridayAt(pattern.length, 15, 15),
      routines: [plan, stop],
      kinds: const {homeId: PlaceKind.home, campusId: PlaceKind.campus},
      trips: trips,
      visits: const [],
      estimates: const [],
      comparison: DriveComparison.from(trips, const []),
      past: past,
      rule: rule,
    ),
  );
}

void main() {
  group('score', () {
    test('three stops in three weeks: 76%', () {
      final n = needAfter('sss');
      expect(n.score, closeTo(0.759, 0.001));
      expect((n.stops, n.days), (3, 3));
    });

    test('recent weeks weigh more than old ones', () {
      expect(needAfter('--ss').score, greaterThan(needAfter('ss--').score));
      // A drive from 4 weeks ago counts half: (0.5 + 1) / (0.5 + 2).
      expect(needAfter('s---', trips: fridays('s')).score, closeTo(0.6, 0.001));
    });

    test('no similar drives: 50%, never a confident score', () {
      final n = needAfter('sss', trips: const []);
      expect(n.score, 0.5);
      expect(n.days, 0);
    });

    test('other days, other times and drives over 8 weeks old don\'t count', () {
      final n = needAfter(
        'sss',
        trips: [
          ...fridays('sss'),
          drive(campusId, homeId, DateTime(2026, 12, 17, 15, 40), 70), // Thursday
          drive(campusId, homeId, fridayAt(1, 12, 0), 70), // noon
          drive(campusId, homeId, DateTime(2026, 10, 23, 15, 40), 70), // 9 weeks ago
          drive(familyId, homeId, fridayAt(1, 15, 40), 25), // from elsewhere
        ],
      );
      expect((n.stops, n.days), (3, 3));
    });

    test('a stop made after another stop still counts; one made after getting home doesn\'t', () {
      final viaCoffee = [
        drive(campusId, coffeeId, fridayAt(0, 15, 35), 20),
        drive(coffeeId, pharmacyId, fridayAt(0, 16, 5), 45),
        drive(pharmacyId, homeId, fridayAt(0, 17, 0), 18),
      ];
      expect(needAfter('s', trips: viaCoffee).stops, 1);
      final fromHome = [
        drive(campusId, homeId, fridayAt(0, 15, 35), 70),
        drive(homeId, pharmacyId, fridayAt(0, 17, 0), 18),
      ];
      expect(needAfter('s', trips: fromHome).stops, 0);
    });

    test('leaving twice on one day counts once', () {
      final n = needAfter(
        's',
        trips: [drive(campusId, campusId, fridayAt(0, 15, 10), 10), ...fridays('s')],
      );
      expect((n.stops, n.days), (1, 1));
    });

    test('"Go straight home" and "not useful" lower it, once each; other answers don\'t', () {
      final base = needAfter('ssss').score;
      double after(SuggestionRecord r) => needAfter('ssss', past: [r]).score;
      final straight = after(told(3, response: SuggestionResponse.straight));
      expect(straight, lessThan(base));
      expect(after(told(3, response: SuggestionResponse.add, useful: false)), straight);
      expect(after(told(3, response: SuggestionResponse.straight, useful: false)), straight);
      expect(after(told(3, response: SuggestionResponse.add, useful: true)), base);
      expect(after(told(3)), base);
      // About another stop.
      expect(after(told(3, response: SuggestionResponse.straight, stopPlace: coffeeId)), base);
    });
  });

  group('decide', () {
    test('a kept habit speaks, a fading one is deferred, a dropped one is quiet', () {
      expect(decideAfter('sss'), isA<Speak>());
      expect(decideAfter('sss--'), isA<Defer>());
      expect(decideAfter('sss-----'), isA<Quiet>());
      expect((decideAfter('sss-----') as Quiet).reason, QuietReason.lowNeed);
    });

    test('a deferred suggestion carries the same promise and its score', () {
      final s = (decideAfter('sss--') as Defer).suggestion;
      expect(s.stop, pharmacyId);
      expect(s.need, inInclusiveRange(deferFrom, speakFrom));
    });

    test('dismissals turn a notification into a deferred card', () {
      expect(decideAfter('sss-'), isA<Speak>());
      expect(
        decideAfter('sss-', past: [told(3, response: SuggestionResponse.straight)]),
        isA<Defer>(),
      );
    });

    test('the fixed rule ignores both', () {
      final d = decideAfter(
        'sss-----',
        past: [told(3, response: SuggestionResponse.straight)],
        rule: SuggestRule.fixed,
      );
      expect(d, isA<Speak>());
      expect((d as Speak).suggestion.need, isNull);
    });
  });

  group('records', () {
    final evening = fridayAt(3, 18, 0);
    test('a deferred suggestion nobody answered gets no "was it useful?"', () {
      expect(told(3).askFeedbackAt(evening), isTrue);
      expect(told(3, held: true).askFeedbackAt(evening), isFalse);
      expect(told(3, held: true, response: SuggestionResponse.add).askFeedbackAt(evening), isTrue);
    });

    test('Home shows the notified suggestion before a newer deferred one', () {
      final now = fridayAt(3, 15, 20);
      final cards = SuggestionCards.at(now, [told(3, id: 2, held: true), told(3)]);
      expect(cards.active!.id, 1);
      expect(SuggestionCards.at(now, [told(3, id: 2, held: true)]).active!.id, 2);
    });
  });

  test('replay: after Maya quits the pharmacy, fewer notifications than the fixed rule', () {
    // Five Fridays with the stop, then five straight home.
    final m = maya(days: 70);
    final quitOn = DateTime(2027, 1, 4);
    final trips = <TripRecord>[];
    for (final t in m.trips) {
      if (t.start.isBefore(quitOn)) {
        trips.add(t);
      } else if (t.toPlace == pharmacyId) {
        trips.add(drive(campusId, homeId, t.start, 70));
      } else if (t.fromPlace != pharmacyId) {
        trips.add(t);
      }
    }
    final visits = [
      for (final (i, t) in trips.indexed)
        Visit(
          placeId: t.toPlace,
          arrive: t.end,
          leave: i + 1 < trips.length ? trips[i + 1].start : null,
          byCar: true,
        ),
    ];
    final data = LearnData(places: const [], visits: visits, trips: trips, daysRecorded: 70);
    ReplayReport run(SuggestRule rule) => replay(data, const [], rule: rule);
    int wrong(List<ReplayCase> cases) =>
        cases.where((c) => !c.madeAt.isBefore(quitOn) && !c.stopped).length;

    final fixed = run(SuggestRule.fixed), need = run(SuggestRule.need);
    // Before quitting, both speak on the same Fridays.
    expect(need.stopped, fixed.stopped);
    expect(wrong(fixed.cases), 5);
    expect(wrong(need.cases), lessThanOrEqualTo(2));
    expect(need.held, isNotEmpty);
    expect(fixed.held, isEmpty);
  });
}
