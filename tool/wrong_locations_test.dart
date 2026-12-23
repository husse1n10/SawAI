// SIMULATED days with a disturbed GPS: how many stops and drives are made up
// or lost, with and without the check in lib/trips/trust.dart? The design, and
// what was expected before the first run, is in docs/wrong-locations.md.
//
//   flutter test tool/wrong_locations_test.dart
//
// Takes a few seconds, on six cores. Prints the table of docs/wrong-locations.md and writes
// evaluation/wrong-locations/results.json.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/trust.dart';

import '../test/support/sim.dart' show airport;

/// Days 1 to 200 were the first run (first-run.json). Rules were changed after
/// it, so the results come from days it hadn't seen.
const days = 200, firstDay = 201;
const min = Duration(minutes: 1), sec = Duration(seconds: 1);

// UTC: local times are slow to add to on Windows, and the zone doesn't matter.
final midnight = DateTime.utc(2026, 12, 14);

typedef Point = (double, double);

/// [m] metres from [p] in direction [bearing], in radians.
Point away(Point p, double m, double bearing) => (
  p.$1 + m * math.cos(bearing) / 111195,
  p.$2 + m * math.sin(bearing) / (111195 * math.cos(p.$1 * math.pi / 180)),
);

double between(Point a, Point b) => distanceM(a.$1, a.$2, b.$1, b.$2);

/// Where the phone really was for a while.
sealed class Part {
  Part(this.start, this.end);
  final DateTime start, end;
  (Point, double) at(DateTime t); // position and speed
}

class Stop extends Part {
  Stop(super.start, super.end, this.place);
  final Point place;
  @override
  (Point, double) at(DateTime t) => (place, 0);
}

/// In the air, with the phone's location silent.
class Flight extends Part {
  Flight(super.start, super.end);
  @override
  (Point, double) at(DateTime t) => throw StateError('no location in the air');
}

class Drive extends Part {
  Drive._(super.start, super.end, this.from, this.to, this._along, this._speeds, this._bend);

  factory Drive(DateTime start, Point from, Point to, math.Random r) {
    final total = between(from, to);
    final along = <double>[0], speeds = <double>[]; // one entry per second
    while (along.last < total) {
      final light = r.nextDouble() < 0.15;
      final v = light ? 0.0 : 4 + r.nextDouble() * 24;
      final secs = light ? 20 + r.nextInt(70) : 60;
      for (var i = 0; i < secs && along.last < total; i++) {
        speeds.add(v);
        along.add(math.min(total, along.last + v));
      }
    }
    final end = start.add(sec * speeds.length);
    return Drive._(start, end, from, to, along, speeds, (r.nextDouble() - 0.5) * 0.2 * total);
  }

  final Point from, to;
  final List<double> _along, _speeds;
  final double _bend; // how far the road strays from the straight line

  @override
  (Point, double) at(DateTime t) {
    final s = math.min(t.difference(start).inSeconds, _speeds.length - 1);
    final k = _along[s] / _along.last;
    final p = (from.$1 + (to.$1 - from.$1) * k, from.$2 + (to.$2 - from.$2) * k);
    final across = math.atan2(to.$2 - from.$2, to.$1 - from.$1) + math.pi / 2;
    return (away(p, _bend * math.sin(math.pi * k), across), _speeds[s]);
  }
}

class Day {
  Day(this.seed) : _r = math.Random(seed) {
    campus = away(airport, 3000 + _r.nextDouble() * 12000, _r.nextDouble() * 2 * math.pi);
    home = away(campus, 8000 + _r.nextDouble() * 27000, _r.nextDouble() * 2 * math.pi);
    DateTime about(int h, int m) => midnight.add(Duration(hours: h, minutes: m + _r.nextInt(21)));
    final end = midnight.add(const Duration(hours: 21));
    parts.add(Stop(begin, about(7, 40), home));
    _drive(campus);
    parts.add(Stop(parts.last.end, about(15, 50), campus));
    if (_r.nextBool()) {
      final p = (home.$1 * 0.7 + campus.$1 * 0.3, home.$2 * 0.7 + campus.$2 * 0.3);
      _drive(p);
      parts.add(Stop(parts.last.end, parts.last.end.add(min * 8), p));
    }
    _drive(home);
    parts.add(Stop(parts.last.end, end, home));
  }

  /// Home, a flight, and a drive at the other end.
  Day.flight(this.seed) : _r = math.Random(seed) {
    home = away(airport, 3000 + _r.nextDouble() * 12000, _r.nextDouble() * 2 * math.pi);
    campus = away(home, 1000000, _r.nextDouble() * 2 * math.pi);
    parts.add(Stop(begin, begin.add(min * (60 + _r.nextInt(120))), home));
    parts.add(Flight(parts.last.end, parts.last.end.add(min * 180)));
    parts.add(Stop(parts.last.end, parts.last.end.add(min * 40), campus));
    _drive(away(campus, 10000 + _r.nextDouble() * 10000, _r.nextDouble() * 2 * math.pi));
    parts.add(
      Stop(parts.last.end, midnight.add(const Duration(hours: 21)), (parts.last as Drive).to),
    );
  }

