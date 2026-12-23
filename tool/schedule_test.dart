// SIMULATED students for objective O2: does SawAI know when they will leave,
// with and without their class schedule? The design, and what was expected
// before the first run, is in docs/schedule.md.
//
//   flutter test tool/schedule_test.dart
//
// Takes under a minute. Prints the tables of docs/schedule.md and writes
// evaluation/schedule/weekly.json.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/plan.dart';

const home = 1, campus = 2;
const students = 40, weeks = 12;

/// The first run used students 1 to 60, and led to three changes. The results
/// come from new ones.
const firstStudent = 101;

/// A new timetable starts in this week (from 0).
const newTerm = 6;

/// A Monday; twelve weeks from here end before the clock change.
const year = 2027, month = 1, monday = 4;

/// A plan this close to the real departure is right.
const closeEnough = 15;

typedef Row = ({int week, bool leaving, int? learned, int? planned});

class Student {
  Student(int seed) : _r = math.Random(seed) {
    commute = 25 + _r.nextInt(46);
    stay = _r.nextInt(41);
    early = 5 + _r.nextInt(21);
    terms = [_timetable(0), _timetable(newTerm * 7)];
    _run();
  }

  final math.Random _r;

  /// Minutes: the drive, the usual stay after class, and how early they
  /// like to be.
  late final int commute, stay, early;
  late final List<List<ClassTime>> terms;
  final visits = <Visit>[];
  final trips = <TripRecord>[];

  /// Three to five days, one or two classes each. Entered on the evening
  /// before the term.
  List<ClassTime> _timetable(int firstDay) {
    final days = ([1, 2, 3, 4, 5]..shuffle(_r)).take(3 + _r.nextInt(3));
    final since = DateTime(year, month, monday + firstDay - 1, 20);
    ClassTime cls(int day, int start) =>
        ClassTime(weekday: day, start: start, end: start + 90, since: since);
    return [
      for (final d in days)
        if (const [480, 570, 660, 780][_r.nextInt(4)] case final first) ...[
          cls(d, first),
          if (_r.nextInt(3) > 0) cls(d, first + const [90, 120, 210][_r.nextInt(3)]),
        ],
    ];
  }

  void _run() {
    var place = home;
    var arrived = DateTime(year, month, monday - 1, 18);
    void go(int to, DateTime at) {
      visits.add(Visit(placeId: place, arrive: arrived, leave: at, byCar: true));
      final end = at.add(
        Duration(seconds: (commute * 60 * (0.92 + 0.16 * _r.nextDouble())).round()),
      );
      trips.add(TripRecord(fromPlace: place, toPlace: to, start: at, end: end));
      place = to;
      arrived = end;
    }

    int noise(int m) => _r.nextInt(2 * m + 1) - m;
    for (var i = 0; i < weeks * 7; i++) {
      final today = Schedule(terms[i ~/ 7 < newTerm ? 0 : 1]).on(i % 7 + 1);
      if (today.isEmpty) continue;
      DateTime at(int minute) => DateTime(year, month, monday + i, 0, minute);
      go(campus, at(today.first.start - early - commute + noise(8)));
      // One day in ten the last class is cancelled; one in six they stay on
      // for one to three hours.
      final last = today.length > 1 && _r.nextInt(10) == 0 ? today.first : today.last;
      final longer = _r.nextInt(6) == 0 ? 60 + _r.nextInt(121) : 0;
      go(home, at(last.end + math.max<int>(0, stay + noise(8)) + longer));
    }
    visits.add(Visit(placeId: place, arrive: arrived, byCar: true));
  }

  /// How far off the plan was for every drive, knowing only the days before.
  List<Row> rows() {
    final out = <Row>[];
    for (final t in trips) {
      final day = DateTime(t.start.year, t.start.month, t.start.day);
      final i = day.difference(DateTime(year, month, monday)).inDays;
      final past = [
        for (final x in trips)
          if (x.end.isBefore(day)) x,
      ];
      final seen = [
        for (final v in visits)
          if (v.arrive.isBefore(day))
            Visit(
              placeId: v.placeId,
              arrive: v.arrive,
              leave: v.leave!.isAfter(day) ? day : v.leave,
              byCar: v.byCar,
            ),
      ];
      final comparison = DriveComparison.from(past, const []);
      int? off(Schedule s) {
        final kinds = s.applyTo(inferKinds(seen, day), seen);
        final from = t.fromPlace!;
        final plans = plannedDrives(
          from: from,
          midnight: day,
          routines: findRoutines(trips: past, visits: seen, kinds: kinds, now: day),
          trips: past,
          schedule: s,
          kinds: kinds,
          longestTo: (to, at) => legTime(
            from,
            to,
            at,
            trips: past,
            estimates: const [],
            comparison: comparison,
          )?.longest,
        );
        int? best;
        for (final p in plans) {
          final d = p.leaveAt.difference(t.start).inMinutes.abs();
          if (best == null || d < best) best = d;
        }
        return best;
      }

      out.add((
        week: i ~/ 7,
        leaving: t.fromPlace == campus,
        learned: off(Schedule.none),
        planned: off(Schedule(terms[i ~/ 7 < newTerm ? 0 : 1])),
      ));
    }
    return out;
  }
}

void main() {
  test('O2: the expected departure, with and without a schedule', () async {
    final all = List<List<Row>>.filled(students, const []);
    var next = 0;
    Future<void> worker() async {
      while (next < students) {
        final i = next++;
        all[i] = await Isolate.run(() => Student(firstStudent + i).rows());
      }
    }

    final cores = math.max(1, math.min(6, Platform.numberOfProcessors - 2));
    await Future.wait([for (var c = 0; c < cores; c++) worker()]);
    final rows = [for (final r in all) ...r];

    double right(Iterable<int?> off) =>
        off.where((d) => d != null && d <= closeEnough).length / off.length;
    final out = <Map<String, Object>>[];
    for (final leaving in [true, false]) {
      // ignore: avoid_print
      print(leaving ? 'Leaving campus' : 'Leaving for class');
      for (var w = 0; w < weeks; w++) {
        final r = rows.where((r) => r.leaving == leaving && r.week == w).toList();
        final a = right(r.map((r) => r.learned)), b = right(r.map((r) => r.planned));
        out.add({
          'leaving': leaving ? 'campus' : 'home',
          'week': w + 1,
          'drives': r.length,
          'learned': a,
          'schedule': b,
        });
        String pct(double x) => '${(x * 100).round()}%'.padLeft(5);
        // ignore: avoid_print
        print('| ${w + 1} | ${r.length} | ${pct(a)} | ${pct(b)} |');
      }
    }
    Directory('evaluation/schedule').createSync(recursive: true);
    File('evaluation/schedule/weekly.json').writeAsStringSync(
      '${const JsonEncoder.withIndent(' ').convert({'simulated': true, 'students': students, 'newTermInWeek': newTerm + 1, 'withinMinutes': closeEnough, 'weeks': out})}\n',
    );
    expect(rows, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
