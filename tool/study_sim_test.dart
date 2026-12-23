// SIMULATED: the study's dry run. Six made-up drivers, five weeks each, go
// through the code that makes a participant's report: learning, the drive
// time comparison, the suggestion replay and the report itself. Their drives,
// estimates, answers and questions are generated, not recorded. The output
// tests the pipeline and the analysis; it is not a result.
//
//   flutter test tool/study_sim_test.dart
//
// Writes evaluation/sim/P01.json … P06.json, each marked "simulated": true,
// and questionnaire.csv with made-up answers.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/privacy/sent.dart';
import 'package:sawai/study/battery.dart';
import 'package:sawai/study/recording.dart';
import 'package:sawai/study/records.dart';
import 'package:sawai/study/report.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

const home = 1, work = 2, stopPlace = 3, weekend = 4;
const days = 35;
final first = DateTime(2027, 3, 1); // a Monday
final made = first.add(const Duration(days: days, hours: 20)); // the report

/// A regular stop on the way to or from work.
class StopPlan {
  const StopPlan(this.weekdays, {required this.onWayBack, this.extra = 8});
  final Set<int> weekdays;
  final bool onWayBack;

  /// Minutes the detour adds to the drive.
  final int extra;
}

class Driver {
  const Driver(
    this.code, {
    required this.seed,
    required this.commute,
    required this.leave,
    required this.back,
    this.noise = 10,
    this.workdays = const {1, 2, 3, 4, 5},
    this.stop,
    this.lostDays = 0,
    this.systemRestarts = 0,
    this.onlineEstimates = false,
    this.askOnline = false,
    this.questions = 6,
    this.sharesQuestions = true,
  });

  final String code;
  final int seed;

  /// Minutes, typical.
  final int commute;

  /// Minutes after midnight.
  final int leave, back;

  /// Up to ± this many minutes on every departure.
  final int noise;
  final Set<int> workdays;
  final StopPlan? stop;

  /// Days lost because Android stopped recording and nobody restarted it.
  final int lostDays;

  /// Times Android stopped recording and restarted it within minutes.
  final int systemRestarts;
  final bool onlineEstimates, askOnline;
  final int questions;
  final bool sharesQuestions;
}

const drivers = [
  // Like Maya: a long commute to the Bekaa, the pharmacy on Fridays.
  // (Every driver skips their stop one time in five.)
  Driver(
    'P01',
    seed: 1,
    commute: 70,
    leave: 7 * 60 + 50,
    back: 16 * 60 + 5,
    stop: StopPlan({5}, onWayBack: true),
  ),
  // A short city commute, bread every weekday morning, online estimates on.
  Driver(
    'P02',
    seed: 2,
    commute: 25,
    leave: 8 * 60 + 10,
    back: 17 * 60 + 30,
    stop: StopPlan({1, 2, 3, 4, 5}, onWayBack: false, extra: 4),
    onlineEstimates: true,
    askOnline: true,
    questions: 10,
  ),
  // Shifts: times move by up to 40 minutes, the gym on Tuesdays and Thursdays.
  Driver(
    'P03',
    seed: 3,
    commute: 40,
    leave: 9 * 60,
    back: 18 * 60,
    noise: 40,
    stop: StopPlan({2, 4}, onWayBack: true, extra: 12),
    askOnline: true,
  ),
  // Three days a week, fuel on Wednesdays, and a phone that kills the app.
  Driver(
    'P04',
    seed: 4,
    commute: 55,
    leave: 7 * 60 + 15,
    back: 15 * 60 + 30,
    workdays: {1, 3, 4},
    stop: StopPlan({3}, onWayBack: true, extra: 6),
    lostDays: 6,
    systemRestarts: 9,
    questions: 3,
    sharesQuestions: false,
  ),
  // Regular, no stops at all: SawAI should stay quiet.
  Driver(
    'P05',
    seed: 5,
    commute: 35,
    leave: 7 * 60 + 30,
    back: 16 * 60 + 45,
    noise: 6,
    onlineEstimates: true,
  ),
  // Bekaa again, the pharmacy on Mondays and Thursdays, two lost days.
  Driver(
    'P06',
    seed: 6,
    commute: 65,
    leave: 7 * 60 + 40,
    back: 16 * 60 + 20,
    stop: StopPlan({1, 4}, onWayBack: true, extra: 10),
    lostDays: 2,
    systemRestarts: 2,
    questions: 8,
  ),
];

/// What one simulated driver did, and what the phone would have kept.
class Simulated {
  Simulated(this.d) : r = math.Random(d.seed);
  final Driver d;
  final math.Random r;

