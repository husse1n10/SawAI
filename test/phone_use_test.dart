// A map opened while parked: when it counts as leaving now, and what that
// changes in a suggestion. The rules are in docs/phone-use.md.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/suggest/context.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/leaving.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/phone_use.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

DateTime friday(int h, int m) => DateTime(2026, 12, 25, h, m);

TripRecord drive(int from, int to, DateTime start, int minutes) => TripRecord(
  fromPlace: from,
  toPlace: to,
  start: start,
  end: start.add(Duration(minutes: minutes)),
);

/// Three Fridays: campus at 15:35 → pharmacy (60 min) → home (18 min).
final trips = [
  for (final week in [0, 7, 14]) ...[
    drive(campusId, pharmacyId, DateTime(2026, 12, 4 + week, 15, 35), 60),
    drive(pharmacyId, homeId, DateTime(2026, 12, 4 + week, 16, 43), 18),
  ],
];

Routine trip(int to, int hour, int minute) => Routine(
  type: RoutineType.trip,
  fromPlace: campusId,
  place: to,
  weekdays: const {DateTime.friday},
  minuteOfDay: hour * 60 + minute,
  typical: const Duration(minutes: 60),
  count: 3,
  lastSeen: DateTime(2026, 12, 18),
);

final stop = Routine(
  type: RoutineType.stop,
  place: pharmacyId,
  nextPlace: homeId,
  weekdays: const {DateTime.friday},
  minuteOfDay: 16 * 60 + 35,
  typical: const Duration(minutes: 8),
  count: 3,
  lastSeen: DateTime(2026, 12, 18),
);

const kinds = {homeId: PlaceKind.home, campusId: PlaceKind.campus};

Decision at(
  DateTime now, {
  bool leaving = true,
  int? homeBy,
  List<Routine>? usual,
  Schedule schedule = Schedule.none,
}) => decide(
  SuggestInput(
    at: campusId,
    now: now,
    routines: usual ?? [trip(pharmacyId, 15, 35), stop],
    kinds: kinds,
    trips: trips,
    visits: const [],
    estimates: const [],
    comparison: DriveComparison.from(trips, const []),
    schedule: schedule,
    homeBy: homeBy,
    leaving: leaving,
  ),
);

QuietReason? quiet(Decision d) => d is Quiet ? d.reason : null;

