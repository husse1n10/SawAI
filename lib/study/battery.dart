import 'records.dart';

/// The phone's battery at one moment while recording, kept in study mode.
class BatterySample {
  const BatterySample({
    required this.at,
    required this.percent,
    required this.plugged,
    required this.still,
  });

  final DateTime at;
  final int percent;

  /// On a charger, whether or not it is charging: phones that stop at 80%
  /// report "not charging" while the charger does the work.
  final bool plugged;

  /// Parked, so locations are taken less often from here on.
  final bool still;
}

/// How much battery the whole phone used while recording. Android doesn't
/// tell an app its own share.
class BatteryUse {
  const BatteryUse({
    required this.stillHours,
    required this.stillPercent,
    required this.movingHours,
    required this.movingPercent,
    required this.pluggedHours,
  });

  /// Unplugged, and the percentage points used in that time.
  final double stillHours;
  final int stillPercent;
  final double movingHours;
  final int movingPercent;

  /// Left out of the rest.
  final double pluggedHours;

  /// Samples come every few minutes. Across a longer silence the phone may
  /// have been charged or switched off.
  static const longestStretch = Duration(minutes: 30);
}

/// Adds up the stretches between [samples] (oldest first) in which recording
/// stayed on. Null when there is no such stretch.
BatteryUse? batteryUse(List<BatterySample> samples, List<Session> sessions) {
  final hours = {true: 0.0, false: 0.0};
  final percent = {true: 0, false: 0};
  var plugged = 0.0;
  var any = false;
  for (var i = 1; i < samples.length; i++) {
    final a = samples[i - 1], b = samples[i];
    final length = b.at.difference(a.at);
    if (length > BatteryUse.longestStretch) continue;
    if (sessions.any((s) => s.start.isAfter(a.at) && !s.start.isAfter(b.at))) continue;
    final h = length.inSeconds / 3600;
    if (a.plugged || b.plugged) {
      plugged += h;
      any = true;
      continue;
    }
    // Charged in between, for less time than there is between two samples.
    if (b.percent > a.percent) continue;
    hours[a.still] = hours[a.still]! + h;
    percent[a.still] = percent[a.still]! + a.percent - b.percent;
    any = true;
  }
  if (!any) return null;
  return BatteryUse(
    stillHours: hours[true]!,
    stillPercent: percent[true]!,
    movingHours: hours[false]!,
    movingPercent: percent[false]!,
    pluggedHours: plugged,
  );
}