  static final begin = midnight.add(const Duration(hours: 7));
  final int seed;
  final math.Random _r;
  late final Point campus, home;
  final parts = <Part>[];

  void _drive(Point to) => parts.add(Drive(parts.last.end, (parts.last as Stop).place, to, _r));

  Stop get onCampus => parts[2] as Stop;
  Drive get drive => parts[3] as Drive;
}

/// What the phone reports at [t]: null for the truth, else a place, or
/// [nothing].
typedef Trouble = Point? Function(DateTime t);
const Point nothing = (0, 0);

/// Some moment in [p] that leaves room for [length] before its end.
DateTime within(Part p, Duration length, math.Random r) {
  final room = p.end.difference(p.start) - length - min * 10;
  return p.start.add(min * 5 + sec * r.nextInt(math.max(1, room.inSeconds)));
}

Trouble during(DateTime from, Duration length, Point at) =>
    (t) => t.isBefore(from) || t.isAfter(from.add(length)) ? null : at;

/// The first location after [from], and no other.
Trouble once(DateTime from, Point at) {
  DateTime? used;
  return (t) => t.isBefore(from) || (used ??= t) != t ? null : at;
}

Trouble silenceFirst(DateTime from, Duration length, math.Random r) {
  final silence = sec * (60 + r.nextInt(541));
  return (t) => t.isBefore(from) || t.isAfter(from.add(silence + length))
      ? null
      : t.isBefore(from.add(silence))
      ? nothing
      : airport;
}

final troubles = <String, Trouble Function(Day d, math.Random r)>{
  'None': (d, r) =>
      (t) => null,
  'One point, parked': (d, r) => once(within(d.onCampus, min, r), airport),
  'One point, driving': (d, r) => once(within(d.drive, Duration.zero, r), airport),
  '10 minutes, parked': (d, r) => during(within(d.onCampus, min * 10, r), min * 10, airport),
  '10 minutes, driving': (d, r) => during(within(d.drive, min * 10, r), min * 10, airport),
  '2 hours, parked': (d, r) => during(within(d.onCampus, min * 120, r), min * 120, airport),
  '2 hours, over a drive': (d, r) =>
      during(d.onCampus.end.subtract(min * r.nextInt(60)), min * 120, airport),
  'Back and forth': (d, r) {
    final lie = during(within(d.onCampus, min * 60, r), min * 60, airport);
    return (t) => r.nextBool() ? lie(t) : null;
  },
  'Silence first': (d, r) => silenceFirst(within(d.onCampus, min * 70, r), min * 60, r),
  'Silence first, four times': (d, r) {
    final spells = [
      for (var i = 0; i < 4; i++)
        silenceFirst(d.onCampus.start.add(min * (20 + 95 * i + r.nextInt(30))), min * 30, r),
    ];
    return (t) => spells.map((s) => s(t)).nonNulls.firstOrNull;
  },
  'From the start': (d, r) => during(Day.begin, min * 30, airport),
  'Old first location': (d, r) => once(Day.begin, (37.4220, -122.0841)),
  'Silence on the road': (d, r) {
    final length = sec * (180 + r.nextInt(421));
    return during(within(d.drive, length, r), length, nothing);
  },
  'Nearby point': (d, r) => once(
    within(d.onCampus, min, r),
    away(d.campus, 300 + r.nextDouble() * 400, r.nextDouble() * 2 * math.pi),
  ),
  'Moving false position': (d, r) {
    final lie = during(within(d.onCampus, min * 30, r), min * 30, airport);
    // Once around in about ten minutes, at 10 m/s.
    return (t) =>
        lie(t) == null ? null : away(airport, 1000, t.difference(midnight).inSeconds / 100);
  },
  'A flight': (d, r) =>
      (t) => null,
};

/// What was recorded, against what happened.
class Tally {
  int fakeStops = 0, fakeDrives = 0, stops = 0, stopsLost = 0, drives = 0, drivesLost = 0;
  Duration unsure = Duration.zero;
}