  final visits = <Visit>[];
  final trips = <TripRecord>[];
  final sessions = <Session>[];
  final fixes = <DateTime>[];
  final estimates = <Estimate>[];
  final sent = <SentRecord>[];
  late final Set<int> lost;
  var _place = home;
  var _arrived = first.subtract(const Duration(hours: 6));
  var _byCar = false;

  int noise(int max) => r.nextInt(2 * max + 1) - max;
  Duration minutes(num m) => Duration(seconds: (m * 60).round());

  /// A drive that usually takes [typical] minutes: ±8%, longer at rush hour.
  void driveTo(int to, DateTime leave, int typical, {bool rush = false}) {
    final m = typical * (1 + (r.nextDouble() - 0.5) * 0.16) * (rush ? 1.1 : 1);
    final end = leave.add(minutes(m));
    visits.add(Visit(placeId: _place, arrive: _arrived, leave: leave, byCar: _byCar));
    trips.add(TripRecord(fromPlace: _place, toPlace: to, start: leave, end: end));
    if (d.onlineEstimates) {
      // Asked a minute before leaving; good, with some error.
      final guess = m * (1 + (r.nextDouble() - 0.5) * 0.14);
      estimates.add(
        Estimate(
          source: DriveSource.googleTraffic,
          fromPlace: _place,
          toPlace: to,
          askedAt: leave.subtract(const Duration(minutes: 1)),
          duration: minutes(guess),
        ),
      );
      sent.add(SentRecord(at: leave, service: 'googleTraffic', payload: '', ok: r.nextInt(30) > 0));
    }
    _place = to;
    _arrived = end;
    _byCar = true;
  }

  void run() {
    final lostOrder = [for (var i = 3; i < days; i++) i]..shuffle(r);
    lost = lostOrder.take(d.lostDays).toSet();
    final s = d.stop;
    final legA = (d.commute * 0.6).round(), legB = d.commute - legA;
    for (var i = 0; i < days; i++) {
      if (lost.contains(i)) continue;
      final day = first.add(Duration(days: i));
      DateTime at(int minute) => day.add(Duration(minutes: minute));
      // On a stop day they stop 4 times in 5.
      final stops = s != null && s.weekdays.contains(day.weekday) && r.nextInt(5) > 0;
      if (d.workdays.contains(day.weekday)) {
        final out = at(d.leave + noise(d.noise));
        if (stops && !s.onWayBack) {
          driveTo(stopPlace, out, legA, rush: true);
          driveTo(work, _arrived.add(Duration(minutes: 4 + r.nextInt(4))), legB + s.extra);
        } else {
          driveTo(work, out, d.commute, rush: true);
        }
        final back = at(d.back + noise(d.noise));
        if (stops && s.onWayBack) {
          driveTo(stopPlace, back, legA + s.extra, rush: true);
          driveTo(home, _arrived.add(Duration(minutes: 6 + r.nextInt(5))), legB);
        } else {
          driveTo(home, back, d.commute, rush: true);
        }
      } else if (day.weekday == DateTime.saturday && r.nextBool()) {
        final hour = 10 + r.nextInt(8);
        driveTo(weekend, at(hour * 60), 25);
        driveTo(home, at((hour + 3) * 60), 25);
      }
    }
    visits.add(Visit(placeId: _place, arrive: _arrived, byCar: _byCar));
    _record();
    _fixed();
  }

