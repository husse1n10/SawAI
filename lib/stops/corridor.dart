import 'dart:math' as math;

import '../drive/route_time.dart';
import '../learn/routines.dart';
import '../trips/geo.dart';
import 'poi.dart';

/// A shop close to the road the driver actually drives.
class OnTheWay {
  const OnTheWay(this.poi, {required this.offM, required this.alongM, required this.added});

  final Poi poi;

  /// How far it is from the road.
  final double offM;

  /// How far along the drive it is, from the start.
  final double alongM;

  /// The detour there and back, plus a usual stop of its kind.
  final Duration added;
}

/// Shops further than this from the road are not "on the way".
const maxOffM = 300.0;

/// Shops this close to where the drive starts or ends are not on the way:
/// they are next to a place the driver is at anyway.
const endsM = 200.0;

/// While driving, a shop closer than this may already be behind.
const aheadM = 200.0;

/// Speed for the short detour off the road, in town.
const detourSpeedMs = 25 / 3.6;

/// The most recent drive from [from] to [to], whose recorded path stands for
/// the usual way.
TripRecord? latestTrip(List<TripRecord> trips, int from, int to) {
  TripRecord? best;
  for (final t in trips) {
    if (t.fromPlace != from || t.toPlace != to) continue;
    if (best == null || t.start.isAfter(best.start)) best = t;
  }
  return best;
}

/// The most recent way from [from] to [to]: straight there, or if they never
/// drove that, with one stop no longer than a meal.
({DateTime start, DateTime end})? latestWay(List<TripRecord> trips, int from, int to) {
  final direct = latestTrip(trips, from, to);
  if (direct != null) return (start: direct.start, end: direct.end);
  TripRecord? first, second;
  for (final a in trips) {
    if (a.fromPlace != from || first != null && !a.start.isAfter(first.start)) continue;
    for (final b in trips) {
      if (b.fromPlace != a.toPlace || b.toPlace != to || !_soonAfter(a, b)) continue;
      (first, second) = (a, b);
    }
  }
  return first == null ? null : (start: first.start, end: second!.end);
}

/// The drives from [from] to [to] with one stop on the way, each as one drive
/// without the time at the stop. For someone who always stops there, it is the
/// only way to know how long that road takes.
List<TripRecord> joinedTrips(List<TripRecord> trips, int from, int to) => [
  for (final a in trips)
    if (a.fromPlace == from && a.toPlace != to)
      for (final b in trips)
        if (b.fromPlace == a.toPlace && b.toPlace == to && _soonAfter(a, b))
          TripRecord(
            fromPlace: from,
            toPlace: to,
            start: a.start,
            end: a.end.add(b.end.difference(b.start)),
          ),
];

/// Whether [b] sets off after [a], with no more than a meal in between.
bool _soonAfter(TripRecord a, TripRecord b) {
  final stop = b.start.difference(a.end);
  return !stop.isNegative && stop <= longestStop(Category.food);
}

/// A recorded drive's fixes, one point every [everyM] or so, so a long drive
/// stays a few hundred points.
List<LatLng> thinPath(List<Fix> fixes, {double everyM = 50}) {
  final out = <LatLng>[];
  Fix? last;
  for (final f in fixes) {
    if (last != null && fixDistanceM(last, f) < everyM) continue;
    out.add(LatLng(f.lat, f.lng));
    last = f;
  }
  if (fixes.isNotEmpty && last != fixes.last) out.add(LatLng(fixes.last.lat, fixes.last.lng));
  return out;
}

/// How far [p] is from [path], in metres.
double offRoadM(List<LatLng> path, LatLng p) => _onPath(path, _along(path), p.lat, p.lng).$1;

/// The shops within [maxOffM] of [path], in the order the driver passes
/// them. With their [position] while driving, only those still ahead.
/// Everything here runs on the phone: the path never leaves it.
List<OnTheWay> onTheWay(List<LatLng> path, List<Poi> pois, {LatLng? position}) {
  if (path.length < 2) return const [];
  final along = _along(path);
  final total = along.last;
  final from = position == null
      ? endsM
      : _onPath(path, along, position.lat, position.lng).$2 + aheadM;

  // A box around the path first: most of the country is far from it.
  var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
  for (final p in path) {
    minLat = math.min(minLat, p.lat);
    maxLat = math.max(maxLat, p.lat);
    minLng = math.min(minLng, p.lng);
    maxLng = math.max(maxLng, p.lng);
  }
  const padLat = maxOffM / 111320;
  final padLng = padLat / math.cos(minLat * math.pi / 180);

  final out = <OnTheWay>[];
  for (final poi in pois) {
    if (poi.lat < minLat - padLat ||
        poi.lat > maxLat + padLat ||
        poi.lng < minLng - padLng ||
        poi.lng > maxLng + padLng) {
      continue;
    }
    final (bestOff, bestAlong) = _onPath(path, along, poi.lat, poi.lng);
    if (bestOff > maxOffM || bestAlong < from || bestAlong > total - endsM) continue;
    out.add(
      OnTheWay(
        poi,
        offM: bestOff,
        alongM: bestAlong,
        added: Duration(seconds: (2 * bestOff / detourSpeedMs).round()) + usualStop(poi.category),
      ),
    );
  }
  out.sort((a, b) => a.alongM.compareTo(b.alongM));
  return out;
}

/// The distance from the start at each point of [path].
List<double> _along(List<LatLng> path) {
  final along = <double>[0];
  for (var i = 1; i < path.length; i++) {
    along.add(along.last + distanceM(path[i - 1].lat, path[i - 1].lng, path[i].lat, path[i].lng));
  }
  return along;
}

/// How far a point is from [path], and how far along it the closest point is.
(double, double) _onPath(List<LatLng> path, List<double> along, double lat, double lng) {
  var bestOff = double.infinity, bestAlong = 0.0;
  for (var i = 1; i < path.length; i++) {
    final (off, t) = _toSegment(lat, lng, path[i - 1], path[i]);
    if (off < bestOff) {
      bestOff = off;
      bestAlong = along[i - 1] + t * (along[i] - along[i - 1]);
    }
  }
  return (bestOff, bestAlong);
}

/// Distance in metres from a point to the segment a–b, and how far along
/// the segment (0 to 1) the closest point is. Flat-earth maths is fine at
/// this scale.
(double, double) _toSegment(double lat, double lng, LatLng a, LatLng b) {
  const m = 111320.0;
  final k = math.cos(a.lat * math.pi / 180);
  final bx = (b.lng - a.lng) * k * m, by = (b.lat - a.lat) * m;
  final px = (lng - a.lng) * k * m, py = (lat - a.lat) * m;
  final len2 = bx * bx + by * by;
  final t = len2 == 0 ? 0.0 : ((px * bx + py * by) / len2).clamp(0.0, 1.0);
  final dx = px - t * bx, dy = py - t * by;
  return (math.sqrt(dx * dx + dy * dy), t);
}
