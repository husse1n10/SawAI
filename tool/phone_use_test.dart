// SIMULATED drivers: does it help to know that a map was opened while parked?
// The design, and what was expected before the first run, is in
// docs/phone-use.md.
//
//   flutter test tool/phone_use_test.dart
//
// Prints the tables of docs/phone-use.md and writes
// evaluation/phone-use/results.json.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/suggest/context.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/plan.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/store.dart';

const drivers = 120, firstDriver = 1;
const weeks = 10, learnWeeks = 5;
const home = 1, campus = 2, pharmacy = 3;
final monday = DateTime(2027, 2, 1);
final places = [
  for (final id in [home, campus, pharmacy]) Place(id: id, lat: 0, lng: 0),
];

Duration minutes(double m) => Duration(seconds: (m * 60).round());

/// One weekday: on campus from [arrive] to [leave].
class Day {
  Day(this.date);
  final DateTime date;
  late DateTime arrive, leave;
  late bool stops, usual;

  /// When a map was opened on campus, and whether it was to leave.
  final opened = <({DateTime at, bool toLeave})>[];
}

class Driver {
  Driver(int seed) : _r = math.Random(seed) {
    final opensToLeave = const [0.3, 0.6, 0.9][seed % 3];
    final looksUp = const [0.0, 0.1, 1 / 3][(seed ~/ 3) % 3];
    looksThingsUp = looksUp;
    final usualLeave = 13 * 60 + _r.nextInt(4 * 60 + 1);
    final toStop = 15 + _r.nextDouble() * 25, onward = 10 + _r.nextDouble() * 20;
    final weekdays = ([1, 2, 3, 4, 5]..shuffle(_r)).take(2).toSet();
    double noisy(double m) => m * (1 + 0.08 * _normal());

    var here = home;
    var since = monday.subtract(const Duration(hours: 6));
    var byCar = false;
    void driveTo(int to, DateTime leave, double length) {
      visits.add(Visit(placeId: here, arrive: since, leave: leave, byCar: byCar));
      since = leave.add(minutes(length));
      trips.add(TripRecord(fromPlace: here, toPlace: to, start: leave, end: since));
      here = to;
      byCar = true;
    }

    for (var i = 0; i < weeks * 7; i++) {
      final date = DateTime(monday.year, monday.month, monday.day + i);
      if (date.weekday > DateTime.friday) continue;
      final d = Day(date);
      driveTo(campus, date.add(minutes(7 * 60 + 30 + 10 * _normal())), noisy(toStop + onward - 4));
      d.arrive = since;
      d.usual = _r.nextDouble() >= 0.25;
      var leave = usualLeave + 10.0 * (_r.nextDouble() * 2 - 1);
      if (!d.usual) leave += (45 + _r.nextDouble() * 135) * (_r.nextBool() ? 1 : -1);
      d.leave = date.add(minutes(leave));
      d.stops = weekdays.contains(date.weekday) && _r.nextDouble() < 0.85;
      if (_r.nextDouble() < opensToLeave) {
        d.opened.add((at: d.leave.subtract(minutes(_r.nextDouble() * 3)), toLeave: true));
      }
      if (_r.nextDouble() < looksUp) {
        final onCampus = d.leave.difference(d.arrive).inSeconds / 60;
        d.opened.add((at: d.arrive.add(minutes(_r.nextDouble() * onCampus)), toLeave: false));
      }
      d.opened.sort((a, b) => a.at.compareTo(b.at));
      if (d.stops) {
        driveTo(pharmacy, d.leave, noisy(toStop));
        driveTo(home, since.add(minutes(6 + _r.nextDouble() * 4)), noisy(onward));
      } else {
        driveTo(home, d.leave, noisy(toStop + onward - 4));
      }
      days.add(d);
    }
    visits.add(Visit(placeId: here, arrive: since, byCar: byCar));
  }

  final math.Random _r;
  late final double looksThingsUp;
  final visits = <Visit>[];
  final trips = <TripRecord>[];
  final days = <Day>[];

  double _normal() =>
      math.sqrt(-2 * math.log(1 - _r.nextDouble())) * math.cos(2 * math.pi * _r.nextDouble());

  /// What is known at [t].
  LearnData knownAt(DateTime t) => LearnData(
    places: places,
    visits: [
      for (final v in visits)
        if (v.arrive.isBefore(t))
          Visit(
            placeId: v.placeId,
            arrive: v.arrive,
            leave: v.leave == null || v.leave!.isAfter(t) ? null : v.leave,
            byCar: v.byCar,
          ),
    ],
    trips: [
      for (final d in trips)
        if (!d.end.isAfter(t)) d,
    ],
    daysRecorded: 7,
  );
}

enum Version { without, onceADay, onceMore }

typedef Notice = ({DateTime at, DateTime departAt, bool? toLeave});

