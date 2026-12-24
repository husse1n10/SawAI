import '../drive/compare.dart';
import '../drive/history.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/schedule.dart';
import '../suggest/context.dart';
import '../suggest/engine.dart';
import '../suggest/plan.dart';
import '../suggest/record.dart';
import '../trips/store.dart';

enum Activity {
  /// Recording is off.
  off,

  /// Recording, but no stop confirmed yet.
  waiting,

  /// Recording, but the phone's location can't be right.
  unsure,
  parked,

  /// Left the last place and not stopped again yet.
  moving,
}

/// Why SawAI isn't suggesting anything right now.
enum Hush {
  moving,
  suggestionsOff,

  /// No routines yet.
  learning,

  // The rest come from [QuietReason].
  inClass,
  noPlan,
  noErrand,
  turnedOff,
  alreadySuggested,
  alreadyStopped,
  lowNeed,
  unsure,
  wouldBeLate,
  lateForClass;

  static Hush of(QuietReason r) => Hush.values.byName(r.name);
}

/// Why SawAI is quiet, in one plain sentence.
extension HushWhy on Hush {
  Bi get why => switch (this) {
    Hush.moving => S.hushMoving,
    Hush.suggestionsOff => S.hushOff,
    Hush.learning => S.hushLearning,
    Hush.inClass => S.hushInClass,
    Hush.noPlan => S.hushNoPlan,
    Hush.noErrand => S.hushNoErrand,
    Hush.turnedOff => S.hushTurnedOff,
    Hush.alreadySuggested => S.hushSuggested,
    Hush.alreadyStopped => S.hushStopped,
    Hush.lowNeed => S.hushLowNeed,
    Hush.unsure => S.hushUnsure,
    Hush.wouldBeLate => S.hushLate,
    Hush.lateForClass => S.hushLateForClass,
  };
}

/// The next drive expected from where the driver is parked.
class NextDrive {
  const NextDrive({
    required this.to,
    required this.usual,
    required this.leaveAt,
    this.leg,
    this.due,
    this.latest,
    this.afterClass = false,
  });

  final int to;

  /// The usual departure time today, or the one the schedule gives.
  final DateTime usual;

  /// [usual], or now if that has passed.
  final DateTime leaveAt;

  /// Null when the drive time isn't known yet.
  final Leg? leg;

  /// The class it goes to, and the latest departure that makes it.
  final DateTime? due, latest;

  /// Leaves after the day's last class.
  final bool afterClass;

  DateTime? get arriveAt => leg == null ? null : leaveAt.add(leg!.duration);
}

/// The drive under way: from where, since when, probably to where.
class CurrentDrive {
  const CurrentDrive({required this.since, this.from, this.to, this.leg});

  final DateTime since;
  final int? from;

  /// Where they usually go from [from] at this time. Null if unknown.
  final int? to;
  final Leg? leg;

  DateTime? get arriveAt => leg == null ? null : since.add(leg!.duration);
}

/// A drive that ended here in the last half hour.
class Arrival {
  const Arrival({required this.place, required this.at, required this.took, this.from});

  final int place;
  final DateTime at;
  final Duration took;
  final int? from;
}

/// What Home shows: where the driver is, the next or current drive, and
/// why SawAI is quiet.
class HomeNow {
  const HomeNow({
    required this.activity,
    this.place,
    this.since,
    this.next,
    this.drive,
    this.arrival,
    this.hush,
    this.late,
    this.homeBy,
    this.kinds = const {},
    this.schedule = Schedule.none,
  });

  static const off = HomeNow(activity: Activity.off);

  final Activity activity;

  /// Parked: where, and since when. Moving: [since] is when they left.
  final int? place;
  final DateTime? since;
  final NextDrive? next;
  final CurrentDrive? drive;
  final Arrival? arrival;

  /// Null when recording is off, or when SawAI is about to speak.
  final Hush? hush;

  /// The usual stop there isn't time for, when that is why.
  final LateStop? late;
  final int? homeBy;
  final Map<int, PlaceKind> kinds;
  final Schedule schedule;

  /// When they need to be at [place] for a drive leaving at [depart]: their
  /// goal for home, the next class for campus. Null without either.
  DateTime? goalAt(int place, DateTime depart) => switch (kinds[place]) {
    PlaceKind.home when homeBy != null => DateTime(
      depart.year,
      depart.month,
      depart.day,
    ).add(Duration(minutes: homeBy!)),
    PlaceKind.campus => schedule.classFor(depart),
    _ => null,
  };

  /// Time to spare before the "be home by" goal when arriving at [place] at
  /// [at]; negative when late. Null without a goal, or if [place] isn't home.
  Duration? spare(int place, DateTime at) {
    final goal = homeBy;
    if (goal == null || kinds[place] != PlaceKind.home) return null;
    return DateTime(at.year, at.month, at.day).add(Duration(minutes: goal)).difference(at);
  }

