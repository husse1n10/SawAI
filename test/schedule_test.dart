// The class schedule: what it says about a day, and how it changes the
// expected drives, Home and the suggestions. On Maya's simulated weeks.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/suggest/context.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/plan.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

import 'support/maya.dart';

final month = maya(days: 35);
final entered = DateTime(2026, 11, 29);

ClassTime cls(int weekday, int start, int end, {DateTime? since}) =>
    ClassTime(weekday: weekday, start: start, end: end, since: since ?? entered);

int hm(int h, [int m = 0]) => h * 60 + m;

/// What fits Maya's weeks: 9:30 to 4:00, and 9:30 to 3:30 on Fridays.
final mayas = Schedule([
  for (var d = DateTime.monday; d <= DateTime.thursday; d++) cls(d, hm(9, 30), hm(16)),
  cls(DateTime.friday, hm(9, 30), hm(15, 30)),
]);

LearnData asOf(DateTime t, Schedule schedule) => LearnData(
  places: const [],
  visits: [
    for (final v in month.visits)
      if (v.arrive.isBefore(t))
        Visit(
          placeId: v.placeId,
          arrive: v.arrive,
          leave: v.leave != null && v.leave!.isBefore(t) ? v.leave : null,
          byCar: v.byCar,
        ),
  ],
  trips: [
    for (final x in month.trips)
      if (!x.end.isAfter(t)) x,
  ],
  daysRecorded: 35,
  schedule: schedule,
);

HomeNow at(DateTime t, Schedule schedule) {
  final d = asOf(t, schedule);
  return homeNow(
    now: t,
    running: true,
    data: d,
    learned: Learned.from(d, t),
    estimates: const [],
    homeBy: null,
    past: const [],
    departure: lastDeparture(d),
  );
}

Decision decideAt(DateTime t, Schedule schedule) {
  final d = asOf(t, schedule);
  final open = d.visits.last;
  return decide(
    suggestInputFor(
      at: open.placeId,
      now: t,
      data: d,
      learned: Learned.from(d, t),
      estimates: const [],
      homeBy: null,
      past: const [],
    ),
  );
}

QuietReason? quietReason(Decision d) => d is Quiet ? d.reason : null;

