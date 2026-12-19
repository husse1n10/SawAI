import 'records.dart';

/// How well recording held up: the logger asks for a fix every 10 s while
/// moving and every 30 s while still, so a longer silence inside a session
/// means locations were lost.
class RecordingStats {
  const RecordingStats({
    required this.hours,
    required this.sessions,
    required this.endedUnexpectedly,
    required this.restartedBySystem,
    required this.gaps,
    required this.gapTime,
    required this.lostAfterKill,
  });

  static const empty = RecordingStats(
    hours: 0,
    sessions: 0,
    endedUnexpectedly: 0,
    restartedBySystem: 0,
    gaps: 0,
    gapTime: Duration.zero,
    lostAfterKill: Duration.zero,
  );

  /// Time recording was on.
  final double hours;
  final int sessions;

  /// Sessions that stopped without the user stopping them.
  final int endedUnexpectedly;
  final int restartedBySystem;

  /// Silences longer than [gapOver] inside a session, and their total.
  final int gaps;
  final Duration gapTime;

  /// From each unexpected end until recording started again (or now).
  final Duration lostAfterKill;

  static const gapOver = Duration(minutes: 5);
}

/// [fixTimes] sorted, oldest first. [running]: the last session is still on.
RecordingStats recordingStats(
  List<Session> sessions,
  List<DateTime> fixTimes, {
  required bool running,
  required DateTime now,
}) {
  if (sessions.isEmpty) return RecordingStats.empty;
  final sorted = [...sessions]..sort((a, b) => a.start.compareTo(b.start));
  var hours = 0.0;
  var unexpected = 0;
  var gaps = 0;
  var gapTime = Duration.zero;
  var lost = Duration.zero;
  var i = 0; // index into fixTimes
  for (var s = 0; s < sorted.length; s++) {
    final session = sorted[s];
    final last = s == sorted.length - 1;
    final nextStart = last ? null : sorted[s + 1].start;
    while (i < fixTimes.length && fixTimes[i].isBefore(session.start)) {
      i++;
    }
    // The fixes of this session.
    final fixes = <DateTime>[];
    while (i < fixTimes.length && (nextStart == null || fixTimes[i].isBefore(nextStart))) {
      final t = fixTimes[i];
      if (session.stop != null && t.isAfter(session.stop!)) break;
      fixes.add(t);
      i++;
    }
    final DateTime end;
    if (session.stop case final stop?) {
      end = stop;
    } else if (last && running) {
      end = now;
    } else {
      // Killed: it ended at its last fix.
      unexpected++;
      end = fixes.isEmpty ? session.start : fixes.last;
      lost += (nextStart ?? now).difference(end);
    }
    hours += end.difference(session.start).inSeconds / 3600;
    var prev = session.start;
    for (final t in [...fixes, end]) {
      final silence = t.difference(prev);
      if (silence > RecordingStats.gapOver) {
        gaps++;
        gapTime += silence;
      }
      prev = t;
    }
  }
  return RecordingStats(
    hours: hours,
    sessions: sorted.length,
    endedUnexpectedly: unexpected,
    restartedBySystem: sorted.where((s) => s.bySystem).length,
    gaps: gaps,
    gapTime: gapTime,
    lostAfterKill: lost,
  );
}
