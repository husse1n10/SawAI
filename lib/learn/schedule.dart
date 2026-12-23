import 'places.dart';

/// A class the driver has every week, typed in by them.
class ClassTime {
  const ClassTime({
    required this.weekday,
    required this.start,
    required this.end,
    required this.since,
    this.id,
  });

  /// Null until stored.
  final int? id;

  /// [DateTime.monday] to [DateTime.sunday].
  final int weekday;

  /// Minutes after midnight, on the same day.
  final int start, end;

  /// When it was entered or last changed. Days before that say nothing about
  /// how the driver lives with this class.
  final DateTime since;
}

/// Classes with breaks of up to an hour in between: too short to drive home.
typedef ClassBlock = ({int start, int end, DateTime since});

const shortBreak = 60;

/// The driver's weekly classes. Optional: without it, everything is learned
/// from drives alone.
class Schedule {
  const Schedule(this.classes);

  static const none = Schedule([]);

  final List<ClassTime> classes;

  bool get isEmpty => classes.isEmpty;

  /// Only the classes entered by [t].
  Schedule knownBy(DateTime t) => Schedule([
    for (final c in classes)
      if (!c.since.isAfter(t)) c,
  ]);

  /// The classes on [weekday], earliest first.
  List<ClassTime> on(int weekday) => [
    for (final c in classes)
      if (c.weekday == weekday) c,
  ]..sort((a, b) => a.start.compareTo(b.start));

  List<ClassBlock> blocksOn(int weekday) {
    final out = <ClassBlock>[];
    for (final c in on(weekday)) {
      final last = out.lastOrNull;
      if (last == null || c.start - last.end > shortBreak) {
        out.add((start: c.start, end: c.end, since: c.since));
      } else {
        out.last = (
          start: last.start,
          end: c.end > last.end ? c.end : last.end,
          since: c.since.isAfter(last.since) ? c.since : last.since,
        );
      }
    }
    return out;
  }

  /// Whether [t] is during a class or a short break between two.
  bool inClass(DateTime t) {
    final m = t.hour * 60 + t.minute;
    return blocksOn(t.weekday).any((b) => m >= b.start && m < b.end);
  }

  /// The start of the class that reaching campus at [t] is for: the first one
  /// that day that isn't over yet.
  DateTime? classFor(DateTime t) {
    final m = t.hour * 60 + t.minute;
    for (final c in on(t.weekday)) {
      if (m < c.end) return DateTime(t.year, t.month, t.day, 0, c.start);
    }
    return null;
  }

  /// The place the driver was parked at during the most classes, at least
  /// two of them. [home] doesn't count: that is a missed class.
  int? place(List<Visit> visits, {int? home}) {
    final attended = <int, int>{};
    for (final v in visits) {
      final leave = v.leave;
      if (v.placeId == home || leave == null) continue;
      for (
        var d = DateTime(v.arrive.year, v.arrive.month, v.arrive.day);
        d.isBefore(leave);
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        for (final c in on(d.weekday)) {
          final middle = DateTime(d.year, d.month, d.day, 0, (c.start + c.end) ~/ 2);
          if (middle.isBefore(v.arrive) || middle.isAfter(leave)) continue;
          attended[v.placeId] = (attended[v.placeId] ?? 0) + 1;
        }
      }
    }
    int? best;
    attended.forEach((place, n) {
      if (n >= 2 && (best == null || n > attended[best]!)) best = place;
    });
    return best;
  }

  /// [kinds] with campus where the classes are, once that is known.
  Map<int, PlaceKind> applyTo(Map<int, PlaceKind> kinds, List<Visit> visits) {
    if (isEmpty) return kinds;
    final campus = place(visits, home: placeOf(PlaceKind.home, kinds));
    if (campus == null) return kinds;
    return {
      for (final MapEntry(key: place, value: kind) in kinds.entries)
        if (kind != PlaceKind.campus) place: kind,
      campus: PlaceKind.campus,
    };
  }
}

/// The place of [kind], if it is known.
int? placeOf(PlaceKind kind, Map<int, PlaceKind> kinds) {
  for (final e in kinds.entries) {
    if (e.value == kind) return e.key;
  }
  return null;
}