void live(Day d, Trouble trouble, {required bool check, required Tally into}) {
  final r = math.Random(d.seed * 7919);
  final seg = Segmenter(checkLocations: check);
  final stays = <Stay>[];
  final trips = <Trip>[];
  void take(List<SegmentEvent> events) {
    for (final e in events) {
      if (e is StayStarted) stays.add(e.stay);
      if (e is TripEnded) trips.add(e.trip);
      if (e is NeverLeft) {
        // What the store does with it.
        stays.removeWhere((s) => !s.arrive.isBefore(e.from));
        trips.removeWhere((x) => !x.end.isBefore(e.from));
      }
    }
  }

  final end = d.parts.last.end;
  var part = 0;
  var nextTick = Day.begin.add(min);
  var t = Day.begin;
  // As in the recording service: every 10 s, or every 30 s at a stop, and a
  // look at the clock every minute.
  while (t.isBefore(end)) {
    while (!t.isBefore(d.parts[part].end)) {
      part++;
    }
    final now = d.parts[part];
    final said = now is Flight ? nothing : trouble(t);
    final missing = r.nextDouble() < 0.02;
    final off = r.nextDouble() * 20, bearing = r.nextDouble() * 2 * math.pi;
    if (said != nothing && !missing) {
      final (real, v) = now.at(t);
      final p = away(said ?? real, off, bearing);
      take(
        seg.add(
          Fix(
            time: t,
            lat: p.$1,
            lng: p.$2,
            accuracy: 8 + off / 2,
            speed: said == null && v > 0 ? v : -1,
          ),
        ),
      );
    }
    final step = sec * (seg.isStill ? 30 : 10);
    t = t.add(step);
    while (!nextTick.isAfter(t)) {
      take(seg.tick(nextTick));
      final since = seg.unsureSince;
      if (since != null && nextTick.difference(since) >= unsureAfter) into.unsure += min;
      nextTick = nextTick.add(min);
    }
  }

  bool sameStop(Stop a, Stay b) =>
      between(a.place, (b.lat, b.lng)) <= 200 &&
      b.arrive.isBefore(a.end) &&
      (b.leave ?? end).isAfter(a.start);
  bool sameDrive(Drive a, Trip b) =>
      between(a.to, (b.to.lat, b.to.lng)) <= 200 &&
      a.start.difference(b.start).abs() <= min * 15 &&
      a.end.difference(b.end).abs() <= min * 15;
  final realStops = d.parts.whereType<Stop>().toList();
  final realDrives = d.parts.whereType<Drive>().toList();
  into
    ..fakeStops += stays.where((s) => !realStops.any((x) => sameStop(x, s))).length
    ..fakeDrives += trips.where((x) => !realDrives.any((y) => sameDrive(y, x))).length
    ..stops += realStops.length
    ..stopsLost += realStops.where((s) => !stays.any((x) => sameStop(s, x))).length
    ..drives += realDrives.length
    ..drivesLost += realDrives.where((x) => !trips.any((y) => sameDrive(x, y))).length;
}

Tally allDays(String trouble, {required bool check}) {
  final tally = Tally();
  for (var seed = firstDay; seed < firstDay + days; seed++) {
    final d = trouble == 'A flight' ? Day.flight(seed) : Day(seed);
    live(d, troubles[trouble]!(d, math.Random(seed * 104729)), check: check, into: tally);
  }
  return tally;
}

void main() {
  test('stops and drives made up or lost when the location is wrong', () async {
    final results = {
      for (final name in troubles.keys) name: {false: Tally(), true: Tally()},
    };
    final jobs = [
      for (final name in troubles.keys)
        for (final check in [false, true]) (name, check),
    ].iterator;
    Future<void> worker() async {
      while (jobs.moveNext()) {
        final (name, check) = jobs.current;
        results[name]![check] = await Isolate.run(() => allDays(name, check: check));
      }
    }

    await Future.wait([for (var i = 0; i < 6; i++) worker()]);

    // ignore: avoid_print
    void say(String s) => print(s);
    say('| Trouble | Fake stops | Fake drives | Real stops lost | Real drives lost | Not sure |');
    say('|---|---|---|---|---|---|');
    results.forEach((name, by) {
      final a = by[false]!, b = by[true]!;
      String two(int Function(Tally) f) => '${f(a)} → ${f(b)}';
      say(
        '| $name | ${two((x) => x.fakeStops)} | ${two((x) => x.fakeDrives)} | '
        '${two((x) => x.stopsLost)} of ${a.stops} | ${two((x) => x.drivesLost)} of ${a.drives} | '
        '${(b.unsure.inMinutes / days).round()} min a day |',
      );
    });
    File('evaluation/wrong-locations/results.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({
          'simulated': true,
          'days': days,
          'firstDay': firstDay,
          'rows': [
            for (final MapEntry(key: name, value: by) in results.entries)
              for (final MapEntry(key: check, value: x) in by.entries) {'trouble': name, 'check': check, 'fakeStops': x.fakeStops, 'fakeDrives': x.fakeDrives, 'stops': x.stops, 'stopsLost': x.stopsLost, 'drives': x.drives, 'drivesLost': x.drivesLost, 'unsureMinutes': x.unsure.inMinutes},
          ],
        })}\n',
      );
  });
}