void main() {
  group('leaving now', () {
    test('two hours early: the stop, with the times worked out from now', () {
      expect(quiet(at(friday(13, 30), leaving: false)), QuietReason.noPlan);
      final s = (at(friday(13, 30)) as Speak).suggestion;
      expect((s.stop, s.dest), (pharmacyId, homeId));
      expect(s.departAt, friday(13, 30));
      // 60 + 8 + 18 minutes, and the margin.
      expect(s.arriveAt, friday(14, 56));
      expect(s.promised, friday(15, 5));
    });

    test('two hours late, when the usual time has long passed', () {
      expect(quiet(at(friday(17, 35), leaving: false)), QuietReason.noPlan);
      expect((at(friday(17, 35)) as Speak).suggestion.promised, friday(19, 10));
    });

    test('a little before the usual time: now, not then', () {
      expect((at(friday(15, 10), leaving: false) as Speak).suggestion.departAt, friday(15, 35));
      expect((at(friday(15, 10)) as Speak).suggestion.departAt, friday(15, 10));
    });

    test('more than three hours away: nobody knows where to', () {
      expect(quiet(at(friday(12, 34))), QuietReason.noPlan);
      expect(at(friday(12, 35)), isA<Speak>());
      expect(at(friday(18, 35)), isA<Speak>());
      expect(quiet(at(friday(18, 36))), QuietReason.noPlan);
    });

    test('of two drives that day, the closest one', () {
      const lunch = 9;
      final usual = [trip(lunch, 12, 0), trip(pharmacyId, 15, 35), stop];
      expect(quiet(at(friday(13, 0), usual: usual)), QuietReason.noErrand);
      expect(at(friday(14, 30), usual: usual), isA<Speak>());
    });

    test('the goal and classes still count', () {
      expect(quiet(at(friday(15, 10), homeBy: 16 * 60 + 30)), QuietReason.wouldBeLate);
      final schedule = Schedule([
        ClassTime(
          weekday: DateTime.friday,
          start: 13 * 60,
          end: 15 * 60,
          since: DateTime(2026, 12, 1),
        ),
      ]);
      expect(quiet(at(friday(14, 0), schedule: schedule)), QuietReason.inClass);
    });
  });

  group('once more', () {
    final data = LearnData(
      places: [
        for (final id in [homeId, campusId, pharmacyId]) Place(id: id, lat: 0, lng: 0),
      ],
      visits: const [],
      trips: trips,
      daysRecorded: 20,
    );
    final learned = Learned(
      places: data.places,
      kinds: kinds,
      routines: const [],
      daysRecorded: 20,
    );
    SuggestionRecord made(DateTime t, {DateTime? departAt, SuggestionResponse? response}) =>
        SuggestionRecord(
          id: 1,
          madeAt: t,
          at: campusId,
          stop: pharmacyId,
          dest: homeId,
          departAt: departAt ?? t,
          arriveAt: t.add(const Duration(minutes: 86)),
          promised: t.add(const Duration(minutes: 95)),
          dwell: const Duration(minutes: 8),
          weekdays: const {DateTime.friday},
          response: response,
        );
    Set<int> taken(List<SuggestionRecord> past, {bool leaving = true}) => suggestInputFor(
      at: campusId,
      now: friday(17, 0),
      data: data,
      learned: learned,
      estimates: const [],
      homeBy: null,
      past: past,
      leaving: leaving,
    ).suggestedToday;

    test('the first ran out without an answer: the stop may be suggested again', () {
      final early = made(friday(14, 0));
      expect(taken([early]), isEmpty);
      expect(taken([early], leaving: false), {pharmacyId}, reason: 'only when leaving');
    });

    test('not while it is still showing, nor after an answer', () {
      expect(taken([made(friday(15, 5), departAt: friday(16, 45))]), {pharmacyId});
      for (final r in SuggestionResponse.values) {
        expect(taken([made(friday(14, 0), response: r)]), {pharmacyId});
      }
    });

    test('never a third time in one day; yesterday doesn’t count', () {
      expect(taken([made(friday(14, 0)), made(friday(15, 0))]), {pharmacyId});
      final yesterday = made(friday(14, 0).subtract(const Duration(days: 1)));
      expect(taken([yesterday, made(friday(14, 0))]), isEmpty);
    });
  });

  group('which openings count', () {
    final parked = friday(14, 0);

    test('one in the last two minutes, after parking, once', () {
      final w = LeavingWatch();
      final opened = friday(15, 0);
      expect(w.leaving(opened: opened, parkedSince: parked, now: friday(15, 1)), isTrue);
      expect(w.leaving(opened: opened, parkedSince: parked, now: friday(15, 1)), isFalse);
      final again = opened.add(const Duration(minutes: 30));
      expect(w.leaving(opened: again, parkedSince: parked, now: friday(15, 30)), isTrue);
    });

    test('not from the drive here, not an old one, and not none', () {
      final w = LeavingWatch();
      bool leaving(DateTime? opened, DateTime now) =>
          w.leaving(opened: opened, parkedSince: parked, now: now);
      expect(leaving(friday(13, 59), friday(14, 0)), isFalse);
      expect(leaving(friday(15, 0), friday(15, 3)), isFalse);
      expect(leaving(null, friday(15, 0)), isFalse);
      expect(leaving(friday(16, 0), friday(15, 0)), isFalse, reason: 'the clock was changed');
    });
  });

  group('from Android', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('sawai/usage');
    void answer(Object? Function(MethodCall) f) =>
        messenger.setMockMethodCallHandler(channel, (c) async => f(c));
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('the time a map was last opened, or none', () async {
      final t = friday(15, 0);
      answer((c) => c.method == 'lastMap' ? t.millisecondsSinceEpoch : null);
      expect(await lastMapOpened(), t);
      answer((_) => null);
      expect(await lastMapOpened(), isNull);
      answer((_) => throw PlatformException(code: 'x'));
      expect(await lastMapOpened(), isNull);
    });

    test('where phones can’t say, there is no switch for it', () async {
      expect(await phoneUseAccess(), PhoneUseAccess.none);
      answer((c) => false);
      expect(await phoneUseAccess(), PhoneUseAccess.denied);
      answer((c) => true);
      expect(await phoneUseAccess(), PhoneUseAccess.allowed);
    });
  });
}
