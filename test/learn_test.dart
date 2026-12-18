// Places and routines on three simulated weeks of Maya.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';

const homeId = 1, campusId = 2, pharmacyId = 3, familyId = 4, coffeeId = 5;

/// Maya from Monday 30 Nov 2026, with up to ±10 minutes of noise on every
/// departure:
/// - Monday to Thursday: home → campus around 7:50, campus → home around 16:05.
/// - Friday: home → campus, then campus → pharmacy → home, a short stop.
/// - Saturday: three hours with family, at a different time each week.
/// - Sunday of week 2: one coffee stop.
({List<Visit> visits, List<TripRecord> trips}) maya({int days = 21}) {
  final r = math.Random(11);
  final visits = <Visit>[];
  final trips = <TripRecord>[];
  var place = homeId;
  var arrived = DateTime(2026, 11, 29, 18); // Sunday evening, at home
  var byCar = false;

  DateTime jitter(DateTime t) => t.add(Duration(minutes: r.nextInt(21) - 10));

  void driveTo(int to, DateTime leave, Duration length) {
    visits.add(Visit(placeId: place, arrive: arrived, leave: leave, byCar: byCar));
    final end = leave.add(length);
    trips.add(TripRecord(fromPlace: place, toPlace: to, start: leave, end: end));
    place = to;
    arrived = end;
    byCar = true;
  }

  for (var i = 0; i < days; i++) {
    final d = DateTime(2026, 11, 30 + i);
    DateTime at(int h, int m) => DateTime(d.year, d.month, d.day, h, m);
    const commute = Duration(minutes: 70);
    switch (d.weekday) {
      case <= DateTime.thursday:
        driveTo(campusId, jitter(at(7, 50)), commute);
        driveTo(homeId, jitter(at(16, 5)), commute);
      case DateTime.friday:
        driveTo(campusId, jitter(at(7, 50)), commute);
        driveTo(pharmacyId, jitter(at(15, 35)), const Duration(minutes: 60));
        driveTo(
          homeId,
          arrived.add(Duration(minutes: 6 + r.nextInt(5))),
          const Duration(minutes: 18),
        );
      case DateTime.saturday:
        final hour = const [10, 13, 17][(i ~/ 7) % 3];
        driveTo(familyId, at(hour, 0), const Duration(minutes: 25));
        driveTo(homeId, at(hour + 3, 0), const Duration(minutes: 25));
      case DateTime.sunday:
        if (i ~/ 7 == 1) {
          driveTo(coffeeId, at(11, 0), const Duration(minutes: 15));
          driveTo(homeId, at(11, 40), const Duration(minutes: 15));
        }
    }
  }
  visits.add(Visit(placeId: place, arrive: arrived, byCar: byCar)); // still at home
  return (visits: visits, trips: trips);
}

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
