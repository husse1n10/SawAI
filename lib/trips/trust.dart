import 'dart:math' as math;

import 'geo.dart';

/// A shorter doubt isn't worth telling the driver about.
const unsureAfter = Duration(minutes: 3);

/// What [LocationTrust] makes of a location.
sealed class Verdict {
  const Verdict();
}

/// It fits where the phone was.
class Believed extends Verdict {
  const Believed();
}

/// It doesn't, and nothing should be learned from it for now.
class Doubted extends Verdict {
  const Doubted();
}

/// The phone is somewhere else than believed so far: at [fixes], the last one
/// being the location just checked.
class Moved extends Verdict {
  const Moved(this.fixes, {required this.reachable, this.wrongSince});

  final List<Fix> fixes;

  /// It could have been driven. If not, what came before is over.
  final bool reachable;

  /// Everything believed since then was wrong. Only right after the start.
  final DateTime? wrongSince;
}

/// The phone is back where it was before an unseen move, by a jump: it never
/// left, and everything believed since [since] was wrong.
class Returned extends Verdict {
  const Returned(this.since);

  final DateTime since;
}

/// Decides which locations to believe.
///
/// GPS can be disturbed so that a phone reports another place, often an
/// airport, for minutes or hours and with a good accuracy. What gives it away
/// is the jump: no car gets there that fast. So a jump is not believed, nor
/// anything that follows from it, until one of these happens:
/// - A location is close to the last believed one again: it's over.
/// - [_agreeing] locations in a row could have been driven to since: it's
///   over, and the phone moved meanwhile. Not where it was wrong before,
///   though: given time, a car can get to the airport too.
/// - The phone drives around at the new place. A false position stays put, so
///   this one is real (after a flight, say).
///
/// After some minutes without a location, a false one can look reachable. It
/// is believed, until the phone jumps back to where it was: then it never left.
/// That takes having seen it drive there. Otherwise either place may be the
/// false one.
///
/// Android marks locations made up by an app ([Fix.mocked]). Those are never
/// believed, but disturbed GPS isn't marked, so the mark alone won't do.
class LocationTrust {
  /// [lastSeen]: where the phone was before this started, if known.
  LocationTrust({Fix? lastSeen}) : _good = lastSeen, _agreed = lastSeen == null ? 0 : _agreeing;

  /// No car goes faster than this between two locations.
  static const maxSpeed = 200 / 3.6;

  /// Nor faster than this on average when it was parked at the first one.
  static const maxSpeedFromStop = 100 / 3.6;

  /// Closer than this is the same area, and never a jump.
  static const nearM = 1000.0;

  static const _agreeing = 3;

  /// Without a location for longer than this, the way there wasn't seen.
  static const _unbroken = Duration(minutes: 2);

  /// Doubt shorter than this can be a late location, after a tunnel.
  static const brief = Duration(minutes: 3);

  /// Driving around: this many places, this far apart, over [nearM].
  static const _spots = 5, _spotM = 150.0;

  Fix? _good; // the last one believed
  int _agreed; // how many in a row, up to _agreeing
  DateTime? _began; // the first of those
  Fix? _last; // the last one seen

  // Since the jump: the locations that agree with each other.
  final _doubted = <Fix>[];
  DateTime? _since;

  /// Where the phone turned out not to be.
  final _wrong = <Fix>[];

  // Since the last step of more than [nearM].
  Fix? _arrived; // where that led
  Fix? _before; // where it was before, if it was seen driving there
  bool _drove = false; // seen driving since

  /// When the doubt began. Null while locations are believed.
  DateTime? get unsureSince => _since;

  Fix? get lastSeen => _good;