  /// Recording sessions and location times: one fix every 2 minutes (enough
  /// for gaps over 5), a few gaps a week, and the lost days.
  void _record() {
    final end = made;
    var start = first.subtract(const Duration(hours: 6));
    var bySystem = false;
    final restartDays = {for (var k = 0; k < d.systemRestarts; k++) r.nextInt(days)};
    final breaks = <(DateTime killed, DateTime restarted, bool bySystem)>[
      for (final i in lost)
        (
          first.add(Duration(days: i, hours: 6, minutes: r.nextInt(50))),
          first.add(Duration(days: i + 1, hours: 6, minutes: r.nextInt(50))),
          false,
        ),
      for (final i in restartDays.difference(lost))
        if (first.add(Duration(days: i, hours: 2 + r.nextInt(18))) case final k)
          (k, k.add(Duration(minutes: 1 + r.nextInt(10))), true),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    void fixesBetween(DateTime a, DateTime b) {
      for (var t = a; t.isBefore(b); t = t.add(const Duration(minutes: 2))) {
        // About three gaps a week, 6 to 30 minutes: tunnels, Doze.
        if (r.nextInt(720 * 7 ~/ 3) == 0) {
          t = t.add(Duration(minutes: 6 + r.nextInt(25)));
          continue;
        }
        fixes.add(t);
      }
    }

    for (final (killed, restarted, system) in breaks) {
      sessions.add(Session(start: start, bySystem: bySystem));
      fixesBetween(start, killed);
      start = restarted;
      bySystem = system;
    }
    sessions.add(Session(start: start, bySystem: bySystem));
    fixesBetween(start, end);
  }

  /// One fixed estimate per pair of places, asked once: OSRM, a little
  /// optimistic; Google without traffic, when online estimates are on.
  void _fixed() {
    final pairs = {for (final t in trips) (t.fromPlace!, t.toPlace)};
    final byPair = <(int, int), List<Duration>>{};
    for (final t in trips) {
      (byPair[(t.fromPlace!, t.toPlace)] ??= []).add(t.end.difference(t.start));
    }
    for (final (a, b) in pairs) {
      final ds = byPair[(a, b)]!..sort();
      final typical = ds[ds.length ~/ 2];
      estimates.add(
        Estimate(
          source: DriveSource.osrm,
          fromPlace: a,
          toPlace: b,
          askedAt: first,
          duration: typical * (0.78 + r.nextDouble() * 0.08),
        ),
      );
      sent.add(SentRecord(at: first, service: 'osrm', payload: '', ok: true));
      if (d.onlineEstimates) {
        estimates.add(
          Estimate(
            source: DriveSource.google,
            fromPlace: a,
            toPlace: b,
            askedAt: first,
            duration: typical * (0.9 + r.nextDouble() * 0.08),
          ),
        );
        sent.add(SentRecord(at: first, service: 'google', payload: '', ok: true));
      }
    }
  }

  LearnData get data => LearnData(
    places: [
      for (final id in [home, work, stopPlace, weekend])
        Place(id: id, lat: 33.8 + id / 100, lng: 35.5 + id / 100, visits: 1),
    ],
    visits: visits,
    trips: trips,
    daysRecorded: days - lost.length,
  );

  /// Every suggestion the replay would have made, answered: mostly "Add
  /// stop" when they did stop, and the one feedback question, sometimes.
  /// Deferred ones are mostly never seen.
  List<SuggestionRecord> suggestionsFrom(ReplayReport rep) => [
    for (final (i, (c, held)) in [
      for (final c in rep.cases) (c, false),
      for (final c in rep.held) (c, true),
    ].indexed)
      recordOf(
        c,
        id: i + 1,
        held: held,
        response: switch (r.nextInt(10)) {
          final roll when roll < (held ? 7 : 2) => null,
          < 9 => c.stopped ? SuggestionResponse.add : SuggestionResponse.straight,
          _ => SuggestionResponse.never,
        },
        useful: switch (r.nextInt(10)) {
          < 6 => true,
          < 8 => false,
          _ => null,
        },
      ),
  ];

  static const _asked = [
    ('Will I be home by T1?', 'onTime'),
    ('When should I leave for P1?', 'whenLeave'),
    ('How long to campus?', 'driveTime'),
    ('Can I stop at P1 and still be home by T1?', 'canStop'),
    ('Pharmacy on the way?', 'findStop'),
    ('When do I usually leave on Fridays?', 'usual'),
    ('Why are you quiet?', 'whyQuiet'),
    ('Any offers on my way?', 'offers'),
    ('shu l akhbar', 'help'),
  ];

  List<AskRecord> asks() => [
    for (var k = 0; k < d.questions; k++)
      if (_asked[r.nextInt(_asked.length)] case (final text, final ask))
        AskRecord(
          at: first.add(Duration(days: r.nextInt(days), hours: 8 + r.nextInt(12))),
          redacted: text,
          ask: ask,
          source: !d.askOnline
              ? AskSource.local
              : (r.nextInt(8) == 0 ? AskSource.fallback : AskSource.online),
          helped: switch (r.nextInt(10)) {
            < 6 => ask != 'help',
            < 8 => false,
            _ => null,
          },
        ),
  ];

  /// Response times and battery draw from their own random numbers, so that
  /// adding them left everything else in the dry run as it was.
  late final _extra = math.Random(d.seed * 31);

  Duration _took(int typical) =>
      Duration(milliseconds: (typical * (0.6 + 0.8 * _extra.nextDouble())).round());

  SentRecord timed(SentRecord s) => SentRecord(
    at: s.at,
    service: s.service,
    payload: s.payload,
    ok: s.ok,
    took: _took(s.service == 'ask' ? 900 : 400),
  );

  AskRecord timedAsk(AskRecord a) => AskRecord(
    at: a.at,
    redacted: a.redacted,
    ask: a.ask,
    source: a.source,
    helped: a.helped,
    took: _took(switch (a.source) {
      AskSource.local => 120,
      AskSource.online => 1000,
      AskSource.fallback => 10000,
    }),
  );

  /// Every 5 minutes: 1% an hour parked, 5% driving, charged from 11 pm.
  List<BatterySample> battery() {
    final out = <BatterySample>[];
    var level = 100.0;
    for (var t = first; t.isBefore(made); t = t.add(const Duration(minutes: 5))) {
      final plugged = t.hour >= 23 || t.hour < 6;
      final still = !trips.any((x) => !t.isBefore(x.start) && t.isBefore(x.end));
      out.add(BatterySample(at: t, percent: level.round(), plugged: plugged, still: still));
      level += (plugged ? 25 : (still ? -1 : -5) * (0.7 + 0.6 * _extra.nextDouble())) / 12;
      level = level.clamp(1, 100);
    }
    return out;
  }

  /// The routines checked on the report screen: most right.
  Map<int, bool> checks(int routines) => {
    for (var i = 0; i < routines; i++)
      if (r.nextInt(10) case final roll when roll < 9) i: roll < 8,
  };
}

void main() {
  test('SIMULATED dry run: six drivers, five weeks, through the real report', () {
    Directory('evaluation/sim').createSync(recursive: true);
    final answers = StringBuffer(
      'participant,${[for (var i = 1; i <= 10; i++) 'sus$i', for (var i = 1; i <= 9; i++) 't$i'].join(',')},'
      'battery_pct,battery_days\n',
    );
    for (final d in drivers) {
      final s = Simulated(d)..run();
      final data = s.data;
      final learned = Learned.from(data, made);
      final rep = replay(data, s.estimates);
      final asks = s.asks();
      final draft = StudyDraft(
        participant: d.code,
        platform: 'android',
        battery: batteryUse(s.battery(), s.sessions),
        made: made,
        recording: recordingStats(s.sessions, s.fixes, running: true, now: made),
        data: data,
        learned: learned,
        comparison: DriveComparison.from(data.trips, s.estimates),
        suggestions: s.suggestionsFrom(rep),
        replay: rep,
        asks: [for (final a in asks) s.timedAsk(a)],
        sent: [
          for (final x in s.sent) s.timed(x),
          // Sent only with "Ask online" on; a fallback is a request that failed.
          for (final a in asks)
            if (a.source != AskSource.local)
              s.timed(
                SentRecord(
                  at: a.at,
                  service: 'ask',
                  payload: a.redacted,
                  ok: a.source == AskSource.online,
                ),
              ),
        ],
        settings: {
          'suggestions': true,
          'onlineEstimates': d.onlineEstimates,
          'askOnline': d.askOnline,
          'downloads': true,
          'readAloud': d.seed.isEven,
        },
      );
      final j = draft.toJson(
        checks: s.checks(learned.routines.length),
        includeQuestions: d.sharesQuestions,
      );
      final file = '${const JsonEncoder.withIndent('  ').convert({'simulated': true, ...j})}\n';
      File('evaluation/sim/${d.code}.json').writeAsStringSync(file);

      // Questionnaire: leaning positive on the positive items, as a test.
      final q = math.Random(d.seed * 7);
      int likert(bool positive) => (positive ? 3 + q.nextInt(3) : 1 + q.nextInt(3));
      answers.writeln(
        [
          d.code,
          for (var i = 1; i <= 10; i++) likert(i.isOdd),
          for (var i = 1; i <= 9; i++) likert(i != 3 && i != 7),
          2 + q.nextInt(5),
          7,
        ].join(','),
      );

      // The same privacy checks as a real report.
      expect(RegExp(r'\d{1,2}:\d{2}').hasMatch(file), isFalse, reason: d.code);
      expect(RegExp(r'\d+\.\d{3,}').hasMatch(file), isFalse, reason: d.code);
      final learning = j['learning']! as Map<String, Object?>;
      expect(learning['home'], isTrue, reason: d.code);
      expect(learning['campus'], isTrue, reason: d.code);
      File('evaluation/sim/questionnaire.csv').writeAsStringSync(answers.toString());
      // ignore: avoid_print
      print(
        '${d.code}: ${data.daysRecorded} days, ${data.trips.length} drives, '
        '${learned.routines.length} routines, ${rep.cases.length} suggestions '
        '(${rep.stopped} stopped, ${rep.kept} kept), ${rep.held.length} deferred, '
        'quiet ${rep.quiet}',
      );
    }
  });
}
