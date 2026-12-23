import '../drive/history.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/schedule.dart';

/// Speaking starts this long before the expected departure...
const speakBefore = Duration(minutes: 30);

/// ...and ends this long after it, if the driver is still parked.
const speakAfter = Duration(minutes: 20);

/// A usual departure for class counts up to this long before the latest one
/// that still makes it, as far as two drives of one routine can be apart. An
/// earlier one belongs to another timetable: classes are often an hour or an
/// hour and a half apart.
const earlyForClass = Duration(minutes: 45);

/// A drive expected on one day from one place.
class PlannedDrive {
  const PlannedDrive({
    required this.to,
    required this.leaveAt,
    this.due,
    this.latest,
    this.afterClass = false,
  });

  final int to;
  final DateTime leaveAt;

  /// The start of the class it goes to.
  final DateTime? due;

  /// The latest departure that makes it to that class.
  final DateTime? latest;

  /// Leaves when the day's last class ends.
  final bool afterClass;

  DateTime get opens => leaveAt.subtract(speakBefore);
  DateTime get closes => leaveAt.add(speakAfter);
}

/// The drives expected from [from] on the day that starts at [midnight].
///
/// Without classes that day, these are the usual drives. With classes, they
/// decide when the driver leaves campus and when they have to be there, and
/// the usual drives only fill in the rest: where to, how long they stay
/// after class, and how early they like to leave. [longestTo] is how long
/// the drive to campus may take, uncertainty included; null if unknown.
List<PlannedDrive> plannedDrives({
  required int from,
  required DateTime midnight,
  required List<Routine> routines,
  required List<TripRecord> trips,
  required Schedule schedule,
  required Map<int, PlaceKind> kinds,
  required Duration? Function(int campus, DateTime depart) longestTo,
}) {
  final weekday = midnight.weekday;
  DateTime at(int minute) => midnight.add(Duration(minutes: minute));
  PlannedDrive usual(Routine r) => PlannedDrive(to: r.place, leaveAt: at(r.minuteOfDay));

  final habits = [
    for (final r in routines)
      if (r.type == RoutineType.trip && r.fromPlace == from && r.weekdays.contains(weekday)) r,
  ];
  final campus = placeOf(PlaceKind.campus, kinds);
  final blocks = campus == null ? const <ClassBlock>[] : schedule.blocksOn(weekday);
  if (campus == null || blocks.isEmpty) return [for (final r in habits) usual(r)];

  Routine? closest(Iterable<Routine> list, int minute) {
    Routine? best;
    for (final r in list) {
      if (best == null || (r.minuteOfDay - minute).abs() < (best.minuteOfDay - minute).abs()) {
        best = r;
      }
    }
    return best;
  }

  if (from == campus) {
    final end = blocks.last.end;
    final leave =
        end + (_stayAfterClass(trips, campus, schedule) ?? _firstWithin(habits, end) ?? 0);
    final to =
        closest(habits, leave)?.place ??
        likelyDestinations(trips, campus, at(leave), max: 1).firstOrNull;
    return [
      for (final r in habits)
        // Usual drives before the last class, in a long break for example.
        if (r.minuteOfDay < blocks.last.start &&
            !blocks.any((b) => r.minuteOfDay >= b.start && r.minuteOfDay < b.end))
          usual(r),
      if (to != null) PlannedDrive(to: to, leaveAt: at(leave), afterClass: true),
    ];
  }

  // Straight to campus, or with the usual stop on the way.
  bool toClass(Routine r) =>
      r.minuteOfDay < blocks.last.start &&
      (r.place == campus ||
          routines.any(
            (s) =>
                s.type == RoutineType.stop &&
                s.place == r.place &&
                s.nextPlace == campus &&
                s.weekdays.contains(weekday),
          ));
  final forClass = habits.where(toClass).toList();
  final out = [
    for (final r in habits)
      if (!toClass(r)) usual(r),
  ];
  var after = 0;
  for (final b in blocks) {
    final due = at(b.start);
    final first = longestTo(campus, due);
    final longest = first == null ? null : longestTo(campus, due.subtract(first));
    if (longest == null) {
      final r = closest(
        forClass.where((r) => r.minuteOfDay >= after && r.minuteOfDay < b.start),
        b.start,
      );
      if (r != null) out.add(PlannedDrive(to: r.place, leaveAt: at(r.minuteOfDay), due: due));
    } else {
      final latest = _floorTo5(due.subtract(longest));
      final r = closest(
        forClass.where((r) {
          final early = latest.difference(at(r.minuteOfDay));
          return !early.isNegative && early <= earlyForClass;
        }),
        latest.difference(midnight).inMinutes,
      );
      out.add(
        PlannedDrive(
          to: r?.place ?? campus,
          leaveAt: r == null ? latest : at(r.minuteOfDay),
          due: due,
          latest: latest,
        ),
      );
    }
    after = b.end;
  }
  return out;
}

/// Minutes after [end] of a usual departure within the hour after it.
int? _firstWithin(List<Routine> habits, int end) {
  int? best;
  for (final r in habits) {
    final stay = r.minuteOfDay - end;
    if (stay >= 0 && stay <= 60 && (best == null || stay < best)) best = stay;
  }
  return best;
}

/// How many minutes the driver usually stays after the last class: the
/// median over the days since the classes were entered. Null with fewer than
/// two such days. All weekdays together: with one weekday's few days, a
/// single long stay would count too much.
int? _stayAfterClass(List<TripRecord> trips, int campus, Schedule schedule) {
  // Let out a little early still counts as after class.
  const early = 15;
  final byDay = <DateTime, int>{};
  final ends = <int, ClassBlock?>{};
  for (final t in trips) {
    if (t.fromPlace != campus) continue;
    final day = t.start.weekday;
    final last = ends.putIfAbsent(day, () => schedule.blocksOn(day).lastOrNull);
    if (last == null || !t.start.isAfter(last.since)) continue;
    final stay = minuteOf(t.start) - last.end;
    if (stay < -early) continue;
    byDay.update(
      DateTime.utc(t.start.year, t.start.month, t.start.day),
      (before) => stay < before ? stay : before,
      ifAbsent: () => stay,
    );
  }
  if (byDay.length < 2) return null;
  final sorted = byDay.values.toList()..sort();
  // Of two middle values the shorter: staying on is the exception.
  final mid = sorted[(sorted.length - 1) ~/ 2];
  return mid < 0 ? 0 : mid;
}

DateTime _floorTo5(DateTime t) => DateTime(t.year, t.month, t.day, t.hour, t.minute - t.minute % 5);
