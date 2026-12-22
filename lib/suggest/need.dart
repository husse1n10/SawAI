import 'dart:math' as math;

import '../learn/routines.dart';
import 'record.dart';

/// A drive this old counts half as much as one from today.
const needHalfLife = Duration(days: 28);

/// How far back drives and dismissals count, as for routines.
const needLookback = Duration(days: 56);

/// A departure this close to the usual one is the same kind of drive.
const similarWindow = Duration(minutes: 60);

/// Speak from this score...
const needSpeakFrom = 0.6;

/// ...defer from this one, and stay quiet below it.
const needDeferFrom = 0.4;

/// The choices behind the score and the decision. The app always uses the defaults;
/// the evaluation tries others to see how much the results depend on them.
class NeedSettings {
  const NeedSettings({
    this.halfLife = needHalfLife,
    this.speakFrom = needSpeakFrom,
    this.deferFrom = needDeferFrom,
    this.fromFirstStop = true,
  });

  final Duration halfLife;
  final double speakFrom;
  final double deferFrom;

  /// Count only from the first day the stop was made. The first version of
  /// the score counted every similar day, which held new habits back.
  final bool fromFirstStop;
}

/// How likely it is that the driver wants a usual stop today.
class Need {
  const Need({required this.score, required this.stops, required this.days});

  /// 0 to 1: the share of similar days with the stop, recent days counting
  /// more, pulled towards 0.5 while there are few.
  final double score;

  /// Similar days with the stop, of [days], unweighted.
  final int stops;
  final int days;
}

/// Scores [stop] for a departure from [from] at about [minuteOfDay].
///
/// Looks at past days when the driver left the same place at about the same
/// time, on the weekdays the stop happens on, from the first day they made
/// the stop: earlier days say nothing about a habit that didn't exist yet.
/// Each dismissal of a suggestion
/// for this stop counts as one more such day without it.
Need needFor(
  Routine stop, {
  required int from,
  required int minuteOfDay,
  required DateTime now,
  required List<TripRecord> trips,
  List<SuggestionRecord> past = const [],
  NeedSettings settings = const NeedSettings(),
}) {
  final today = DateTime.utc(now.year, now.month, now.day);
  int age(DateTime t) => today.difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  bool counts(DateTime t) => age(t) > 0 && age(t) <= needLookback.inDays;
  double weight(int days) => math.pow(0.5, days / settings.halfLife.inDays).toDouble();

  final sorted = [...trips]..sort((a, b) => a.start.compareTo(b.start));
  final stoppedByAge = <int, bool>{};
  for (final (i, t) in sorted.indexed) {
    if (t.fromPlace != from || !counts(t.start)) continue;
    if (!stop.weekdays.contains(t.start.weekday)) continue;
    if (clockGap(minuteOf(t.start), minuteOfDay) > similarWindow.inMinutes) continue;
    final made = _madeStop(sorted, i, stop: stop.place, dest: stop.nextPlace);
    stoppedByAge.update(age(t.start), (before) => before || made, ifAbsent: () => made);
  }

  if (settings.fromFirstStop) {
    final firstStop = [
      for (final MapEntry(key: days, value: made) in stoppedByAge.entries)
        if (made) days,
    ].fold<int?>(null, (a, b) => a == null || b > a ? b : a);
    if (firstStop != null) stoppedByAge.removeWhere((days, _) => days > firstStop);
  }

  var stopped = 0.0, all = 0.0;
  stoppedByAge.forEach((days, made) {
    all += weight(days);
    if (made) stopped += weight(days);
  });
  for (final s in past) {
    if (s.stop == stop.place && s.at == from && s.dismissed && counts(s.madeAt)) {
      all += weight(age(s.madeAt));
    }
  }
  return Need(
    score: (stopped + 1) / (all + 2),
    stops: stoppedByAge.values.where((made) => made).length,
    days: stoppedByAge.length,
  );
}

/// Whether the journey that starts with drive [first] reached [stop] before
/// it ended: at [dest], back where it started, or after four hours.
bool _madeStop(List<TripRecord> trips, int first, {required int stop, required int? dest}) {
  final start = trips[first];
  for (final t in trips.skip(first)) {
    if (t.start.difference(start.start) > const Duration(hours: 4)) return false;
    if (t.toPlace == stop) return true;
    if (t.toPlace == dest || t.toPlace == start.fromPlace) return false;
  }
  return false;
}
