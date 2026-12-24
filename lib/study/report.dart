import 'dart:convert';

import '../drive/compare.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart' show TripRecord;
import '../learn/shop_habits.dart';
import '../privacy/sent.dart';
import '../suggest/engine.dart';
import '../suggest/record.dart';
import '../suggest/replay.dart';
import '../trips/store.dart';
import 'battery.dart';
import 'recording.dart';
import 'records.dart';

/// Bumped when the report's fields change; `evaluation/analyze.py` reads it.
/// 2: deferred suggestions counted apart from the ones with a notification.
/// 3: the platform, battery use and response times.
/// 4: habits of stopping at a kind of shop, and the suggestions they led to.
const studySchema = 4;

/// The app build, so reports from different builds can be told apart.
const studyAppVersion = '0.9';

/// What one participant's phone knows, ready to become their study report.
/// Nothing here leaves the phone until the participant shares [encode].
///
/// The report holds counts, durations and errors only: no coordinates, no
/// place names, no times of day. Lists of errors are sorted, so their order
/// says nothing about when a drive was.
class StudyDraft {
  const StudyDraft({
    required this.participant,
    required this.platform,
    required this.made,
    required this.recording,
    required this.battery,
    required this.data,
    required this.learned,
    required this.comparison,
    required this.suggestions,
    required this.replay,
    required this.asks,
    required this.sent,
    required this.settings,
  });

  final String participant;

  /// 'android' or 'ios': sensing and battery are reported apart.
  final String platform;
  final DateTime made;
  final RecordingStats recording;

  /// Null when nothing was measured.
  final BatteryUse? battery;
  final LearnData data;
  final Learned learned;
  final DriveComparison comparison;
  final List<SuggestionRecord> suggestions;
  final ReplayReport replay;
  final List<AskRecord> asks;
  final List<SentRecord> sent;
  final Map<String, bool> settings;

  int get questions => asks.length;
  int get requests => sent.length;

  /// [checks]: the participant's answer per routine, by index in
  /// `learned.routines`: true for right, false for wrong.
  Map<String, Object?> toJson({Map<int, bool> checks = const {}, bool includeQuestions = false}) {
    final routines = learned.routines.length;
    final right = checks.values.where((v) => v).length;
    final wrong = checks.values.where((v) => !v).length;
    return {
      'schema': studySchema,
      'app': studyAppVersion,
      'participant': participant,
      'platform': platform,
      'made': _date(made),
      'recording': {
        'days': data.daysRecorded,
        'hours': _r1(recording.hours),
        'sessions': recording.sessions,
        'endedUnexpectedly': recording.endedUnexpectedly,
        'restartedBySystem': recording.restartedBySystem,
        'gaps': recording.gaps,
        'gapMinutes': _min(recording.gapTime),
        'lostAfterKillMinutes': _min(recording.lostAfterKill),
      },
      'battery': switch (battery) {
        // Percentage points of the whole phone's battery, off the charger.
        final b? => {
          'parkedHours': _r1(b.stillHours),
          'parkedPercent': b.stillPercent,
          'movingHours': _r1(b.movingHours),
          'movingPercent': b.movingPercent,
          'pluggedInHours': _r1(b.pluggedHours),
        },
        null => null,
      },
      'learning': {
        'places': learned.places.length,
        'home': learned.kinds.containsValue(PlaceKind.home),
        'campus': learned.kinds.containsValue(PlaceKind.campus),
        'routines': routines,
        'routinesRight': right,
        'routinesWrong': wrong,
        'routinesNotChecked': routines - right - wrong,
        // Not among the routines above, nor checked.
        'shopHabits': learned.shopHabits.length,
      },
      'drives': data.trips.length,
      'driveTimes': {
        for (final MapEntry(key: source, value: a) in comparison.accuracy.entries)
          source.name: {
            'drives': a.drives,
            'medianAbsErrorMin': _min(a.typicalError),
            'biasMin': _min(a.bias),
            'errorsMin': _sorted([
              for (final c in comparison.drives)
                if (c.estimates[source] case final e?) e - c.actual,
            ]),
          },
      },
      'suggestions': _suggestions(),
      'replay': {
        'days': replay.days,
        'suggestions': replay.cases.length,
        'deferred': replay.held.length,
        'deferredStopped': replay.held.where((c) => c.stopped).length,
        'stopped': replay.stopped,
        'keptPromise': replay.kept,
        'typicalArrivalErrorMin': replay.typicalArrivalError == null
            ? null
            : _min(replay.typicalArrivalError!),
        'quiet': {for (final e in replay.quiet.entries) e.key.name: e.value},
      },
      'ask': _ask(includeQuestions),
      'responseMs': {
        'ask': _times([for (final a in asks) (a.source.name, a.took)]),
        // One that failed took as long as the time limit, not as the service.
        'requests': _times([
          for (final s in sent)
            if (s.ok) (s.service, s.took),
        ]),
      },
      'privacy': {
        'requests': _count(sent.map((s) => s.service)),
        'failed': sent.where((s) => !s.ok).length,
        'perDay': data.daysRecorded == 0 ? null : _r1(sent.length / data.daysRecorded),
      },
      'settings': settings,
    };
  }

