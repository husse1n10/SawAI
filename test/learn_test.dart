// Places and routines on three simulated weeks of Maya.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';

import 'support/maya.dart';

void main() {
  final now = DateTime(2026, 12, 20, 21); // Sunday evening, end of week 3

  test('home and campus are found from where nights and weekdays are spent', () {
    final d = maya();
    expect(inferKinds(d.visits, now), {homeId: PlaceKind.home, campusId: PlaceKind.campus});
  });

  test('three weeks: commutes and the Friday pharmacy stop, nothing random', () {
    final d = maya();
    final kinds = inferKinds(d.visits, now);
    final routines = findRoutines(trips: d.trips, visits: d.visits, kinds: kinds, now: now);

    Routine trip(int from, int to) => routines.singleWhere(
      (r) => r.type == RoutineType.trip && r.fromPlace == from && r.place == to,
    );

    final morning = trip(homeId, campusId);
    expect(morning.weekdays, {1, 2, 3, 4, 5});
    expect(morning.count, 15);
    expect(morning.minuteOfDay, inInclusiveRange(7 * 60 + 40, 8 * 60));
    expect(morning.typical, const Duration(minutes: 70));

    final evening = trip(campusId, homeId);
    expect(evening.weekdays, {1, 2, 3, 4});
    expect(evening.count, 12);
    expect(evening.minuteOfDay, inInclusiveRange(15 * 60 + 55, 16 * 60 + 15));

    final stop = routines.singleWhere((r) => r.type == RoutineType.stop);
    expect(stop.place, pharmacyId);
    expect(stop.weekdays, {DateTime.friday});
    expect(stop.count, 3);
    expect(stop.nextPlace, homeId);
    expect(stop.typical.inMinutes, inInclusiveRange(6, 10));

    // Saturdays move around and the coffee happened once: no routine.
    for (final r in routines) {
      expect([r.place, r.fromPlace], isNot(contains(familyId)));
      expect([r.place, r.fromPlace], isNot(contains(coffeeId)));
    }
    expect(routines, hasLength(5)); // + campus → pharmacy and pharmacy → home
    expect(routines.first.count, 15, reason: 'most frequent first');
  });

  test('two days is too little to learn anything', () {
    final d = maya(days: 2);
    final early = DateTime(2026, 12, 1, 21);
    final kinds = inferKinds(d.visits, early);
    expect(kinds, isEmpty);
    expect(findRoutines(trips: d.trips, visits: d.visits, kinds: kinds, now: early), isEmpty);
  });

  test('how much a stop varies: nothing for a steady one, nine in ten for others', () {
    Routine stopOf(List<int> minutes) {
      final visits = [
        for (final (i, m) in minutes.indexed)
          Visit(
            placeId: 7,
            arrive: DateTime(2026, 12, 1 + i, 13),
            leave: DateTime(2026, 12, 1 + i, 13, m),
            byCar: true,
          ),
      ];
      return findRoutines(
        trips: const [],
        visits: visits,
        kinds: const {},
        now: DateTime(2026, 12, 20),
      ).single;
    }

    expect(stopOf([6, 8, 9, 7, 11]).varies, Duration.zero);
    final meal = stopOf([20, 25, 30, 30, 35, 35, 40, 45, 50, 58]);
    expect(meal.typical, const Duration(minutes: 35));
    expect(meal.varies, const Duration(minutes: 15), reason: 'nine in ten took 50 or less');
    // With a few, the longest one counts.
    expect(stopOf([10, 12, 40]).varies, const Duration(minutes: 28));
  });

  test('a routine around midnight keeps its time', () {
    final trips = [
      for (final (day, h, m) in const [(1, 23, 50), (3, 0, 5), (4, 0, 10)])
        TripRecord(
          fromPlace: 7,
          toPlace: 8,
          start: DateTime(2026, 12, day, h, m),
          end: DateTime(2026, 12, day, h, m).add(const Duration(minutes: 20)),
        ),
    ];
    final routines = findRoutines(
      trips: trips,
      visits: const [],
      kinds: const {},
      now: DateTime(2026, 12, 5),
    );
    expect(routines.single.minuteOfDay, 5);
  });

  test('places: nearby stops join, far ones do not, the centre follows', () {
    final p = Place(id: 1, lat: 33.8463, lng: 35.9020);
    expect(nearestPlace([p], 33.8470, 35.9025), same(p)); // about 90 m away
    expect(nearestPlace([p], 33.8500, 35.9020), isNull); // about 400 m away
    absorbVisit(p, 33.8470, 35.9025);
    expect(p.visits, 2);
    expect(p.lat, greaterThan(33.8463));
  });
}
