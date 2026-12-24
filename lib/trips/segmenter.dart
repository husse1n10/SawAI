import 'dart:math' as math;

import 'geo.dart';
import 'trust.dart';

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

  /// Null, or a stay that wasn't stored, for the first trip after recording
  /// starts away from any place SawAI knows.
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

/// The phone left where it was when recording began, before that could be
/// confirmed as a stay. Whether it was at a place at all is for the store to
/// say: it knows them.
class StartLeft extends SegmentEvent {
  StartLeft(this.stay, {required this.still});
  final Stay stay;

  /// It wasn't on the road yet at the first location.
  final bool still;
}

/// A trip finished: it ends where the next stay begins. Always emitted right
/// after the [StayStarted] of that stay, so `trip.to` is already stored.
class TripEnded extends SegmentEvent {
  TripEnded(this.trip);
  final Trip trip;
}

/// Whether the locations from [from] to [to] are believed has changed.
class TrustChanged extends SegmentEvent {
  TrustChanged(this.from, this.to, {required this.believed});
  final DateTime from;
  final DateTime to;
  final bool believed;
}

/// The phone never left [stay]: what was recorded from [from] to [to] is wrong.
class NeverLeft extends SegmentEvent {
  NeverLeft(this.from, this.to, {this.stay});
  final DateTime from;
  final DateTime to;

  /// Goes on. Null if the phone wasn't at a stay.
  final Stay? stay;
}

/// Turns a stream of location fixes into stays and trips, online.
///
/// Classic stay-point detection: a stay is a run of fixes that remain within
/// a small radius for long enough. Short pauses (traffic lights, a queue)
/// stay part of the trip. Raw fixes are stored separately, so this can be
/// re-run offline with other thresholds.
///
/// Locations the phone can't really be at are left out ([LocationTrust]).
/// After a long time without a believable one, the stay or trip it was in is
/// over, unless the phone clearly was still at it: a drive hours long never
/// happened.
class Segmenter {
  Segmenter({
    this.stayRadiusM = 120,
    this.minStay = const Duration(minutes: 4),
    this.maxAccuracyM = usableM,
    this.driveSpeed = 7, // m/s, about 25 km/h
    this.minTripM = 300,
    bool checkLocations = true,
    Fix? lastSeen,
  }) : _trust = checkLocations ? LocationTrust(lastSeen: lastSeen) : null;

  /// A location less accurate than this says too little about where the phone is.
  static const usableM = 60.0;

  /// Longer than this without a believable location, and what happened
  /// meanwhile isn't known.
  static const longGap = Duration(minutes: 15);

  /// Still driving after a [longGap]: faster than walking, 10 km/h.
  static const _onTheRoad = 2.8;

  /// Without fixes for this long, it is parked underground: no tunnel or
  /// disturbed road takes longer.
  static const _tunnel = Duration(minutes: 12);

  /// Unless it was seen at the same spot for this long, longer than most
  /// traffic lights. Then [minStay] is enough.
  static const _seenStill = Duration(minutes: 1);

  final double stayRadiusM;
  final Duration minStay;
  final double maxAccuracyM;
  final double driveSpeed;
  final double minTripM;

  /// Null in a simulation of what happens without it.
  final LocationTrust? _trust;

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

  /// The stay it was at before a step nobody saw, if any.
  Stay? _unseenFrom;

  /// Nothing is known about before the candidate: recording just began, or
  /// started over.
  bool _fresh = true;
  bool _beganStill = false;

  /// Went on after a restart, without a location since.
  bool _waiting = false;

  /// True while the phone is at a confirmed stay.
  bool get isStill => _stay != null;

  Stay? get currentStay => _stay;

  /// Since when the phone's locations can't be right. Null when they can.
  DateTime? get unsureSince => _trust?.unsureSince;

  /// The last location believed.
  Fix? get lastSeen => _trust?.lastSeen;