  String encode({Map<int, bool> checks = const {}, bool includeQuestions = false}) =>
      const JsonEncoder.withIndent('  ')
          .convert(toJson(checks: checks, includeQuestions: includeQuestions));

  Map<String, Object?> _suggestions() {
    // For a kind of shop, any shop of that kind counts as the stop, by what was
    // known when it was suggested.
    List<TripRecord> tripsFor(SuggestionRecord r) => kindOfShop(r.stop) == null
        ? data.trips
        : asShopKinds(
            trips: data.trips,
            visits: data.visits,
            shops: shopKinds(data.nearShops, data.visits.where((v) => v.arrive.isBefore(r.madeAt))),
            kinds: learned.kinds,
          ).trips;
    List<ReplayCase> outcomesOf(List<SuggestionRecord> records) => [
      for (final r in records)
        if (_stayOf(r) case final stay?) outcomeOf(_asSuggestion(r), r.madeAt, stay, tripsFor(r)),
    ];
    final held = [
      for (final s in this.suggestions)
        if (s.held) s,
    ];
    final suggestions = [
      for (final s in this.suggestions)
        if (!s.held) s,
    ];
    final outcomes = outcomesOf(suggestions);
    return {
      // With a notification.
      'shown': suggestions.length,
      'answers': {
        for (final a in SuggestionResponse.values)
          a.name: suggestions.where((s) => s.response == a).length,
        'none': suggestions.where((s) => s.response == null).length,
      },
      'stopped': outcomes.where((o) => o.stopped).length,
      'keptPromise': outcomes.where((o) => o.keptPromise).length,
      'useful': {
        'yes': suggestions.where((s) => s.useful == true).length,
        'no': suggestions.where((s) => s.useful == false).length,
        'notAnswered': suggestions.where((s) => s.useful == null).length,
      },
      'arrivalErrorsMin': _sorted([for (final o in outcomes) ?o.arrivalError]),
      // Of the ones above, those about a kind of shop.
      'byKind': {
        'shown': suggestions.where((s) => kindOfShop(s.stop) != null).length,
        'stopped': outcomes.where((o) => o.stopped && kindOfShop(o.suggestion.stop) != null).length,
      },
      // Waited on Home only. Unanswered ones may never have been seen.
      'deferred': {
        'count': held.length,
        'answers': {
          for (final a in SuggestionResponse.values)
            a.name: held.where((s) => s.response == a).length,
          'none': held.where((s) => s.response == null).length,
        },
        'stopped': outcomesOf(held).where((o) => o.stopped).length,
      },
    };
  }

  Map<String, Object?> _ask(bool includeQuestions) => {
    'questions': asks.length,
    'source': {for (final s in AskSource.values) s.name: asks.where((a) => a.source == s).length},
    'types': _count(asks.map((a) => a.ask)),
    'notUnderstood': asks.where((a) => a.ask == 'help').length,
    'answered': {
      'yes': asks.where((a) => a.helped == true).length,
      'no': asks.where((a) => a.helped == false).length,
      'notRated': asks.where((a) => a.helped == null).length,
    },
    'questionsIncluded': includeQuestions,
    if (includeQuestions)
      'log': [
        for (final a in asks)
          {'text': a.redacted, 'type': a.ask, 'source': a.source.name, 'answered': a.helped},
      ],
  };

  /// The stay the driver was parked at when [r] was made.
  Visit? _stayOf(SuggestionRecord r) {
    for (final v in data.visits) {
      if (v.placeId != r.at || v.arrive.isAfter(r.madeAt)) continue;
      if (v.leave != null && v.leave!.isBefore(r.madeAt)) continue;
      return v;
    }
    return null;
  }
}

Suggestion _asSuggestion(SuggestionRecord r) => Suggestion(
  at: r.at,
  stop: r.stop,
  dest: r.dest,
  departAt: r.departAt,
  arriveAt: r.arriveAt,
  promised: r.promised,
  dwell: r.dwell,
  weekdays: r.weekdays,
  extra: r.extra,
);

Map<String, int> _count(Iterable<String> names) {
  final out = <String, int>{};
  for (final n in names) {
    out[n] = (out[n] ?? 0) + 1;
  }
  return out;
}

/// Milliseconds by name, sorted. Names without any are left out.
Map<String, List<int>> _times(List<(String, Duration?)> all) {
  final out = <String, List<int>>{};
  for (final (name, took) in all) {
    if (took != null) (out[name] ??= []).add(took.inMilliseconds);
  }
  for (final l in out.values) {
    l.sort();
  }
  return out;
}

double _r1(double x) => (x * 10).round() / 10;
double _min(Duration d) => _r1(d.inSeconds / 60);
List<double> _sorted(List<Duration> ds) => [for (final d in ds) _min(d)]..sort();
String _date(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
