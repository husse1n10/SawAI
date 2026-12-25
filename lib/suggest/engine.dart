import 'dart:math' as math;

import '../drive/compare.dart';
import '../drive/history.dart';
import '../drive/route_time.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/schedule.dart';
import '../stops/corridor.dart';
import '../stops/poi.dart';
import 'leaving.dart';
import 'need.dart';
import 'plan.dart';
import 'record.dart';

/// How long one drive should take, and how far off that may be.
class Leg {
  const Leg(this.duration, this.margin, this.source);

  final Duration duration;
  final Duration margin;
  final DriveSource source;

  /// What to allow for it.
  Duration get longest => duration + margin;
}

/// Margin for an estimate whose error on this driver's drives isn't known
/// yet.
const unmeasuredMargin = Duration(minutes: 10);

/// No estimate is trusted closer than this.
const minMargin = Duration(minutes: 3);

/// Beyond this, a drive time is too uncertain to promise anything on.
const maxMargin = Duration(minutes: 15);

/// The driver's own past drives first. An online estimate is used only once
/// its error on this driver's drives is known (3+ compared drives), and is
/// corrected by its usual lean: OSRM, for one, tends to be optimistic.
Leg? legTime(
  int from,
  int to,
  DateTime depart, {
  required List<TripRecord> trips,
  required List<Estimate> estimates,
  required DriveComparison comparison,
}) {
  Duration atLeast(Duration d) => d < minMargin ? minMargin : d;
  final h = historyTime(trips, from, to, depart, minSamples: 2);
  if (h != null && h.samples >= 2) {
    final acc = comparison.accuracy[DriveSource.history];
    final margin = acc != null && acc.drives >= 3 ? acc.typicalError : unmeasuredMargin;
    return Leg(h.duration, atLeast(margin), DriveSource.history);
  }
  Leg? best;
  for (final s in const [DriveSource.google, DriveSource.osrm]) {
    final acc = comparison.accuracy[s];
    if (acc == null || acc.drives < 3) continue;
    Estimate? latest;
    for (final e in estimates) {
      if (e.source != s || e.fromPlace != from || e.toPlace != to) continue;
      if (latest == null || e.askedAt.isAfter(latest.askedAt)) latest = e;
    }
    if (latest == null) continue;
    final leg = Leg(latest.duration - acc.bias, atLeast(acc.typicalError), s);
    if (best == null || leg.margin < best.margin) best = leg;
  }
  return best;
}

/// [legTime], and for someone who never drives there without a stop on the way,
/// the time of the two halves together.
Leg? driveLeg(
  int from,
  int to,
  DateTime depart, {
  required List<TripRecord> trips,
  required List<Estimate> estimates,
  required DriveComparison comparison,
}) =>
    legTime(from, to, depart, trips: trips, estimates: estimates, comparison: comparison) ??
    legTime(
      from,
      to,
      depart,
      trips: joinedTrips(trips, from, to),
      estimates: const [],
      comparison: comparison,
    );

/// "You can stop at [stop] and still be home by [promised]."
class Suggestion {
  const Suggestion({
    required this.at,
    required this.stop,
    required this.dest,
    required this.departAt,
    required this.arriveAt,
    required this.promised,
    required this.dwell,
    required this.weekdays,
    this.extra,
    this.need,
    this.shop,
  });

  /// Where the driver is parked now.
  final int at;

  /// The errand on the way: a place, or a kind of shop (`anyShop`).
  final int stop;

  /// Where they are heading after it.
  final int dest;

  /// When they usually leave, or now if that time has passed or they are
  /// leaving already.
  final DateTime departAt;

  /// Best estimate of the arrival at [dest], stop included.
  final DateTime arriveAt;

  /// The time SawAI says out loud: [arriveAt] plus the margin, rounded up
  /// to five minutes.
  final DateTime promised;

  /// Usual length of the stop.
  final Duration dwell;

  /// The days the stop usually happens on.
  final Set<int> weekdays;

  /// Extra time compared with driving straight there, when known.
  final Duration? extra;

  /// The need score, 0 to 1; null under [SuggestRule.fixed].
  final double? need;

  /// The shop to stop at, when [stop] is a kind of shop.
  final ShopStop? shop;

  Suggestion withShop(ShopStop shop, {required DateTime promised}) => Suggestion(
    at: at,
    stop: stop,
    dest: dest,
    departAt: departAt,
    arriveAt: arriveAt,
    promised: promised,
    dwell: dwell,
    weekdays: weekdays,
    extra: extra,
    need: need,
    shop: shop,
  );
}

/// Why SawAI said nothing. In the order the checks run.
enum QuietReason {
  /// In class, by their schedule.
  inClass,

  /// No usual departure from here at about this time: nothing to decide.
  noPlan,

  /// No usual stop on the way today.
  noErrand,

  /// The user asked not to be told about this stop.
  turnedOff,

  /// Already suggested today.
  alreadySuggested,

  /// Already stopped there today.
  alreadyStopped,

  /// They rarely made this stop lately, or kept turning it down.
  lowNeed,

