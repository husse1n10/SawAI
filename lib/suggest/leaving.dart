import 'record.dart';

/// A map opened longer ago than this says nothing about now.
const openedFor = Duration(minutes: 2);

/// Opening a map stands for the expected drive closest to now, up to this far
/// from its time. Further away, nobody knows where the driver is going.
const leavingWithin = Duration(hours: 3);

/// Notices the driver opening a map while parked, which mostly means that
/// they are leaving now. Optional, and Android only: see docs/phone-use.md.
class LeavingWatch {
  DateTime? _seen;

  /// [opened]: when a map was last opened. True once for each opening.
  bool leaving({required DateTime? opened, required DateTime parkedSince, required DateTime now}) {
    if (opened == null || opened == _seen) return false;
    // Before that it was for the drive here.
    if (!opened.isAfter(parkedSince)) return false;
    final ago = now.difference(opened);
    if (ago.isNegative || ago > openedFor) return false;
    _seen = opened;
    return true;
  }
}

/// Whether a stop suggested today, in [made], may be suggested once more now
/// that the driver is leaving: the first one ran out without an answer.
bool mayRepeat(List<SuggestionRecord> made, DateTime now) =>
    made.length == 1 && made.single.response == null && !made.single.activeAt(now);
