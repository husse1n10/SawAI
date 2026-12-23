// SIMULATED journeys for objective O5: the fixed rule and the need score,
// replayed over the same drives. The design, and what was expected before the
// first run, is in docs/baselines.md.
//
//   flutter test tool/baselines_test.dart
//
// Takes about two minutes. Writes evaluation/baselines/journeys.json (counts
// per driver); then evaluation/baselines.py makes the tables and the figure.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/need.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

const home = 1, work = 2, shop = 3, outing = 9;
const weeks = 10, driversPerKind = 10;

/// The first run used drivers 1 to 10 of each kind, and led to a change in
/// the score. The results come from 10 new ones.
const firstDriver = 51;

/// A Monday; ten weeks from here stay clear of the clock change.
const year = 2027, month = 1, monday = 4;

const mo = DateTime.monday, tu = DateTime.tuesday, we = DateTime.wednesday;
const th = DateTime.thursday, fr = DateTime.friday;

/// Settings tried for the sensitivity table, one change at a time.
const tried = {
  'half-life 14 days': NeedSettings(halfLife: Duration(days: 14)),
  'half-life 56 days': NeedSettings(halfLife: Duration(days: 56)),
  'speak from 50%': NeedSettings(speakFrom: 0.5),
  'speak from 70%': NeedSettings(speakFrom: 0.7),
};

/// Chance of wanting the stop in [week] (from 0) on workday [day].
typedef Wants = double Function(int week, int day);

class Kind {
  const Kind(this.name, this.wants, {this.morning = false, this.deadline = false, this.shops = 1});
  final String name;
  final Wants wants;

  /// On the way to work instead of on the way home.
  final bool morning;

  /// Stops only when it still gets them home by their goal.
  final bool deadline;

  /// More than one: a different shop each time.
  final int shops;
}

final kinds = [
  Kind('weekly', (w, d) => d == fr ? 0.9 : 0),
  Kind('daily', (w, d) => 0.9, morning: true),
  Kind('twice', (w, d) => d == mo || d == th ? 0.8 : 0),
  Kind('sometimes', (w, d) => 0.35),
  Kind('quits', (w, d) => d == fr && w < 5 ? 0.95 : 0),
  Kind('moves', (w, d) => d == (w < 5 ? fr : we) ? 0.9 : 0),
  Kind('fades', (w, d) => d == tu || d == th ? 0.9 - 0.8 * w / (weeks - 1) : 0),
  Kind('starts', (w, d) => (d == mo || d == we) && w >= 4 ? 0.9 : 0),
  Kind('deadline', (w, d) => d == fr ? 0.95 : 0, deadline: true),
  Kind('none', (w, d) => 0.4, shops: 4),
];

/// One driver's ten weeks.
class Journeys {
  Journeys(this.kind, this.seed)
    : _times = math.Random(seed * 1000 + 1),
      _wants = math.Random(seed * 1000 + 2) {
    commute = 25 + _times.nextInt(46);
    leave = 7 * 60 + 15 + _times.nextInt(76);
    back = 15 * 60 + 30 + _times.nextInt(121);
    detour = 3 + _times.nextInt(8);
    noise = kind.deadline ? 30 : 8 + _times.nextInt(8);
    _run();
  }

  final Kind kind;
  final int seed;
  final math.Random _times, _wants;

  /// Minutes.
  late final int commute, leave, back, detour, noise;

  /// Leaving at the usual time with the stop is just in time.
  int? get homeBy => kind.deadline ? back + commute + detour + 22 : null;

  final visits = <Visit>[];
  final trips = <TripRecord>[];
  int stops = 0;

  var _place = home;
  var _arrived = DateTime(year, month, monday - 1, 18);
  var _byCar = false;

  DateTime _at(int day, int minute) => DateTime(year, month, monday + day, 0, minute);

  /// ±8% around [typical].
  Duration _drive(num typical) =>
      Duration(seconds: (typical * 60 * (0.92 + 0.16 * _times.nextDouble())).round());

  void _go(int to, DateTime at, Duration length) {
    visits.add(Visit(placeId: _place, arrive: _arrived, leave: at, byCar: _byCar));
    trips.add(TripRecord(fromPlace: _place, toPlace: to, start: at, end: at.add(length)));
    _place = to;
    _arrived = at.add(length);
    _byCar = true;
  }

  void _commute(int to, DateTime at, {required bool wanted, required int place}) {
    final a = _drive(commute * 0.6 + detour), b = _drive(commute * 0.4), direct = _drive(commute);
    final dwell = Duration(minutes: 5 + _times.nextInt(6));
    var stop = wanted;
    if (stop && kind.deadline) {
      final day = DateTime(at.year, at.month, at.day);
      stop = !at.add(a + dwell + b).isAfter(day.add(Duration(minutes: homeBy!)));
    }
    if (stop) {
      stops++;
      _go(place, at, a);
      _go(to, _arrived.add(dwell), b);
    } else {
      _go(to, at, direct);
    }
  }