  /// Goes on where an earlier one was cut off: at [stay], if it was at one,
  /// with the [believed] locations since. Returns what happened, in order.
  List<SegmentEvent> goOn(Stay? stay, Iterable<Fix> believed) {
    if (stay != null) _resume(stay, stay.arrive);
    _waiting = true;
    return [
      for (final f in believed) ...[..._afterGap(f), ..._feed(f)],
    ];
  }

  /// Feeds one fix. Returns what happened, in order.
  List<SegmentEvent> add(Fix f) {
    if (f.accuracy > maxAccuracyM) return const [];
    _waiting = false;
    final trust = _trust;
    if (trust == null) return _feed(f);
    switch (trust.check(f, parked: isStill)) {
      case Doubted():
        return const [];
      case Believed():
        return [..._afterGap(f), ..._feed(f)];
      case Returned(:final since):
        final stay = _unseenFrom, until = _prev!.time;
        _startOver();
        if (stay != null) _resume(stay, f.time);
        return [NeverLeft(since, until, stay: stay), ..._feed(f)];
      case Moved(:final fixes, :final reachable, :final wrongSince):
        return [
          if (wrongSince != null)
            TrustChanged(wrongSince, _prev!.time, believed: false)
          else
            TrustChanged(fixes.first.time, f.time, believed: true),
          ...reachable ? _afterGap(fixes.first) : _startOver(),
          for (final f in fixes) ..._feed(f),
        ];
    }
  }

  /// Before a fix that comes after a [longGap] somewhere else.
  List<SegmentEvent> _afterGap(Fix f) {
    final prev = _prev;
    if (prev == null || _inside(f)) return const [];
    if (fixDistanceM(prev, f) > LocationTrust.nearM) _unseenFrom = _stay;
    final gap = f.time.difference(prev.time);
    if (gap <= longGap) return const [];
    final d = fixDistanceM(prev, f);
    if (isStill) {
      if (d > LocationTrust.nearM) return _startOver();
      // Just around the corner: it was there all along, and leaves now.
      _cLast = f.time;
      return const [];
    }
    final driving = f.speed >= _onTheRoad && d >= _onTheRoad * gap.inSeconds;
    return driving ? const [] : _startOver();
  }

  /// Ends the stay where it was last seen and forgets the trip.
  List<SegmentEvent> _startOver() {
    final s = _stay?..leave = _cLast;
    _stay = _lastStay = null;
    _cLat = _cLng = _cStart = _cLast = _tripStart = _prev = null;
    _cCount = 0;
    _tripDist = _tripMaxSpeed = _distBeforeCandidate = 0;
    _fresh = true;
    return [if (s != null) StayEnded(s)];
  }

  void _resume(Stay s, DateTime seen) {
    _stay = _lastStay = s..leave = null;
    _cLat = s.lat;
    _cLng = s.lng;
    _cCount = 20; // Enough to keep the centre where it was.
    _cStart = s.arrive;
    _cLast = seen;
    _fresh = false;
  }

  bool _inside(Fix f) => _cLat != null && distanceM(_cLat!, _cLng!, f.lat, f.lng) <= stayRadiusM;

  List<SegmentEvent> _feed(Fix f) {
    final prev = _prev;
    if (prev != null && !f.time.isAfter(prev.time)) return const [];
    _prev = f;
    final events = <SegmentEvent>[];

    if (_inside(f)) {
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
    } else if (_fresh && prev != null) {
      final s = Stay(arrive: _cStart!, lat: _cLat!, lng: _cLng!, leave: _cLast);
      _lastStay = s;
      events.add(StartLeft(s, still: _beganStill));
      _tripStart = s.leave;
      _tripDist = 0;
      _tripMaxSpeed = 0;
      _fresh = false;
    }
    if (_fresh) _beganStill = f.speed < _onTheRoad;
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
    if (_stay != null || _cStart == null || unsureSince != null || _waiting) return const [];
    // Only if the last good fix is recent enough to trust.
    final silence = now.difference(_cLast!);
    if (silence > const Duration(minutes: 15)) return const [];
    final still = _cLast!.difference(_cStart!) >= _seenStill;
    if (_trust != null && !still && silence < _tunnel) return const [];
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
    _fresh = false;
    return events;
  }
}
