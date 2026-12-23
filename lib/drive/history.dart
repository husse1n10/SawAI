import '../learn/routines.dart';

/// How long a drive usually takes, from the driver's own earlier drives.
class HistoryTime {
  const HistoryTime(this.duration, {required this.samples, required this.sameTime});

  /// Median of the drives used.
  final Duration duration;

  /// How many drives it is based on.
  final int samples;

  /// True when those drives left at about the same time of day.
  final bool sameTime;
}

bool _weekend(DateTime t) => t.weekday == DateTime.saturday || t.weekday == DateTime.sunday;

/// The usual time for [from] → [to] when leaving at [at], from [trips]
/// that ended before [at].
///
/// Traffic depends on the hour and on weekday versus weekend, so it uses the
/// closest match that has drives: the same kind of day within ±[windowMin]
/// minutes, then any day within the window, then every drive between the
/// two places. A match counts as such from [minSamples] drives.
HistoryTime? historyTime(
  List<TripRecord> trips,
  int from,
  int to,
  DateTime at, {
  int windowMin = 60,
  int minSamples = 1,
}) {
  final pair = [
    for (final t in trips)
      if (t.fromPlace == from && t.toPlace == to && !t.end.isAfter(at)) t,
  ];
  if (pair.isEmpty) return null;
  bool nearInTime(TripRecord t) => clockGap(minuteOf(t.start), minuteOf(at)) <= windowMin;
  final sameDay = [
    for (final t in pair)
      if (nearInTime(t) && _weekend(t.start) == _weekend(at)) t,
  ];
  final anyDay = [
    for (final t in pair)
      if (nearInTime(t)) t,
  ];
  final (used, sameTime) = sameDay.length >= minSamples
      ? (sameDay, true)
      : anyDay.length >= minSamples
      ? (anyDay, true)
      : (pair, false);
  final d = [for (final t in used) t.end.difference(t.start)]..sort();
  final mid = d.length ~/ 2;
  return HistoryTime(
    d.length.isOdd ? d[mid] : (d[mid - 1] + d[mid]) ~/ 2,
    samples: used.length,
    sameTime: sameTime,
  );
}

/// Where the driver probably goes on leaving [from] at [at]: places they
/// drove to from there before, those reached at about this time of day
/// first, then the most frequent.
List<int> likelyDestinations(
  List<TripRecord> trips,
  int from,
  DateTime at, {
  int max = 2,
  int windowMin = 60,
}) {
  final near = <int, int>{};
  final all = <int, int>{};
  for (final t in trips) {
    if (t.fromPlace != from || t.toPlace == from) continue;
    all[t.toPlace] = (all[t.toPlace] ?? 0) + 1;
    if (clockGap(minuteOf(t.start), minuteOf(at)) <= windowMin) {
      near[t.toPlace] = (near[t.toPlace] ?? 0) + 1;
    }
  }
  final ranked = all.keys.toList()
    ..sort((a, b) {
      final c = (near[b] ?? 0).compareTo(near[a] ?? 0);
      return c != 0 ? c : all[b]!.compareTo(all[a]!);
    });
  return ranked.take(max).toList();
}