  void _run() {
    int jitter() => _times.nextInt(2 * noise + 1) - noise;
    for (var i = 0; i < weeks * 7; i++) {
      final week = i ~/ 7, day = i % 7 + 1;
      if (day <= DateTime.friday) {
        final wanted = _wants.nextDouble() < kind.wants(week, day);
        final place = shop + _wants.nextInt(kind.shops);
        _commute(work, _at(i, leave + jitter()), wanted: wanted && kind.morning, place: place);
        _commute(home, _at(i, back + jitter()), wanted: wanted && !kind.morning, place: place);
      } else if (day == DateTime.saturday && _times.nextBool()) {
        final hour = 10 + _times.nextInt(7);
        _go(outing, _at(i, hour * 60), _drive(25));
        _go(home, _at(i, (hour + 3) * 60), _drive(25));
      }
    }
    visits.add(Visit(placeId: _place, arrive: _arrived, byCar: _byCar));
  }

  /// The same answer on the same day, whichever rule made the suggestion.
  SimulatedAnswer answer(ReplayCase c, {required bool held}) {
    final r = math.Random(seed * 1000 + c.madeAt.difference(DateTime(year)).inDays);
    final seen = r.nextInt(10) < 3, taps = r.nextInt(10);
    if (held && !seen) return (response: null, useful: null);
    return (
      response: c.stopped
          ? (taps < 8 ? SuggestionResponse.add : null)
          : (taps < 5 ? SuggestionResponse.straight : null),
      useful: null,
    );
  }

  Map<String, int> replayed(SuggestRule rule, NeedSettings settings) {
    final r = replay(
      LearnData(places: const [], visits: visits, trips: trips, daysRecorded: weeks * 7),
      const [],
      homeBy: homeBy,
      rule: rule,
      settings: settings,
      respond: answer,
    );
    final cards = r.held.where((c) => c.stopped).length;
    return {
      'acted': r.stopped,
      'unwanted': r.cases.length - r.stopped,
      'kept': r.kept,
      'cardsWanted': cards,
      'cardsUnwanted': r.held.length - cards,
    };
  }
}

Map<String, Object?> runDriver(int kind, int n) {
  final j = Journeys(kinds[kind], kind * 100 + n);
  return {
    'kind': j.kind.name,
    'driver': n,
    'stops': j.stops,
    'fixed': j.replayed(SuggestRule.fixed, const NeedSettings()),
    'needFirst': j.replayed(SuggestRule.need, const NeedSettings(fromFirstStop: false)),
    'need': j.replayed(SuggestRule.need, const NeedSettings()),
    'settings': {
      for (final MapEntry(key: name, value: s) in tried.entries)
        name: j.replayed(SuggestRule.need, s),
    },
  };
}

void main() {
  test('the app\'s settings are the ones compared', () {
    expect(needHalfLife.inDays, 28);
    expect(needSpeakFrom, 0.6);
    expect(needDeferFrom, 0.4);
  });

  test('O5: both rules on the same simulated journeys', () async {
    final jobs = [
      for (var k = 0; k < kinds.length; k++)
        for (var n = firstDriver; n < firstDriver + driversPerKind; n++) (k, n),
    ];
    final rows = List<Map<String, Object?>?>.filled(jobs.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < jobs.length) {
        final i = next++;
        final (k, n) = jobs[i];
        rows[i] = await Isolate.run(() => runDriver(k, n));
      }
    }

    final cores = math.max(1, math.min(6, Platform.numberOfProcessors - 2));
    await Future.wait([for (var c = 0; c < cores; c++) worker()]);

    Directory('evaluation/baselines').createSync(recursive: true);
    const json = JsonEncoder.withIndent(' ');
    File('evaluation/baselines/journeys.json').writeAsStringSync(
      '${json.convert({'simulated': true, 'weeks': weeks, 'halfLifeDays': needHalfLife.inDays, 'speakFrom': needSpeakFrom, 'deferFrom': needDeferFrom, 'drivers': rows})}\n',
    );
    for (final r in rows) {
      final fixed = r!['fixed']! as Map<String, int>, need = r['need']! as Map<String, int>;
      final stops = r['stops']! as int;
      // Nothing is counted twice, and every wanted stop is a real one.
      expect(fixed['acted'], lessThanOrEqualTo(stops));
      expect(need['acted']! + need['cardsWanted']!, lessThanOrEqualTo(stops));
      expect(fixed['cardsWanted']! + fixed['cardsUnwanted']!, 0);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
