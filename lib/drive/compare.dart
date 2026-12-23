import '../learn/learned.dart';
import '../learn/routines.dart';
import 'history.dart';
import 'route_time.dart';

/// A stored answer from an online source.
class Estimate {
  const Estimate({
    required this.source,
    required this.fromPlace,
    required this.toPlace,
    required this.askedAt,
    required this.duration,
    this.distanceM,
  });

  final DriveSource source;
  final int fromPlace;
  final int toPlace;
  final DateTime askedAt;
  final Duration duration;
  final double? distanceM;
}

/// One real drive next to what each source expected for it.
class DriveCheck {
  const DriveCheck(this.trip, this.estimates);

  final TripRecord trip;
  final Map<DriveSource, Duration> estimates;

  Duration get actual => trip.end.difference(trip.start);
}

class SourceAccuracy {
  const SourceAccuracy({required this.drives, required this.typicalError, required this.bias});

  /// Drives it could be compared on.
  final int drives;

  /// Median of |estimate − actual|.
  final Duration typicalError;

  /// Median of estimate − actual. Negative: the source usually expects the
  /// drive to be shorter than it is.
  final Duration bias;
}

/// How close each source came to the real drive times.
class DriveComparison {
  DriveComparison._(this.drives, this.accuracy);

  /// Traffic estimates are taken when the driver leaves; the drive's
  /// recorded start is the last location at the place, a little earlier.
  static const _trafficBefore = Duration(minutes: 2);
  static const _trafficAfter = Duration(minutes: 15);

  factory DriveComparison.from(List<TripRecord> trips, List<Estimate> estimates) {
    // Fixed answers: the latest one per source and pair of places.
    final timeless = <(DriveSource, int, int), Estimate>{};
    for (final e in estimates) {
      if (!e.source.timeless) continue;
      final key = (e.source, e.fromPlace, e.toPlace);
      final had = timeless[key];
      if (had == null || e.askedAt.isAfter(had.askedAt)) timeless[key] = e;
    }
    final traffic = [
      for (final e in estimates)
        if (e.source == DriveSource.googleTraffic) e,
    ];

    final checks = <DriveCheck>[];
    for (final t in trips) {
      final from = t.fromPlace;
      if (from == null || from == t.toPlace) continue;
      final found = <DriveSource, Duration>{};
      // Only drives finished before this one: no peeking at the answer.
      final h = historyTime(trips, from, t.toPlace, t.start);
      if (h != null) found[DriveSource.history] = h.duration;
      for (final s in DriveSource.values.where((s) => s.timeless)) {
        final e = timeless[(s, from, t.toPlace)];
        if (e != null) found[s] = e.duration;
      }
      Estimate? live;
      for (final e in traffic) {
        if (e.fromPlace != from || e.toPlace != t.toPlace) continue;
        if (e.askedAt.isBefore(t.start.subtract(_trafficBefore))) continue;
        if (e.askedAt.isAfter(t.start.add(_trafficAfter))) continue;
        if (live == null ||
            e.askedAt.difference(t.start).abs() < live.askedAt.difference(t.start).abs()) {
          live = e;
        }
      }
      if (live != null) found[DriveSource.googleTraffic] = live.duration;
      checks.add(DriveCheck(t, found));
    }
    checks.sort((a, b) => b.trip.start.compareTo(a.trip.start));

    final accuracy = <DriveSource, SourceAccuracy>{};
    for (final s in DriveSource.values) {
      final errors = [
        for (final c in checks)
          if (c.estimates[s] case final e?) e - c.actual,
      ];
      if (errors.isEmpty) continue;
      accuracy[s] = SourceAccuracy(
        drives: errors.length,
        typicalError: _median([for (final e in errors) e.abs()]),
        bias: _median(errors),
      );
    }
    return DriveComparison._(checks, accuracy);
  }

  static final empty = DriveComparison._(const [], const {});

  /// Drives between two different known places, newest first.
  final List<DriveCheck> drives;
  final Map<DriveSource, SourceAccuracy> accuracy;
}

Duration _median(List<Duration> values) {
  final s = [...values]..sort();
  final mid = s.length ~/ 2;
  return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) ~/ 2;
}

/// Everything the drive times screen shows.
class DriveTimes {
  const DriveTimes({
    required this.comparison,
    required this.learned,
    required this.online,
    required this.googleReady,
    this.privateMode = false,
  });

  final DriveComparison comparison;

  /// For place names.
  final Learned learned;

  /// The user allowed online estimates.
  final bool online;

  /// This build has a Google key.
  final bool googleReady;

  /// Private mode is on: no request gets out, whatever [online] says.
  final bool privateMode;
}