/// The notifications of one day on campus, as the recording service makes
/// them: a check every five minutes, and one within 15 seconds of a map being
/// opened.
List<Notice> notices(Day d, Version version, LearnData data, Learned learned, math.Random r) {
  // Only to save time: nothing comes of any other day or check.
  if (!learned.routines.any(
    (x) => x.type == RoutineType.stop && x.weekdays.contains(d.date.weekday),
  )) {
    return const [];
  }
  final windows = plannedDrives(
    from: campus,
    midnight: d.date,
    routines: learned.routines,
    trips: data.trips,
    schedule: data.schedule,
    kinds: learned.kinds,
    longestTo: (_, _) => null,
  );
  bool expected(DateTime t) => windows.any((w) => !t.isBefore(w.opens) && !t.isAfter(w.closes));

  final checks = <({DateTime at, bool? toLeave})>[
    for (
      var t = d.arrive.add(minutes(4 + r.nextDouble() * 5));
      t.isBefore(d.leave);
      t = t.add(const Duration(minutes: 5))
    )
      if (expected(t)) (at: t, toLeave: null),
    if (version != Version.without)
      for (final o in d.opened)
        if (o.at.add(const Duration(seconds: 15)) case final t when t.isBefore(d.leave))
          (at: t, toLeave: o.toLeave),
  ]..sort((a, b) => a.at.compareTo(b.at));
  final out = <Notice>[];
  final made = <SuggestionRecord>[];
  for (final c in checks) {
    if (version == Version.onceADay && made.isNotEmpty) break;
    final decision = decide(
      suggestInputFor(
        at: campus,
        now: c.at,
        data: data,
        learned: learned,
        estimates: const [],
        homeBy: null,
        past: made,
        leaving: c.toLeave != null,
      ),
    );
    final (s, held) = switch (decision) {
      Speak(:final suggestion) => (suggestion, false),
      Defer(:final suggestion) => (suggestion, true),
      Quiet() => (null, false),
    };
    if (s == null) continue;
    made.add(
      SuggestionRecord(
        id: made.length + 1,
        madeAt: c.at,
        at: s.at,
        stop: s.stop,
        dest: s.dest,
        departAt: s.departAt,
        arriveAt: s.arriveAt,
        promised: s.promised,
        dwell: s.dwell,
        weekdays: s.weekdays,
        held: held,
      ),
    );
    if (!held) out.add((at: c.at, departAt: s.departAt, toLeave: c.toLeave));
  }
  return out;
}

class Tally {
  int days = 0, told = 0, right = 0;
}

class Totals {
  /// Days with the stop: usual departures, earlier ones and later ones.
  final wanted = {
    for (final k in const ['usual', 'earlier', 'later']) k: Tally(),
  };
  int notices = 0, withoutStop = 0, second = 0, looking = 0, lookingOften = 0;
}

void main() {
  test('a map opened while parked, on simulated drivers', () {
    final all = [for (var i = 0; i < drivers; i++) Driver(firstDriver + i)];
    final totals = {for (final v in Version.values) v: Totals()};
    for (final (i, driver) in all.indexed) {
      for (final (n, d) in driver.days.indexed) {
        if (n < learnWeeks * 5) continue;
        // Routines change little within a day, so they are worked out once.
        final data = driver.knownAt(d.arrive.add(const Duration(minutes: 1)));
        final learned = Learned.from(data, d.arrive);
        for (final v in Version.values) {
          final t = totals[v]!;
          final said = notices(d, v, data, learned, math.Random(1000 * i + n));
          t.notices += said.length;
          if (said.length > 1) t.second++;
          final looking = said.where((s) => s.toLeave == false).length;
          t.looking += looking;
          if (driver.looksThingsUp > 0.3) t.lookingOften += looking;
          if (!d.stops) {
            t.withoutStop += said.length;
            continue;
          }
          final usual = driver.days.where((x) => x.usual).first;
          final early = d.leave.difference(d.date) < usual.leave.difference(usual.date);
          final w = t.wanted[d.usual ? 'usual' : (early ? 'earlier' : 'later')]!;
          w.days++;
          if (said.isEmpty) continue;
          w.told++;
          if (d.leave.difference(said.last.departAt).abs() <= const Duration(minutes: 10)) {
            w.right++;
          }
        }
      }
    }

    // ignore: avoid_print
    void say(String s) => print(s);
    String pct(int n, int of) => of == 0 ? '–' : '${(100 * n / of).round()}%';
    const names = {
      Version.without: 'Without',
      Version.onceADay: 'With, at most one a day',
      Version.onceMore: 'With, and once more',
    };
    say(
      '| Version | Usual: told | right time | Earlier: told | right time | Later: told | right time |',
    );
    say('|---|---|---|---|---|---|---|');
    totals.forEach((v, t) {
      say(
        '| ${names[v]} | ${[
          for (final w in t.wanted.values) ...[pct(w.told, w.days), pct(w.right, w.days)],
        ].join(' | ')} |',
      );
    });
    say('days: ${totals[Version.without]!.wanted.map((k, w) => MapEntry(k, w.days))}');
    say('');
    say(
      '| Version | Notifications | On days without the stop | Second in a day | Only looking something up | …by those who often do |',
    );
    say('|---|---|---|---|---|---|');
    String each(int n, [int of = drivers]) => (n / of).toStringAsFixed(2);
    final often = all.where((d) => d.looksThingsUp > 0.3).length;
    totals.forEach((v, t) {
      say(
        '| ${names[v]} | ${each(t.notices)} | ${each(t.withoutStop)} | ${each(t.second)} | ${each(t.looking)} | ${each(t.lookingOften, often)} |',
      );
    });

    File('evaluation/phone-use/results.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({
          'simulated': true,
          'drivers': drivers,
          'firstDriver': firstDriver,
          'weeksCounted': weeks - learnWeeks,
          'versions': {
            for (final MapEntry(key: v, value: t) in totals.entries) v.name: {
                for (final MapEntry(key: k, value: w) in t.wanted.entries) k: {'days': w.days, 'told': w.told, 'rightTime': w.right},
                'notifications': t.notices,
                'onDaysWithoutTheStop': t.withoutStop,
                'secondInADay': t.second,
                'onlyLooking': t.looking,
              },
          },
        })}\n',
      );
  });
}
