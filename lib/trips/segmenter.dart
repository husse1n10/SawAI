import 'dart:math' as math;

import 'geo.dart';

/// A place where the phone stayed put (home, campus, a pharmacy).
class Stay {
  Stay({required this.arrive, required this.lat, required this.lng, this.leave});

  final DateTime arrive;
  DateTime? leave;
  final double lat;
  final double lng;

  /// Row id once stored.
  int? id;
}

enum TripMode { drive, walk }

/// Movement between two stays.
class Trip {
  Trip({
    required this.start,
    required this.end,
    required this.distanceM,
    required this.maxSpeed,
    required this.mode,
    required this.to,
    this.from,
  });

  final DateTime start;
  final DateTime end;
  final double distanceM;

  /// Highest speed seen, m/s.
  final double maxSpeed;
  final TripMode mode;

  /// Null for the first trip after recording starts away from any stay.
  final Stay? from;
  final Stay to;
}

sealed class SegmentEvent {}

/// A stay was confirmed: the phone has been within [Segmenter.stayRadiusM]
/// for at least [Segmenter.minStay].
class StayStarted extends SegmentEvent {
  StayStarted(this.stay);
  final Stay stay;
}

/// The phone left a confirmed stay.
class StayEnded extends SegmentEvent {
  StayEnded(this.stay);
  final Stay stay;
}

/// A trip finished: it ends where the next stay begins. Always emitted right
/// after the [StayStarted] of that stay, so `trip.to` is already stored.
class TripEnded extends SegmentEvent {
  TripEnded(this.trip);
  final Trip trip;
}

/// Turns a stream of location fixes into stays and trips, online.
///
/// Classic stay-point detection: a stay is a run of fixes that remain within
/// a small radius for long enough. Short pauses (traffic lights, a queue)
/// stay part of the trip. Raw fixes are stored separately, so this can be
/// re-run offline with other thresholds.
class Segmenter {
  Segmenter({
    this.stayRadiusM = 120,
    this.minStay = const Duration(minutes: 4),
    this.maxAccuracyM = 60,
    this.driveSpeed = 7, // m/s, about 25 km/h
    this.minTripM = 300,
  });

  final double stayRadiusM;
  final Duration minStay;
  final double maxAccuracyM;
  final double driveSpeed;
  final double minTripM;

  // Candidate cluster: where the phone may be staying.
  double? _cLat, _cLng;
  int _cCount = 0;
  DateTime? _cStart;
  DateTime? _cLast;

  Stay? _stay; // confirmed and still open
  Stay? _lastStay; // most recent confirmed stay

  // Trip in progress (since leaving the last stay, or since start).
  DateTime? _tripStart;
  double _tripDist = 0;
  double _tripMaxSpeed = 0;
  double _distBeforeCandidate = 0; // jitter inside the candidate is not travel
  Fix? _prev;

  /// True while the phone is at a confirmed stay.
  bool get isStill => _stay != null;

  Stay? get currentStay => _stay;

  /// Feeds one fix. Returns what happened, in order.
  List<SegmentEvent> add(Fix f) {
    if (f.accuracy > maxAccuracyM) return const [];
    final prev = _prev;
    if (prev != null && !f.time.isAfter(prev.time)) return const [];
    _prev = f;
    final events = <SegmentEvent>[];

    final inside = _cLat != null && distanceM(_cLat!, _cLng!, f.lat, f.lng) <= stayRadiusM;
    if (inside) {
      if (_stay == null && prev != null) _travel(prev, f);
      // Running mean keeps the centre steady against GPS jitter.
      _cCount++;
      _cLat = _cLat! + (f.lat - _cLat!) / _cCount;
      _cLng = _cLng! + (f.lng - _cLng!) / _cCount;
      _cLast = f.time;
      if (_stay == null) events.addAll(_maybeConfirm(f.time));
      return events;
    }

    // Outside the candidate: either leaving a stay or still moving.
    if (_stay != null) {
      final s = _stay!..leave = _cLast;
      _stay = null;
      events.add(StayEnded(s));
      _tripStart = s.leave;
      _tripDist = 0;
      _tripMaxSpeed = 0;
    }
    _tripStart ??= f.time;
    if (prev != null) _travel(prev, f);
    _distBeforeCandidate = _tripDist;
    _cLat = f.lat;
    _cLng = f.lng;
    _cCount = 1;
    _cStart = f.time;
    _cLast = f.time;
    return events;
  }

  void _travel(Fix a, Fix b) {
    final d = fixDistanceM(a, b);
    _tripDist += d;
    final secs = b.time.difference(a.time).inMilliseconds / 1000;
    // Prefer the GPS speed; fall back to distance over time.
    final v = b.speed >= 0 ? b.speed : (secs > 0 ? d / secs : 0.0);
    _tripMaxSpeed = math.max(_tripMaxSpeed, v);
  }

  /// Call every minute or so: confirms a stay when fixes stop arriving
  /// (indoors, or the OS throttling GPS while the phone is still).
  List<SegmentEvent> tick(DateTime now) {
    if (_stay != null || _cStart == null) return const [];
    // Only if the last good fix is recent enough to trust.
    if (now.difference(_cLast!) > const Duration(minutes: 15)) return const [];
    return _maybeConfirm(now);
  }

  List<SegmentEvent> _maybeConfirm(DateTime now) {
    if (now.difference(_cStart!) < minStay) return const [];
    final stay = Stay(arrive: _cStart!, lat: _cLat!, lng: _cLng!);
    final events = <SegmentEvent>[StayStarted(stay)];

    final start = _tripStart;
    if (start != null && _distBeforeCandidate >= minTripM) {
      events.add(
        TripEnded(
          Trip(
            start: start,
            end: stay.arrive,
            distanceM: _distBeforeCandidate,
            maxSpeed: _tripMaxSpeed,
            mode: _tripMaxSpeed >= driveSpeed ? TripMode.drive : TripMode.walk,
            from: _lastStay,
            to: stay,
          ),
        ),
      );
    }
    _tripStart = null;
    _tripDist = 0;
    _tripMaxSpeed = 0;
    _distBeforeCandidate = 0;
    _stay = stay;
    _lastStay = stay;
    return events;
  }
}