  /// [parked]: the phone was at a stop when last believed.
  Verdict check(Fix f, {required bool parked}) {
    final last = _last, good = _good;
    if (last != null && !f.time.isAfter(last.time)) return const Doubted();
    _last = f;
    if (f.mocked) {
      _since ??= f.time;
      return const Doubted();
    }
    if (good == null) return _believe(f);

    if (_doubted.isEmpty) {
      if (_reachable(good, f, parked: parked) && (_continues(good, f) || !_wasWrong(f))) {
        return _believe(f);
      }
      if (_neverLeft(f)) return _return(f);
      if (_agreed < _agreeing) {
        // Just started: the first location may be an old one.
        final began = _began;
        _agreed = 0;
        _believe(f);
        return Moved([f], reachable: false, wrongSince: began);
      }
    } else if (_follows(_doubted.last, f, good)) {
      _doubted.add(f);
      return _settle(good, f, parked: parked);
    } else {
      _foundWrong(_doubted.first);
      if (fixDistanceM(good, f) <= nearM) return _believe(f);
      if (_neverLeft(f)) return _return(f);
    }
    _doubted
      ..clear()
      ..add(f);
    _since ??= f.time;
    return const Doubted();
  }

  Verdict _believe(Fix f) {
    final good = _good;
    if (good == null || fixDistanceM(good, f) > nearM) {
      _before = _drove ? good : null;
      _arrived = f;
      _drove = false;
    } else if (!_drove && fixDistanceM(_arrived ?? good, f) > nearM) {
      _drove = true;
      _before = null;
    }
    _good = f;
    if (_agreed == 0) _began = f.time;
    if (_agreed < _agreeing) _agreed++;
    _doubted.clear();
    _since = null;
    return const Believed();
  }

  bool _neverLeft(Fix f) => _before != null && fixDistanceM(_before!, f) <= nearM;

  Verdict _return(Fix f) {
    final arrived = _arrived!;
    _foundWrong(arrived);
    _good = _arrived = f;
    _before = null;
    _drove = true;
    _doubted.clear();
    _since = null;
    return Returned(arrived.time);
  }

  void _foundWrong(Fix f) {
    if (!_wasWrong(f)) _wrong.add(f);
  }

  /// Whether the doubted locations are where the phone is after all.
  Verdict _settle(Fix good, Fix f, {required bool parked}) {
    final first = _doubted.first;
    final driven = _reachable(good, first, parked: parked) && !_wasWrong(first);
    final around = _drivesAround();
    if (!(driven && _doubted.length >= _agreeing) && !around) return const Doubted();
    final late = f.time.difference(good.time) <= brief && _reachable(good, f, parked: parked);
    final fixes = [..._doubted];
    _believe(f);
    _arrived = first;
    if (around) {
      _drove = true;
      _before = null;
    }
    return Moved(fixes, reachable: driven || late);
  }

  /// Whether [f] goes on from [tail] rather than from [good].
  bool _follows(Fix tail, Fix f, Fix good) {
    return fixDistanceM(tail, f) < fixDistanceM(good, f) &&
        _continues(tail, f) &&
        _reachable(tail, f, parked: false);
  }

  /// No part of the way from [a] to [b] is missing.
  static bool _continues(Fix a, Fix b) =>
      b.time.difference(a.time) <= _unbroken || fixDistanceM(a, b) <= nearM;

  bool _wasWrong(Fix f) => _wrong.any((w) => fixDistanceM(w, f) <= nearM);

  bool _drivesAround() {
    final first = _doubted.first;
    if (fixDistanceM(first, _doubted.last) < nearM) return false;
    final spots = <Fix>[];
    for (final f in _doubted) {
      if (spots.every((s) => fixDistanceM(s, f) >= _spotM)) spots.add(f);
    }
    return spots.length >= _spots;
  }

  static bool _reachable(Fix a, Fix b, {required bool parked}) {
    final secs = b.time.difference(a.time).inMilliseconds / 1000;
    final reach = secs * (parked ? maxSpeedFromStop : maxSpeed) + a.accuracy + b.accuracy;
    return fixDistanceM(a, b) <= math.max(nearM, reach);
  }
}

/// [f] with a time that can be used, or null if it is an old location.
///
/// The [first] one after asking for locations may be the last one the phone
/// knew, from hours ago. A disturbed one can carry the wrong date: one from
/// tomorrow would make every location until then look late.
Fix? settleTime(Fix f, {required DateTime now, required bool first}) {
  const slack = Duration(minutes: 2);
  if (first && now.difference(f.time) > slack) return null;
  if (f.time.difference(now) <= slack) return f;
  return Fix(
    time: now,
    lat: f.lat,
    lng: f.lng,
    accuracy: f.accuracy,
    speed: f.speed,
    mocked: f.mocked,
  );
}
