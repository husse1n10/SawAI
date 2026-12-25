// Suggestions: each rule on a hand-made Friday, then replays of Maya's
// simulated weeks.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

TripRecord drive(int from, int to, DateTime start, int minutes) => TripRecord(
  fromPlace: from,
  toPlace: to,
  start: start,
  end: start.add(Duration(minutes: minutes)),
);

/// Three Fridays of campus → pharmacy (60 min) → home (18 min), and three
/// Thursdays straight home (70 min).
final pastTrips = [
  for (final week in [0, 7, 14]) ...[
    drive(campusId, pharmacyId, DateTime(2026, 12, 4 + week, 15, 35), 60),
    drive(pharmacyId, homeId, DateTime(2026, 12, 4 + week, 16, 43), 18),
    drive(campusId, homeId, DateTime(2026, 12, 3 + week, 16, 5), 70),
  ],
];

List<Routine> routinesWith({Duration varies = Duration.zero}) => [
  Routine(
    type: RoutineType.trip,
    fromPlace: campusId,
    place: pharmacyId,
    weekdays: const {DateTime.friday},
    minuteOfDay: 15 * 60 + 35,
    typical: const Duration(minutes: 60),
    count: 3,
    lastSeen: DateTime(2026, 12, 18),
  ),
  Routine(
    type: RoutineType.stop,
    place: pharmacyId,
    nextPlace: homeId,
    weekdays: const {DateTime.friday},
    minuteOfDay: 16 * 60 + 35,
    typical: const Duration(minutes: 8),
    varies: varies,
    count: 3,
    lastSeen: DateTime(2026, 12, 18),
  ),
];

final routines = routinesWith();

SuggestInput friday(
  DateTime now, {
  List<TripRecord>? trips,
  List<Visit> visits = const [],
  List<Estimate> estimates = const [],
  int? homeBy,
  Set<int> turnedOff = const {},
  List<Routine>? habits,
}) {
  final t = trips ?? pastTrips;
  return SuggestInput(
    at: campusId,
    now: now,
    routines: habits ?? routines,
    kinds: const {homeId: PlaceKind.home, campusId: PlaceKind.campus},
    trips: t,
    visits: visits,
    estimates: estimates,
    comparison: DriveComparison.from(t, estimates),
    homeBy: homeBy,
    turnedOff: turnedOff,
  );
}

QuietReason? quietReason(Decision d) => d is Quiet ? d.reason : null;

