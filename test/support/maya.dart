// Maya's simulated weeks, as places and drives (no GPS), for the learning
// and suggestion tests.

import 'dart:math' as math;

import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/trips/store.dart';

const homeId = 1, campusId = 2, pharmacyId = 3, familyId = 4, coffeeId = 5;

/// What the store would say while driving from the last stop in [d]. Null
/// while parked.
Departure? lastDeparture(LearnData d) => switch (d.visits.lastOrNull) {
  Visit(:final leave?, :final placeId) => Departure(leave, from: placeId),
  _ => null,
};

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
