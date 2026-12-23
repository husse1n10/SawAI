// GPS simulation shared by the tests.

import 'dart:math' as math;

import 'package:sawai/trips/geo.dart';

// Rough places on Maya's route (Hadath campus → Chtaura pharmacy → Zahle home).
const campus = (33.8366, 35.5408);
const pharmacy = (33.8195, 35.8520);
const home = (33.8463, 35.9020);

/// Where phones in Beirut are shown when GPS is disturbed: the airport, 5 km
/// from campus.
const airport = (33.8209, 35.4884);

/// Seeded, so every run sees the same jitter.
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

/// Still at [at] from [from] until [until], a fix every [every] seconds.
List<Fix> stillUntil((double, double) at, DateTime from, DateTime until, {int every = 120}) =>
    still(at, from, until.difference(from), every: every);

/// A wrong position that stays put at [at] and looks fine: 15 m accuracy.
List<Fix> wrong(DateTime from, Duration length, {(double, double) at = airport, int every = 30}) =>
    still(at, from, length, every: every, acc: 15);

/// [real], with everything the phone would have reported during [lie]
/// replaced by it.
List<Fix> replaced(List<Fix> real, List<Fix> lie) => [
  for (final f in real)
    if (f.time.isBefore(lie.first.time)) f,
  ...lie,
  for (final f in real)
    if (f.time.isAfter(lie.last.time)) f,
];
