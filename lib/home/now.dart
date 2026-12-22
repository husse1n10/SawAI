import '../drive/compare.dart';
import '../drive/history.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../suggest/context.dart';
import '../suggest/engine.dart';
import '../suggest/record.dart';
import '../trips/store.dart';

enum Activity {
  /// Recording is off.
  off,

  /// Recording, but no stop confirmed yet.
  waiting,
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
  noPlan,
  noErrand,
  turnedOff,
  alreadySuggested,
  alreadyStopped,
  lowNeed,
  unsure,
  wouldBeLate;

  static Hush of(QuietReason r) => Hush.values.byName(r.name);
}

/// Why SawAI is quiet, in one plain sentence.
extension HushWhy on Hush {
  Bi get why => switch (this) {
    Hush.moving => S.hushMoving,
    Hush.suggestionsOff => S.hushOff,
    Hush.learning => S.hushLearning,
    Hush.noPlan => S.hushNoPlan,
    Hush.noErrand => S.hushNoErrand,
    Hush.turnedOff => S.hushTurnedOff,
    Hush.alreadySuggested => S.hushSuggested,
    Hush.alreadyStopped => S.hushStopped,
    Hush.lowNeed => S.hushLowNeed,
    Hush.unsure => S.hushUnsure,
    Hush.wouldBeLate => S.hushLate,
  };
}

/// The usual next drive from where the driver is parked.
class NextDrive {
  const NextDrive({required this.to, required this.usual, required this.leaveAt, this.leg});

  final int to;

  /// The usual departure time today.
  final DateTime usual;

  /// [usual], or now if that has passed.
  final DateTime leaveAt;

  /// Null when the drive time isn't known yet.
  final Leg? leg;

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
    this.homeBy,
    this.kinds = const {},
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
  final int? homeBy;
  final Map<int, PlaceKind> kinds;

  /// Time to spare before the "be home by" goal when arriving at [place] at
  /// [at]; negative when late. Null without a goal, or if [place] isn't home.
  Duration? spare(int place, DateTime at) {
    final goal = homeBy;
    if (goal == null || kinds[place] != PlaceKind.home) return null;
    return DateTime(at.year, at.month, at.day).add(Duration(minutes: goal)).difference(at);
  }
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
  bool suggestionsOn = true,
}) {
  if (!running) return HomeNow.off;
  final comparison = DriveComparison.from(data.trips, estimates);
  Leg? leg(int from, int to, DateTime at) =>
      legTime(from, to, at, trips: data.trips, estimates: estimates, comparison: comparison);

  Visit? last;
  for (final v in data.visits) {
    if (last == null || v.arrive.isAfter(last.arrive)) last = v;
  }
  final waiting = HomeNow(activity: Activity.waiting, homeBy: homeBy, kinds: learned.kinds);
  if (last == null) return waiting;

  final left = last.leave;
  if (left != null) {
    if (now.difference(left) > longestMove) return waiting;
    final from = last.placeId;
    // Today's routine first (Fridays to the pharmacy, other days home), then
    // wherever they drive most from here at this time.
    Routine? usual;
    for (final r in learned.routines) {
      if (r.type != RoutineType.trip || r.fromPlace != from) continue;
      if (!r.weekdays.contains(left.weekday)) continue;
      final gap = clockGap(r.minuteOfDay, minuteOf(left));
      if (gap > 60) continue;
      if (usual == null || gap < clockGap(usual.minuteOfDay, minuteOf(left))) usual = r;
    }
    final to = usual?.place ?? likelyDestinations(data.trips, from, left, max: 1).firstOrNull;
    return HomeNow(
      activity: Activity.moving,
      place: from,
      since: left,
      drive: CurrentDrive(
        since: left,
        from: from,
        to: to,
        leg: to == null ? null : leg(from, to, left),
      ),
      hush: Hush.moving,
      homeBy: homeBy,
      kinds: learned.kinds,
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

  // The earliest usual drive from here today that hasn't been missed.
  NextDrive? next;
  final midnight = DateTime(now.year, now.month, now.day);
  for (final r in learned.routines) {
    if (r.type != RoutineType.trip || r.fromPlace != at || r.place == at) continue;
    if (!r.weekdays.contains(now.weekday)) continue;
    final usual = midnight.add(Duration(minutes: r.minuteOfDay));
    if (usual.add(speakAfter).isBefore(now)) continue;
    if (next != null && !usual.isBefore(next.usual)) continue;
    final leaveAt = usual.isBefore(now) ? now : usual;
    next = NextDrive(to: r.place, usual: usual, leaveAt: leaveAt, leg: leg(at, r.place, leaveAt));
  }

  Hush? hush;
  if (!suggestionsOn) {
    hush = Hush.suggestionsOff;
  } else if (learned.routines.isEmpty) {
    hush = Hush.learning;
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
    if (d is Quiet) hush = Hush.of(d.reason);
  }

  return HomeNow(
    activity: Activity.parked,
    place: at,
    since: arrived,
    next: next,
    arrival: arrival,
    hush: hush,
    homeBy: homeBy,
    kinds: learned.kinds,
  );
}