  /// Time to spare before class when arriving at [place] at [at]; negative
  /// when late. Null if [place] isn't campus, or without a class then.
  Duration? classSpare(int place, DateTime at) =>
      kinds[place] == PlaceKind.campus ? schedule.classFor(at)?.difference(at) : null;
}

/// A drive that ended this long ago still shows as the arrival.
const arrivalShown = Duration(minutes: 30);

/// Longer than this without a stop is not one drive any more.
const longestMove = Duration(hours: 4);

HomeNow homeNow({
  required DateTime now,
  required bool running,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required int? homeBy,
  required List<SuggestionRecord> past,

  /// Null when the phone hasn't been seen moving since the last stop.
  required Departure? departure,
  bool suggestionsOn = true,

  /// The phone's location can't be right.
  bool unsure = false,
}) {
  if (!running) return HomeNow.off;
  final comparison = DriveComparison.from(data.trips, estimates);
  Leg? leg(int from, int to, DateTime at) =>
      legTime(from, to, at, trips: data.trips, estimates: estimates, comparison: comparison);

  Visit? last;
  for (final v in data.visits) {
    if (last == null || v.arrive.isAfter(last.arrive)) last = v;
  }
  final waiting = HomeNow(
    activity: Activity.waiting,
    homeBy: homeBy,
    kinds: learned.kinds,
    schedule: data.schedule,
  );
  if (unsure) {
    return HomeNow(
      activity: Activity.unsure,
      homeBy: homeBy,
      kinds: learned.kinds,
      schedule: data.schedule,
    );
  }
  List<PlannedDrive> planned(int from, DateTime day) => plannedDrives(
    from: from,
    midnight: DateTime(day.year, day.month, day.day),
    routines: learned.routines,
    trips: data.trips,
    schedule: data.schedule,
    kinds: learned.kinds,
    longestTo: (campus, depart) => leg(from, campus, depart)?.longest,
  );
  if (last == null) return waiting;

  if (last.leave != null) {
    if (departure == null || now.difference(departure.at) > longestMove) return waiting;
    final Departure(at: left, :from) = departure;
    // Today's plan first (Fridays to the pharmacy, other days home), then
    // wherever they drive most from here at this time.
    PlannedDrive? usual;
    for (final p in from == null ? const <PlannedDrive>[] : planned(from, left)) {
      final gap = p.leaveAt.difference(left).abs();
      if (gap > const Duration(hours: 1)) continue;
      if (usual == null || gap < usual.leaveAt.difference(left).abs()) usual = p;
    }
    final to = from == null
        ? null
        : usual?.to ?? likelyDestinations(data.trips, from, left, max: 1).firstOrNull;
    return HomeNow(
      activity: Activity.moving,
      place: from,
      since: left,
      drive: CurrentDrive(
        since: left,
        from: from,
        to: to,
        leg: from == null || to == null ? null : leg(from, to, left),
      ),
      hush: Hush.moving,
      homeBy: homeBy,
      kinds: learned.kinds,
      schedule: data.schedule,
    );
  }

  final at = last.placeId;
  final arrived = last.arrive;

  Arrival? arrival;
  if (now.difference(arrived) <= arrivalShown) {
    for (final t in data.trips) {
      if (t.toPlace == at && t.end.difference(arrived).abs() <= const Duration(minutes: 2)) {
        arrival = Arrival(
          place: at,
          at: arrived,
          took: t.end.difference(t.start),
          from: t.fromPlace,
        );
      }
    }
  }

  // The earliest drive expected from here today that hasn't been missed.
  NextDrive? next;
  for (final p in planned(at, now)) {
    if (p.closes.isBefore(now)) continue;
    if (next != null && !p.leaveAt.isBefore(next.usual)) continue;
    final leaveAt = p.leaveAt.isBefore(now) ? now : p.leaveAt;
    next = NextDrive(
      to: p.to,
      usual: p.leaveAt,
      leaveAt: leaveAt,
      leg: leg(at, p.to, leaveAt),
      due: p.due,
      latest: p.latest,
      afterClass: p.afterClass,
    );
  }

  Hush? hush;
  LateStop? late;
  if (!suggestionsOn) {
    hush = Hush.suggestionsOff;
  } else {
    final d = decide(
      suggestInputFor(
        at: at,
        now: now,
        data: data,
        learned: learned,
        estimates: estimates,
        homeBy: homeBy,
        past: past,
      ),
    );
    if (d is Quiet) {
      late = d.late;
      hush = learned.routines.isEmpty && d.reason != QuietReason.inClass
          ? Hush.learning
          : Hush.of(d.reason);
    }
  }

  return HomeNow(
    activity: Activity.parked,
    place: at,
    since: arrived,
    next: next,
    arrival: arrival,
    hush: hush,
    late: late,
    homeBy: homeBy,
    kinds: learned.kinds,
    schedule: data.schedule,
  );
}