void main() {
  group('one day of classes', () {
    final s = Schedule([
      cls(DateTime.monday, hm(14), hm(16)),
      cls(DateTime.monday, hm(8), hm(9, 30)),
      cls(DateTime.monday, hm(10), hm(12)),
    ]);
    final monday = DateTime(2026, 12, 28);
    DateTime t(int h, [int m = 0]) => DateTime(2026, 12, 28, h, m);

    test('a short break stays inside the block, a long one ends it', () {
      expect(
        [for (final b in s.blocksOn(monday.weekday)) (b.start, b.end)],
        [(hm(8), hm(12)), (hm(14), hm(16))],
      );
      expect(s.blocksOn(DateTime.tuesday), isEmpty);
    });

    test('overlapping classes are one block', () {
      final o = Schedule([cls(1, hm(8), hm(12)), cls(1, hm(9), hm(10))]);
      expect([for (final b in o.blocksOn(1)) (b.start, b.end)], [(hm(8), hm(12))]);
    });

    test('in class until the end of the block', () {
      expect(s.inClass(t(7, 59)), isFalse);
      expect(s.inClass(t(8)), isTrue);
      expect(s.inClass(t(9, 45)), isTrue, reason: 'half an hour between classes');
      expect(s.inClass(t(12)), isFalse);
      expect(s.inClass(t(13)), isFalse);
      expect(s.inClass(t(8).add(const Duration(days: 1))), isFalse);
    });

    test('the class an arrival is for: the first one not over yet', () {
      expect(s.classFor(t(7, 40)), t(8));
      expect(s.classFor(t(8, 10)), t(8), reason: 'late for it');
      expect(s.classFor(t(9, 40)), t(10));
      expect(s.classFor(t(16, 1)), isNull);
    });

    test('known only from the day it was entered', () {
      final later = Schedule([cls(1, 480, 600), cls(2, 480, 600, since: DateTime(2027, 2, 1))]);
      expect(later.knownBy(DateTime(2027, 1, 15)).classes, hasLength(1));
      expect(later.knownBy(DateTime(2027, 2, 2)).classes, hasLength(2));
    });
  });

  group('which place is campus', () {
    test('two classes are enough, before the third weekday', () {
      final t = DateTime(2026, 12, 2, 7); // Wednesday morning
      expect(Learned.from(asOf(t, Schedule.none), t).kindOf(campusId), PlaceKind.other);
      expect(Learned.from(asOf(t, mayas), t).kindOf(campusId), PlaceKind.campus);
    });

    test('evening classes: not the place of the day job', () {
      const job = 7, evening = 8;
      final visits = [
        for (var d = 0; d < 4; d++) ...[
          Visit(
            placeId: job,
            arrive: DateTime(2026, 11, 30 + d, 8),
            leave: DateTime(2026, 11, 30 + d, 16),
          ),
          Visit(
            placeId: evening,
            arrive: DateTime(2026, 11, 30 + d, 17),
            leave: DateTime(2026, 11, 30 + d, 20),
          ),
        ],
      ];
      LearnData data(Schedule s) => LearnData(
        places: const [],
        visits: visits,
        trips: const [],
        daysRecorded: 4,
        schedule: s,
      );
      final now = DateTime(2026, 12, 4);
      final classes = Schedule([for (var d = 1; d <= 4; d++) cls(d, hm(17, 30), hm(19, 30))]);
      expect(Learned.from(data(Schedule.none), now).kindOf(job), PlaceKind.campus);
      final l = Learned.from(data(classes), now);
      expect(l.kindOf(evening), PlaceKind.campus);
      expect(l.kindOf(job), PlaceKind.other);
    });
  });

  group('leaving campus', () {
    test('same times as always: the schedule changes nothing', () {
      final t = DateTime(2026, 12, 31, 16, 1);
      final plain = at(t, Schedule.none).next!, planned = at(t, mayas).next!;
      expect(planned.to, homeId);
      expect(planned.usual.difference(plain.usual).inMinutes.abs(), lessThanOrEqualTo(5));
      expect(planned.afterClass, isTrue);
    });

    test('a new timetable counts from its first day', () {
      // From today, Thursdays end at 1:00 instead of 4:00.
      final spring = Schedule([
        cls(DateTime.thursday, hm(9, 30), hm(13), since: DateTime(2026, 12, 31, 8)),
      ]);
      final t = DateTime(2026, 12, 31, 12, 30);
      expect(at(t, Schedule.none).next!.usual.hour, greaterThanOrEqualTo(15));
      final next = at(t, spring).next!;
      expect(next.usual, DateTime(2026, 12, 31, 13));
      expect(next.to, homeId);
    });

    test('someone who stays after class: the usual stay is added', () {
      // Entered from the start, with classes that end at 2:00; Maya leaves
      // about two hours later every day.
      final early = Schedule([for (var d = 1; d <= 5; d++) cls(d, hm(9, 30), hm(14))]);
      final next = at(DateTime(2026, 12, 31, 14, 5), early).next!;
      expect(next.usual.hour * 60 + next.usual.minute, inInclusiveRange(hm(15, 55), hm(16, 15)));
    });

    test('one long stay on a weekday doesn’t become the habit', () {
      // Two Thursdays: home at once, then three hours in the library. On the
      // other days, always ten minutes after class.
      final s = Schedule([for (var d = 1; d <= 5; d++) cls(d, hm(9), hm(14))]);
      final trips = [
        for (var i = 0; i < 12; i++)
          if (DateTime(2026, 11, 30 + i) case final d when d.weekday <= DateTime.friday)
            TripRecord(
              fromPlace: campusId,
              toPlace: homeId,
              start: d.add(Duration(hours: 14, minutes: i == 10 ? 180 : 10)),
              end: d.add(Duration(hours: 15, minutes: i == 10 ? 180 : 10)),
            ),
      ];
      final plans = plannedDrives(
        from: campusId,
        midnight: DateTime(2026, 12, 17),
        routines: const [],
        trips: trips,
        schedule: s,
        kinds: const {campusId: PlaceKind.campus},
        longestTo: (_, _) => null,
      );
      expect(plans.single.leaveAt, DateTime(2026, 12, 17, 14, 10));
    });

    test('a usual drive in a long break stays, one during class goes', () {
      final gap = Schedule([
        cls(DateTime.thursday, hm(9, 30), hm(15, 30)),
        cls(DateTime.thursday, hm(17), hm(19)),
      ]);
      final inBreak = at(DateTime(2026, 12, 31, 12), gap).next!;
      expect(inBreak.usual.hour, anyOf(15, 16), reason: 'home in the break, as usual');
      final late = Schedule([cls(DateTime.thursday, hm(9, 30), hm(18))]);
      expect(at(DateTime(2026, 12, 31, 12), late).next!.usual, DateTime(2026, 12, 31, 18));
      final two = Schedule([
        cls(DateTime.thursday, hm(9, 30), hm(17)),
        cls(DateTime.thursday, hm(18, 30), hm(20)),
      ]);
      expect(at(DateTime(2026, 12, 31, 12), two).next!.usual, DateTime(2026, 12, 31, 20));
    });
  });

  group('going to class', () {
    // 70 minutes of driving and a 3-minute margin.
    test('when to leave, from the class time', () {
      final ten = Schedule([
        for (var d = 1; d <= 5; d++) cls(d, hm(11), hm(16), since: DateTime(2026, 12, 30, 20)),
      ]);
      final next = at(DateTime(2026, 12, 31, 7), ten).next!;
      expect(next.to, campusId);
      expect(next.due, DateTime(2026, 12, 31, 11));
      expect(next.latest, DateTime(2026, 12, 31, 9, 45));
      expect(next.usual, next.latest, reason: '7:50 is over 90 minutes too early for this class');
    });

    test('last term’s departure isn’t kept for a class one slot later', () {
      // 7:50 for a class at 9:30; now it starts at 10:30.
      final later = Schedule([cls(DateTime.thursday, hm(10, 30), hm(16))]);
      final next = at(DateTime(2026, 12, 31, 7), later).next!;
      expect(next.latest, DateTime(2026, 12, 31, 9, 15));
      expect(next.usual, next.latest);
    });

    test('someone who usually leaves a little early still does', () {
      final next = at(DateTime(2026, 12, 31, 7), mayas).next!;
      expect(next.latest, DateTime(2026, 12, 31, 8, 15));
      expect(next.usual.hour * 60 + next.usual.minute, inInclusiveRange(hm(7, 40), hm(8)));
    });

    test('an arrival is measured against the class', () {
      final h = at(DateTime(2026, 12, 31, 9, 15), mayas);
      expect(h.arrival!.place, campusId);
      final spare = h.classSpare(campusId, h.arrival!.at)!;
      expect(spare, DateTime(2026, 12, 31, 9, 30).difference(h.arrival!.at));
      expect(h.classSpare(homeId, h.arrival!.at), isNull);
      expect(
        at(DateTime(2026, 12, 31, 9, 15), Schedule.none).classSpare(campusId, h.arrival!.at),
        isNull,
      );
    });

    test('no known drive time and no habit: nothing is promised', () {
      final t = DateTime(2026, 11, 30, 7);
      expect(at(t, mayas).next, isNull);
    });
  });

  group('suggestions', () {
    test('never during class, and right after it', () {
      final t = DateTime(2027, 1, 1, 15, 10); // a Friday
      expect(decideAt(t, Schedule.none), isA<Speak>());
      expect(quietReason(decideAt(t, mayas)), QuietReason.inClass);
      expect(at(t, mayas).hush, Hush.inClass);
      final s = (decideAt(DateTime(2027, 1, 1, 15, 30), mayas) as Speak).suggestion;
      expect(s.stop, pharmacyId);
      expect(s.dest, homeId);
    });

    test('in class before anything is learned: says so', () {
      expect(at(DateTime(2026, 12, 1, 12), mayas).hush, Hush.learning, reason: 'campus unknown');
      expect(at(DateTime(2026, 12, 2, 12), mayas).hush, Hush.inClass);
    });

    test('a stop that would make them late for class isn’t suggested', () {
      // Every weekday: home, coffee (20 min), 6 minutes there, campus (20 min).
      const cafe = 6;
      final visits = <Visit>[], trips = <TripRecord>[];
      var from = DateTime(2026, 11, 29, 18);
      for (var i = 0; i < 28; i++) {
        DateTime t(int h, int m) => DateTime(2026, 11, 30 + i, h, m);
        if (t(0, 0).weekday > DateTime.friday) continue;
        void go(int a, int b, DateTime start, int minutes, DateTime since) {
          visits.add(Visit(placeId: a, arrive: since, leave: start, byCar: a != homeId || i > 0));
          trips.add(
            TripRecord(
              fromPlace: a,
              toPlace: b,
              start: start,
              end: start.add(Duration(minutes: minutes)),
            ),
          );
        }

        go(homeId, cafe, t(8, 0), 20, from);
        go(cafe, campusId, t(8, 26), 20, t(8, 20));
        go(campusId, homeId, t(16, 0), 30, t(8, 46));
        from = t(16, 30);
      }
      visits.add(Visit(placeId: homeId, arrive: from, byCar: true));
      final now = DateTime(2026, 12, 28, 7, 50); // a Monday
      Decision on(Schedule s) {
        final d = LearnData(
          places: const [],
          visits: visits,
          trips: trips,
          daysRecorded: 28,
          schedule: s,
        );
        return decide(
          suggestInputFor(
            at: homeId,
            now: now,
            data: d,
            learned: Learned.from(d, now),
            estimates: const [],
            homeBy: null,
            past: const [],
          ),
        );
      }

      Schedule from0(int start) => Schedule([for (var d = 1; d <= 5; d++) cls(d, start, hm(15))]);
      expect(on(Schedule.none), isA<Speak>());
      expect(on(from0(hm(9))), isA<Speak>(), reason: 'there by 8:55 with the stop');
      expect(quietReason(on(from0(hm(8, 45)))), QuietReason.lateForClass);
    });
  });

  test('the replay uses the schedule only from the day it was entered', () {
    LearnData data(Schedule s) => LearnData(
      places: const [],
      visits: month.visits,
      trips: month.trips,
      daysRecorded: 35,
      schedule: s,
    );
    final plain = replay(data(Schedule.none), const []);
    final future = Schedule([
      for (final c in mayas.classes) cls(c.weekday, c.start, c.end, since: DateTime(2027, 6, 1)),
    ]);
    expect(replay(data(future), const []).cases.length, plain.cases.length);
    final planned = replay(data(mayas), const []);
    expect(planned.cases, isNotEmpty);
    for (final c in planned.cases) {
      expect(mayas.inClass(c.madeAt), isFalse);
      expect(c.stopped, isTrue);
    }
  });
}