  /// A drive time isn't known well enough.
  unsure,

  /// The stop would make the driver later than their goal.
  wouldBeLate,

  /// The stop would make the driver late for class.
  lateForClass,
}

sealed class Decision {}

class Speak extends Decision {
  Speak(this.suggestion);
  final Suggestion suggestion;
}

/// Worth saying, but not worth interrupting for: it waits on Home without a
/// notification.
class Defer extends Decision {
  Defer(this.suggestion);
  final Suggestion suggestion;
}

class Quiet extends Decision {
  Quiet(this.reason, {this.late});
  final QuietReason reason;

  /// The usual stop that would make them late, for [QuietReason.wouldBeLate]
  /// and [QuietReason.lateForClass]: another one on the way may still fit.
  final LateStop? late;
}

/// A usual stop there isn't time for, on the way to [dest].
typedef LateStop = ({int stop, int dest, DateTime departAt});

/// How [decide] judges whether a usual stop is wanted.
enum SuggestRule {
  /// The need score: speak, defer or stay quiet.
  need,

  /// Always speak about a usual stop. The first version of SawAI, kept as
  /// the baseline to compare against.
  fixed,
}

/// Everything a decision is made from.
class SuggestInput {
  const SuggestInput({
    required this.at,
    required this.now,
    required this.routines,
    required this.kinds,
    required this.trips,
    required this.visits,
    required this.estimates,
    required this.comparison,
    this.midnight,
    this.schedule = Schedule.none,
    this.homeBy,
    this.turnedOff = const {},
    this.suggestedToday = const {},
    this.past = const [],
    this.rule = SuggestRule.need,
    this.settings = const NeedSettings(),
    this.leaving = false,
  });

  /// The place the driver is parked at.
  final int at;
  final DateTime now;

  /// The midnight before [now], if the caller has it. Working it out looks
  /// up the time zone, which adds up in a replay.
  final DateTime? midnight;
  final List<Routine> routines;
  final Map<int, PlaceKind> kinds;
  final List<TripRecord> trips;
  final List<Visit> visits;
  final List<Estimate> estimates;
  final DriveComparison comparison;

  /// Their weekly classes, if they entered any.
  final Schedule schedule;

  /// The user's goal, in minutes after midnight: be home by then.
  final int? homeBy;

  /// Stops the user asked not to be told about.
  final Set<int> turnedOff;

  /// Stops already suggested today.
  final Set<int> suggestedToday;

  /// Earlier suggestions with their answers, for the need score.
  final List<SuggestionRecord> past;
  final SuggestRule rule;
  final NeedSettings settings;

  /// The driver is leaving now, whatever the usual time: they opened a map
  /// ([LeavingWatch]).
  final bool leaving;
}

