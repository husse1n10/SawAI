// Stay and trip detection on simulated days.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';

// Rough places on Maya's route (Hadath campus → Chtaura pharmacy → Zahle home).
const campus = (33.8366, 35.5408);
const pharmacy = (33.8195, 35.8520);
const home = (33.8463, 35.9020);

final t0 = DateTime(2026, 12, 18, 15, 0);
final rng = math.Random(7);

/// Fixes every [every] seconds at [at], with GPS jitter of a few metres.
List<Fix> still(
  (double, double) at,
  DateTime from,
  Duration length, {
  int every = 30,
  double acc = 12,
}) {
  final out = <Fix>[];
  for (var s = 0; s <= length.inSeconds; s += every) {
    out.add(
      Fix(
        time: from.add(Duration(seconds: s)),
        lat: at.$1 + (rng.nextDouble() - 0.5) * 0.0003, // about ±15 m
        lng: at.$2 + (rng.nextDouble() - 0.5) * 0.0003,
        accuracy: acc,
        speed: 0.3,
      ),
    );
  }
  return out;
}

/// A straight drive from [a] to [b] at [speed] m/s, a fix every 10 s.
List<Fix> drive((double, double) a, (double, double) b, DateTime from, {double speed = 18}) {
  final total = distanceM(a.$1, a.$2, b.$1, b.$2);
  final secs = (total / speed).round();
  final out = <Fix>[];
  for (var s = 10; s < secs; s += 10) {
    final k = s / secs;
    out.add(
      Fix(
        time: from.add(Duration(seconds: s)),
        lat: a.$1 + (b.$1 - a.$1) * k,
        lng: a.$2 + (b.$2 - a.$2) * k,
        accuracy: 8,
        speed: speed,
      ),
    );
  }
  return out;
}

DateTime after(List<Fix> fixes) => fixes.last.time.add(const Duration(seconds: 10));

List<SegmentEvent> run(Segmenter seg, List<Fix> fixes) => [for (final f in fixes) ...seg.add(f)];

void main() {
  test('campus, pharmacy stop, home: three stays and two drives', () {
    final seg = Segmenter();
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 20)));
    day.addAll(drive(campus, pharmacy, after(day)));
    day.addAll(still(pharmacy, after(day), const Duration(minutes: 8)));
    day.addAll(drive(pharmacy, home, after(day)));
    day.addAll(still(home, after(day), const Duration(minutes: 30)));

    final events = run(seg, day);
    final stays = events.whereType<StayStarted>().map((e) => e.stay).toList();
    final trips = events.whereType<TripEnded>().map((e) => e.trip).toList();

    expect(stays, hasLength(3));
    expect(distanceM(stays[1].lat, stays[1].lng, pharmacy.$1, pharmacy.$2), lessThan(40));
    expect(trips, hasLength(2));
    expect(trips.every((t) => t.mode == TripMode.drive), isTrue);
    expect(trips[0].from, same(stays[0]));
    expect(trips[0].to, same(stays[1]));
    // Campus to Chtaura is about 29 km in a straight line.
    expect(trips[0].distanceM / 1000, closeTo(29, 2));
    expect(events.whereType<StayEnded>(), hasLength(2));
    expect(seg.isStill, isTrue);
  });

  test('a two-minute traffic jam is not a stop', () {
    final seg = Segmenter();
    final mid = (33.83, 35.70);
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 10)));
    day.addAll(drive(campus, mid, after(day)));
    day.addAll(still(mid, after(day), const Duration(minutes: 2), every: 10));
    day.addAll(drive(mid, home, after(day)));
    day.addAll(still(home, after(day), const Duration(minutes: 10)));

    final events = run(seg, day);
    expect(events.whereType<StayStarted>(), hasLength(2));
    final trips = events.whereType<TripEnded>().toList();
    expect(trips, hasLength(1));
    expect(trips.single.trip.to.arrive.isAfter(trips.single.trip.start), isTrue);
  });

  test('inaccurate fixes are ignored', () {
    final seg = Segmenter();
    final noisy = still(campus, t0, const Duration(minutes: 10), acc: 400);
    expect(run(seg, noisy), isEmpty);
    expect(seg.isStill, isFalse);
  });

  test('a stay is confirmed by time when fixes stop arriving indoors', () {
    final seg = Segmenter();
    run(seg, still(home, t0, const Duration(minutes: 1)));
    expect(seg.isStill, isFalse);
    final events = seg.tick(t0.add(const Duration(minutes: 5)));
    expect(events.single, isA<StayStarted>());
    expect(seg.isStill, isTrue);
  });

  test('a short walk between nearby places is not a trip', () {
    final seg = Segmenter();
    final nextDoor = (campus.$1 + 0.0018, campus.$2); // about 200 m north
    final day = <Fix>[];
    day.addAll(still(campus, t0, const Duration(minutes: 10)));
    day.addAll(drive(campus, nextDoor, after(day), speed: 1.4));
    day.addAll(still(nextDoor, after(day), const Duration(minutes: 10)));

    final events = run(seg, day);
    expect(events.whereType<StayStarted>(), hasLength(2));
    expect(events.whereType<TripEnded>(), isEmpty);
  });
}