void main() {
  group('decide', () {
    test('speaks before the usual departure: stop, and still home by 5:10', () {
      final d = decide(friday(DateTime(2026, 12, 25, 15, 10)));
      final s = (d as Speak).suggestion;
      expect(s.stop, pharmacyId);
      expect(s.dest, homeId);
      expect(s.departAt, DateTime(2026, 12, 25, 15, 35));
      // 60 + 8 + 18 minutes after 15:35.
      expect(s.arriveAt, DateTime(2026, 12, 25, 17, 1));
      // Past drives were spot on, so the margin is the 3-minute floor per
      // drive: about 4 minutes, rounded up to 17:10.
      expect(s.promised, DateTime(2026, 12, 25, 17, 10));
      expect(s.extra, const Duration(minutes: 16));
    });

    test('a stop whose length varies a lot moves the promise, and can miss the goal', () {
      final now = DateTime(2026, 12, 25, 15, 10);
      final habits = routinesWith(varies: const Duration(minutes: 25));
      final s = (decide(friday(now, habits: habits)) as Speak).suggestion;
      expect(s.arriveAt, DateTime(2026, 12, 25, 17, 1), reason: 'the usual case is the same');
      // √(3² + 3² + 25²) is just over 25 minutes after 17:01.
      expect(s.promised, DateTime(2026, 12, 25, 17, 30));
      expect(decide(friday(now, homeBy: 17 * 60 + 15)), isA<Speak>());
      expect(
        quietReason(decide(friday(now, homeBy: 17 * 60 + 15, habits: habits))),
        QuietReason.wouldBeLate,
      );
    });

    test('leaving late moves the promise with it', () {
      final s = (decide(friday(DateTime(2026, 12, 25, 15, 50))) as Speak).suggestion;
      expect(s.departAt, DateTime(2026, 12, 25, 15, 50));
      expect(s.promised, DateTime(2026, 12, 25, 17, 25));
    });

    test('quiet outside the window, and on days without the habit', () {
      expect(quietReason(decide(friday(DateTime(2026, 12, 25, 14, 0)))), QuietReason.noPlan);
      expect(quietReason(decide(friday(DateTime(2026, 12, 25, 16, 0)))), QuietReason.noPlan);
      // Thursday: no stop routine that day.
      expect(quietReason(decide(friday(DateTime(2026, 12, 24, 15, 10)))), QuietReason.noPlan);
    });

    test('quiet when already there today, or turned off', () {
      final morning = Visit(
        placeId: pharmacyId,
        arrive: DateTime(2026, 12, 25, 8, 0),
        leave: DateTime(2026, 12, 25, 8, 10),
        byCar: true,
      );
      expect(
        quietReason(decide(friday(DateTime(2026, 12, 25, 15, 10), visits: [morning]))),
        QuietReason.alreadyStopped,
      );
      expect(
        quietReason(decide(friday(DateTime(2026, 12, 25, 15, 10), turnedOff: {pharmacyId}))),
        QuietReason.turnedOff,
      );
    });

    test('quiet when it would miss the goal', () {
      expect(
        quietReason(decide(friday(DateTime(2026, 12, 25, 15, 10), homeBy: 17 * 60))),
        QuietReason.wouldBeLate,
      );
      expect(decide(friday(DateTime(2026, 12, 25, 15, 10), homeBy: 18 * 60)), isA<Speak>());
    });

    test('unsure without past drives; an online estimate counts once its error is known', () {
      // Only one drive from the pharmacy home: not enough.
      final few = [...pastTrips.where((t) => t.fromPlace != pharmacyId), pastTrips[1]];
      expect(
        quietReason(decide(friday(DateTime(2026, 12, 25, 15, 10), trips: few))),
        QuietReason.unsure,
      );

      // OSRM says 13 minutes and has been 5 minutes short on 3 drives:
      // corrected to 18.
      Estimate osrm(int from, int to, int minutes) => Estimate(
        source: DriveSource.osrm,
        fromPlace: from,
        toPlace: to,
        askedAt: DateTime(2026, 12, 1),
        duration: Duration(minutes: minutes),
      );
      final estimates = [osrm(pharmacyId, homeId, 13), osrm(campusId, pharmacyId, 55)];
      final s = (decide(
        friday(DateTime(2026, 12, 25, 15, 10), trips: few, estimates: estimates),
      ) as Speak).suggestion;
      expect(s.arriveAt, DateTime(2026, 12, 25, 17, 1));
    });
  });

  group('replay on Maya', () {
    // Five weeks: the Friday pharmacy stop becomes a routine after three.
    final data = maya(days: 35);
    final learn = LearnData(
      places: const [],
      visits: data.visits,
      trips: data.trips,
      daysRecorded: 35,
    );

    test('suggests the pharmacy on the 4th and 5th Fridays, and keeps the promise', () {
      final r = replay(learn, const []);
      expect(r.cases, hasLength(2));
      for (final c in r.cases) {
        expect(c.suggestion.stop, pharmacyId);
        expect(c.suggestion.dest, homeId);
        expect(c.madeAt.weekday, DateTime.friday);
        expect(c.madeAt.isBefore(c.leftAt!), isTrue, reason: 'spoken while parked');
        expect(c.stopped, isTrue);
        expect(c.keptPromise, isTrue);
      }
      expect(r.cases.map((c) => c.madeAt.day), [25, 1]);
      expect(r.kept, 2);
      // The stop itself varies from 6 to 10 minutes.
      expect(r.typicalArrivalError!.inMinutes, lessThanOrEqualTo(5));
      // Commutes with nothing on the way are counted, never spoken.
      expect(r.quiet[QuietReason.noErrand], greaterThan(20));
    });

    test('with a goal it can\'t meet, it stays quiet instead', () {
      final r = replay(learn, const [], homeBy: 16 * 60 + 30);
      expect(r.cases, isEmpty);
      expect(r.quiet[QuietReason.wouldBeLate], 2);
    });

    test('three weeks are not enough to speak', () {
      final short = maya();
      final r = replay(
        LearnData(places: const [], visits: short.visits, trips: short.trips, daysRecorded: 21),
        const [],
      );
      expect(r.cases, isEmpty);
    });
  });
}