/// Decides whether to suggest a stop now. Only called while parked.
///
/// SawAI speaks when all of these hold:
/// 1. The driver isn't in class, and is expected to leave here at about this
///    time today ([plannedDrives]: a trip routine, or their schedule): it is
///    between 30 minutes before and 20 after that time. Or they are leaving
///    now ([SuggestInput.leaving]), up to [leavingWithin] from that time.
/// 2. They usually make a short stop on the way on this weekday (a stop
///    routine whose next place is where they're heading).
/// 3. They haven't stopped there yet today, it hasn't been suggested today,
///    and they didn't turn it off.
/// 4. They are likely to want it: the need score ([needFor]) is at least
///    [needSpeakFrom]. From [needDeferFrom] up to that, the suggestion is deferred
///    instead. The likeliest stop is tried first.
/// 5. Both drives, to the stop and on from it, have a trusted time.
/// 6. With the stop, the arrival plus the margin is still before their
///    goal, if they set one, and before their class.
Decision decide(SuggestInput i) {
  final now = i.now;
  final today = i.midnight ?? DateTime(now.year, now.month, now.day);

  Leg? leg(int from, int to, DateTime at) =>
      legTime(from, to, at, trips: i.trips, estimates: i.estimates, comparison: i.comparison);

  // 1. Where they are expected to go from here at about this time.
  if (i.kinds[i.at] == PlaceKind.campus && i.schedule.inClass(now)) {
    return Quiet(QuietReason.inClass);
  }
  PlannedDrive? plan;
  for (final p in plannedDrives(
    from: i.at,
    midnight: today,
    routines: i.routines,
    trips: i.trips,
    schedule: i.schedule,
    kinds: i.kinds,
    longestTo: (campus, depart) => leg(i.at, campus, depart)?.longest,
  )) {
    final away = p.leaveAt.difference(now).abs();
    if (i.leaving ? away > leavingWithin : now.isBefore(p.opens) || now.isAfter(p.closes)) {
      continue;
    }
    if (plan == null || away < plan.leaveAt.difference(now).abs()) {
      plan = p;
    }
  }
  if (plan == null) return Quiet(QuietReason.noPlan);
  final departAt = i.leaving || now.isAfter(plan.leaveAt) ? now : plan.leaveAt;

  // 2. Short stops usually made on this way, today's weekday.
  final usualMinute = minuteOf(plan.leaveAt);
  final errands =
      <(Routine, double?)>[
        for (final r in i.routines)
          if (r.type == RoutineType.stop &&
              r.weekdays.contains(now.weekday) &&
              r.place != i.at &&
              r.nextPlace != null &&
              r.nextPlace != i.at &&
              (plan.to == r.place || plan.to == r.nextPlace))
            (
              r,
              switch (i.rule) {
                SuggestRule.fixed => null,
                SuggestRule.need => needFor(
                  r,
                  from: i.at,
                  minuteOfDay: usualMinute,
                  now: now,
                  trips: i.trips,
                  past: i.past,
                  settings: i.settings,
                ).score,
              },
            ),
      ]..sort((a, b) {
        final byNeed = (b.$2 ?? 0).compareTo(a.$2 ?? 0);
        return byNeed != 0 ? byNeed : b.$1.count.compareTo(a.$1.count);
      });
  if (errands.isEmpty) return Quiet(QuietReason.noErrand);

  QuietReason? why;
  LateStop? late;
  for (final (s, need) in errands) {
    final dest = s.nextPlace!;
    QuietReason? skip;
    if (i.turnedOff.contains(s.place)) {
      skip = QuietReason.turnedOff;
    } else if (i.suggestedToday.contains(s.place)) {
      skip = QuietReason.alreadySuggested;
    } else if (i.visits.any(
      (v) => v.placeId == s.place && !v.arrive.isBefore(today) && v.arrive.isBefore(now),
    )) {
      skip = QuietReason.alreadyStopped;
    } else if (need != null && need < i.settings.deferFrom) {
      // 4. The need score.
      skip = QuietReason.lowNeed;
    }
    if (skip != null) {
      why ??= skip;
      continue;
    }

    // 5. Drive times.
    final toStop = leg(i.at, s.place, departAt);
    final onward = toStop == null
        ? null
        : leg(s.place, dest, departAt.add(toStop.duration + s.typical));
    if (toStop == null ||
        onward == null ||
        toStop.margin > maxMargin ||
        onward.margin > maxMargin) {
      why ??= QuietReason.unsure;
      continue;
    }
    final total = toStop.duration + s.typical + onward.duration;
    final arriveAt = departAt.add(total);
    final margin = together([toStop.margin, onward.margin, s.varies]);
    final promised = ceilTo5(arriveAt.add(margin));

    // 6. The goal, and the class.
    final goal = i.homeBy;
    if (goal != null && (i.kinds[dest] ?? PlaceKind.other) == PlaceKind.home) {
      if (promised.isAfter(today.add(Duration(minutes: goal)))) {
        if (why == null) late = (stop: s.place, dest: dest, departAt: departAt);
        why ??= QuietReason.wouldBeLate;
        continue;
      }
    }
    if (i.kinds[dest] == PlaceKind.campus) {
      final start = i.schedule.classFor(departAt);
      if (start != null && promised.isAfter(start)) {
        if (why == null) late = (stop: s.place, dest: dest, departAt: departAt);
        why ??= QuietReason.lateForClass;
        continue;
      }
    }

    final direct = leg(i.at, dest, departAt);
    final suggestion = Suggestion(
      at: i.at,
      stop: s.place,
      dest: dest,
      departAt: departAt,
      arriveAt: arriveAt,
      promised: promised,
      dwell: s.typical,
      weekdays: s.weekdays,
      extra: direct == null ? null : total - direct.duration,
      need: need,
    );
    return need != null && need < i.settings.speakFrom ? Defer(suggestion) : Speak(suggestion);
  }
  return Quiet(why ?? QuietReason.noErrand, late: late);
}

/// Independent errors add up as a root sum of squares.
Duration together(List<Duration> margins) => Duration(
  seconds: math.sqrt(margins.fold<num>(0, (a, m) => a + math.pow(m.inSeconds, 2))).ceil(),
);

/// When they need to be at [place] for a drive leaving at [depart]: their goal
/// for home, the next class for campus. Null without either.
DateTime? goalFor(
  int place,
  DateTime depart, {
  required Map<int, PlaceKind> kinds,
  required int? homeBy,
  required Schedule schedule,
}) => switch (kinds[place]) {
  PlaceKind.home when homeBy != null => DateTime(
    depart.year,
    depart.month,
    depart.day,
  ).add(Duration(minutes: homeBy)),
  PlaceKind.campus => schedule.classFor(depart),
  _ => null,
};

/// When they would arrive with a stop at [w], on a drive that takes
/// [direct] without it: the time SawAI says, margin included.
DateTime arriveWith(OnTheWay w, DateTime depart, Leg direct) =>
    ceilTo5(depart.add(direct.longest + w.added));

/// Rounds up to the next five minutes: 5:51 → 5:55, 5:55 → 5:55.
DateTime ceilTo5(DateTime t) {
  final base = DateTime(t.year, t.month, t.day, t.hour, t.minute);
  final up = base.isBefore(t) ? base.add(const Duration(minutes: 1)) : base;
  final over = up.minute % 5;
  return over == 0 ? up : up.add(Duration(minutes: 5 - over));
}
