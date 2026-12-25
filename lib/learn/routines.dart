import 'places.dart';

/// A recorded drive between two places.
class TripRecord {
  const TripRecord({
    required this.fromPlace,
    required this.toPlace,
    required this.start,
    required this.end,
  });

  /// Null for the first drive after recording started away from any stop.
  final int? fromPlace;
  final int toPlace;
  final DateTime start;
  final DateTime end;
}

enum RoutineType {
  /// The same drive at about the same time (Home → Campus, weekdays 8:05).
  trip,

  /// A short stop at the same place at about the same time (the pharmacy,
  /// Fridays around 4:40).
  stop,
}

class Routine {
  const Routine({
    required this.type,
    required this.place,
    required this.weekdays,
    required this.minuteOfDay,
    required this.typical,
    required this.count,
    required this.lastSeen,
    this.fromPlace,
    this.nextPlace,
    this.shops = 1,
    this.varies = Duration.zero,
  });

  final RoutineType type;

  /// Trip: the destination. Stop: the place stopped at. Either may stand for
  /// a kind of shop (`anyShop`).
  final int place;

  /// Trip only: where it starts.
  final int? fromPlace;

  /// Stop only: where the driver usually goes next.
  final int? nextPlace;

  /// [DateTime.monday] to [DateTime.sunday].
  final Set<int> weekdays;

  /// Trip: usual departure. Stop: usual arrival. Minutes after midnight.
  final int minuteOfDay;

  /// Trip: usual duration. Stop: usual length of the stop.
  final Duration typical;

  /// Number of different days it happened on.
  final int count;
  final DateTime lastSeen;

  /// Stop only: at how many different places. More than one for a kind of shop.
  final int shops;

  /// Stop only: how much longer than [typical] it can take, so that nine in ten
  /// of their stops are covered. Zero when that is within [steadyStop].
  final Duration varies;
}

/// A stop that varies by this much is as good as always the same: the rounding
/// of the promised time covers it.
const steadyStop = Duration(minutes: 5);

/// Finds routines in the last [lookback] of data.
///
/// A routine is something that happened on at least [minDays] different days
/// within ±[windowMin] minutes of the same time of day. Deliberately simple
/// and explainable: every routine can be traced back to the days it came
/// from.
List<Routine> findRoutines({
  required List<TripRecord> trips,
  required List<Visit> visits,
  required Map<int, PlaceKind> kinds,
  required DateTime now,
  int minDays = 3,
  int windowMin = 45,
  Duration lookback = const Duration(days: 56),
  Duration maxStop = const Duration(minutes: 60),
}) {
  final since = now.subtract(lookback);
  final out = <Routine>[];

  // 1. The same drive at about the same time.
  final byPair = <(int, int), List<TripRecord>>{};
  for (final t in trips) {
    final from = t.fromPlace;
    if (from == null || from == t.toPlace || t.start.isBefore(since)) continue;
    byPair.putIfAbsent((from, t.toPlace), () => []).add(t);
  }
  byPair.forEach((pair, list) {
    for (final g in _byTimeOfDay(list, (t) => t.start, windowMin)) {
      final days = _distinctDays(g.map((t) => t.start));
      if (days.length < minDays) continue;
      out.add(
        Routine(
          type: RoutineType.trip,
          fromPlace: pair.$1,
          place: pair.$2,
          weekdays: _weekdayPattern(days),
          minuteOfDay: _medianMinute(g.map((t) => t.start).toList()),
          typical: _median(g.map((t) => t.end.difference(t.start)).toList()),
          count: days.length,
          lastSeen: g.map((t) => t.start).reduce(_later),
        ),
      );
    }
  });

  // 2. Short stops at the same place at about the same time. Home and
  // campus are where the day happens, not errands.
  final byPlace = <int, List<Visit>>{};
  for (final v in visits) {
    final leave = v.leave;
    if (!v.byCar || leave == null || v.arrive.isBefore(since)) continue;
    if ((kinds[v.placeId] ?? PlaceKind.other) != PlaceKind.other) continue;
    if (leave.difference(v.arrive) > maxStop) continue;
    byPlace.putIfAbsent(v.placeId, () => []).add(v);
  }
  byPlace.forEach((place, list) {
    for (final g in _byTimeOfDay(list, (v) => v.arrive, windowMin)) {
      final days = _distinctDays(g.map((v) => v.arrive));
      if (days.length < minDays) continue;
      out.add(
        Routine(
          type: RoutineType.stop,
          place: place,
          nextPlace: _usualNext(place, g, trips),
          weekdays: _weekdayPattern(days),
          minuteOfDay: _medianMinute(g.map((v) => v.arrive).toList()),
          typical: _median([for (final v in g) v.leave!.difference(v.arrive)]),
          varies: _varies([for (final v in g) v.leave!.difference(v.arrive)]),
          count: days.length,
          lastSeen: g.map((v) => v.arrive).reduce(_later),
          shops: {for (final v in g) v.shopPlace ?? v.placeId}.length,
        ),
      );
    }
  });

  out.sort((a, b) {
    final c = b.count.compareTo(a.count);
    return c != 0 ? c : a.minuteOfDay.compareTo(b.minuteOfDay);
  });
  return out;
}

DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

/// Minutes after midnight.
int minuteOf(DateTime t) => t.hour * 60 + t.minute;

/// Distance in minutes between two times of day, across midnight too.
int clockGap(int a, int b) {
  final d = (a - b).abs();
  return d < 720 ? d : 1440 - d;
}

/// Splits [items] into groups that fall within ±[window] minutes of one
/// anchor time of day. Takes the biggest group first, then repeats.
List<List<T>> _byTimeOfDay<T>(List<T> items, DateTime Function(T) at, int window) {
  final left = [for (final x in items) (x, minuteOf(at(x)))];
  final groups = <List<T>>[];
  while (left.isNotEmpty) {
    // Items at the same minute have the same group: the first one stands
    // for all of them.
    var anchor = left.first.$2, most = 0;
    for (final m in {for (final (_, m) in left) m}) {
      final n = left.where((b) => clockGap(b.$2, m) <= window).length;
      if (n > most) (anchor, most) = (m, n);
    }
    bool inGroup((T, int) b) => clockGap(b.$2, anchor) <= window;
    groups.add([
      for (final b in left)
        if (inGroup(b)) b.$1,
    ]);
    left.removeWhere(inGroup);
  }
  return groups;
}

/// The weekday of each different date in [times], by date. The keys are
/// plain numbers: making a local DateTime looks up the time zone, which is
/// slow enough to matter in a replay of many days.
Map<int, int> _distinctDays(Iterable<DateTime> times) => {
  for (final t in times) (t.year * 100 + t.month) * 100 + t.day: t.weekday,
};

/// Weekdays seen at least twice; with too little data for that, every
/// weekday seen.
Set<int> _weekdayPattern(Map<int, int> days) {
  final counts = <int, int>{};
  for (final weekday in days.values) {
    counts[weekday] = (counts[weekday] ?? 0) + 1;
  }
  final repeated = {
    for (final e in counts.entries)
      if (e.value >= 2) e.key,
  };
  return repeated.isNotEmpty ? repeated : counts.keys.toSet();
}

/// Median time of day, measured around the first item so a group that
/// spans midnight still averages correctly.
int _medianMinute(List<DateTime> times) {
  final anchor = minuteOf(times.first);
  final offsets = [
    for (final t in times)
      () {
        var d = minuteOf(t) - anchor;
        if (d > 720) d -= 1440;
        if (d < -720) d += 1440;
        return d;
      }(),
  ]..sort();
  return (anchor + offsets[offsets.length ~/ 2]) % 1440;
}

Duration _median(List<Duration> values) {
  final sorted = [...values]..sort();
  return sorted[sorted.length ~/ 2];
}

/// See [Routine.varies].
Duration _varies(List<Duration> stops) {
  final sorted = [...stops]..sort();
  final long = sorted[(sorted.length * 0.9).ceil() - 1] - _median(stops);
  return long > steadyStop ? long : Duration.zero;
}

/// The place most often driven to right after these stops.
int? _usualNext(int place, List<Visit> stops, List<TripRecord> trips) {
  final counts = <int, int>{};
  for (final v in stops) {
    final leave = v.leave!;
    for (final t in trips) {
      if (t.fromPlace != place) continue;
      final gap = t.start.difference(leave).inMinutes;
      if (gap >= -1 && gap <= 30) {
        counts[t.toPlace] = (counts[t.toPlace] ?? 0) + 1;
        break;
      }
    }
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}
