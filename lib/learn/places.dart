import 'dart:math' as math;

import '../trips/geo.dart';

/// A place the driver keeps coming back to. Every stop belongs to one.
class Place {
  Place({
    required this.id,
    required this.lat,
    required this.lng,
    this.visits = 1,
    this.name,
    this.noSuggest = false,
  });

  final int id;
  double lat;
  double lng;
  int visits;

  /// Set by the user; null means SawAI names it.
  String? name;

  /// The user asked SawAI not to suggest stopping here.
  bool noSuggest;
}

enum PlaceKind { home, campus, other }

/// Stops closer than this to a place's centre are visits to that place.
/// Wider than the stop radius: indoor GPS drifts, and a campus or a mall
/// is entered from different sides.
const placeRadiusM = 150.0;

/// The closest place within [radiusM], or null for a new place.
Place? nearestPlace(
  Iterable<Place> places,
  double lat,
  double lng, {
  double radiusM = placeRadiusM,
}) {
  Place? best;
  var bestD = double.infinity;
  for (final p in places) {
    final d = distanceM(p.lat, p.lng, lat, lng);
    if (d <= radiusM && d < bestD) {
      best = p;
      bestD = d;
    }
  }
  return best;
}

/// Counts a visit and moves the centre toward it. The weight is capped, so a
/// place still follows a change (a new parking spot) after many visits.
void absorbVisit(Place p, double lat, double lng) {
  final n = math.min(p.visits, 20);
  p.lat += (lat - p.lat) / (n + 1);
  p.lng += (lng - p.lng) / (n + 1);
  p.visits++;
}

/// One stay at a place.
class Visit {
  const Visit({
    required this.placeId,
    required this.arrive,
    this.leave,
    this.byCar = false,
    this.shopPlace,
  });

  final int placeId;
  final DateTime arrive;

  /// Null while still there.
  final DateTime? leave;

  /// Reached by a drive (not a walk, and not the first stay after recording
  /// started).
  final bool byCar;

  /// The place itself, when [placeId] stands for any shop of its kind.
  final int? shopPlace;
}

/// Picks home and campus from when time is spent where.
///
/// Home: the place with the most nights (3+ hours between 22:00 and 06:00),
/// at least 3 of them. Campus: another place with the most weekdays (2+ hours
/// between 08:00 and 17:00, Monday to Friday), at least 3 of them.
Map<int, PlaceKind> inferKinds(List<Visit> visits, DateTime now) {
  final finder = KindFinder();
  for (final v in visits) {
    finder.add(v, until: v.leave ?? now);
  }
  return finder.kinds();
}

/// [inferKinds] one visit at a time, so a replay of many days doesn't count
/// the earlier ones again on each of them.
class KindFinder {
  KindFinder() : _night = _Window(22, 6), _work = _Window(8, 17, weekdaysOnly: true);
  KindFinder._(this._night, this._work);

  final _Window _night, _work;
  final _nights = <int, Map<DateTime, Duration>>{};
  final _days = <int, Map<DateTime, Duration>>{};

  void add(Visit v, {required DateTime until}) {
    _night.addTo(_nights.putIfAbsent(v.placeId, () => {}), v.arrive, until);
    _work.addTo(_days.putIfAbsent(v.placeId, () => {}), v.arrive, until);
  }

  /// A copy to add an unfinished visit to.
  KindFinder copy() {
    final c = KindFinder._(_night, _work);
    _nights.forEach((place, perDate) => c._nights[place] = {...perDate});
    _days.forEach((place, perDate) => c._days[place] = {...perDate});
    return c;
  }

  Map<int, PlaceKind> kinds() {
    final kinds = <int, PlaceKind>{};
    final home = _best(_nights, const Duration(hours: 3), minDays: 3);
    if (home != null) kinds[home] = PlaceKind.home;
    final campus = _best(_days, const Duration(hours: 2), minDays: 3, exclude: home);
    if (campus != null) kinds[campus] = PlaceKind.campus;
    return kinds;
  }
}

int? _best(
  Map<int, Map<DateTime, Duration>> byPlace,
  Duration perDay, {
  required int minDays,
  int? exclude,
}) {
  int? best;
  var bestDays = 0;
  var bestTotal = Duration.zero;
  byPlace.forEach((place, perDate) {
    if (place == exclude) return;
    final n = perDate.values.where((d) => d >= perDay).length;
    final total = perDate.values.fold(Duration.zero, (a, b) => a + b);
    if (n > bestDays || (n == bestDays && total > bestTotal)) {
      best = place;
      bestDays = n;
      bestTotal = total;
    }
  });
  return bestDays >= minDays ? best : null;
}

/// A window of the day, [fromHour, toHour), on each date. It may wrap
/// midnight. Its times are kept once made: a local DateTime looks up the time
/// zone, which is slow enough to matter over months of days.
class _Window {
  _Window(this.fromHour, this.toHour, {this.weekdaysOnly = false});

  final int fromHour, toHour;
  final bool weekdaysOnly;
  final _times = <DateTime, (DateTime, DateTime)>{};

  /// Adds the overlap of [from, to) with the window to [out], keyed by the
  /// date the window starts, as a UTC date.
  void addTo(Map<DateTime, Duration> out, DateTime from, DateTime to) {
    if (!to.isAfter(from)) return;
    final last = DateTime.utc(to.year, to.month, to.day);
    for (
      var d = DateTime.utc(from.year, from.month, from.day - 1);
      !d.isAfter(last);
      d = d.add(const Duration(days: 1))
    ) {
      if (weekdaysOnly && d.weekday > DateTime.friday) continue;
      final (start, end) = _times[d] ??= (
        DateTime(d.year, d.month, d.day, fromHour),
        DateTime(d.year, d.month, fromHour < toHour ? d.day : d.day + 1, toHour),
      );
      final s = from.isAfter(start) ? from : start;
      final e = to.isBefore(end) ? to : end;
      if (e.isAfter(s)) out[d] = (out[d] ?? Duration.zero) + e.difference(s);
    }
  }
}
