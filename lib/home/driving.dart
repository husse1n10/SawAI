import '../trips/geo.dart';

/// Faster than anybody walks or runs: about 25 km/h, the speed that also
/// makes a trip a drive (`Segmenter.driveSpeed`).
const drivingSpeed = 7.0;

/// Standing still for longer than this isn't a red light any more. SawAI
/// takes four minutes to be sure of a stop, too long to keep somebody who has
/// parked waiting.
const parkedAfter = Duration(minutes: 2);

/// Without a location for this long, nobody knows. A tunnel is shorter.
const lostAfter = Duration(minutes: 15);

/// Within this, the phone is standing still.
const _stillM = 60.0;

/// Whether somebody is driving at [now], from the locations since they left
/// their last stop, oldest first.
///
/// The phone can't tell the driver from a passenger, so the screen that waits
/// for this lets them say so.
bool isDriving(List<Fix> fixes, DateTime now) {
  if (fixes.isEmpty) return false;
  final last = fixes.last;
  if (now.difference(last.time) > lostAfter || !_droveIn(fixes)) return false;
  var still = last;
  for (final f in fixes.reversed) {
    if (fixDistanceM(f, last) > _stillM) break;
    still = f;
  }
  return last.time.difference(still.time) < parkedAfter;
}

/// Two locations at driving speed, or for a phone that doesn't report its
/// speed, that much ground covered in most of a minute. A single one can be a
/// jump of the GPS.
bool _droveIn(List<Fix> fixes) {
  if (fixes.where((f) => f.speed >= drivingSpeed).length >= 2) return true;
  var from = 0;
  for (var i = 1; i < fixes.length; i++) {
    while (fixes[i].time.difference(fixes[from + 1].time) >= const Duration(seconds: 45)) {
      from++;
    }
    final took = fixes[i].time.difference(fixes[from].time);
    if (took < const Duration(seconds: 45) || took > const Duration(minutes: 3)) continue;
    if (fixDistanceM(fixes[from], fixes[i]) >= drivingSpeed * took.inSeconds) return true;
  }
  return false;
}
