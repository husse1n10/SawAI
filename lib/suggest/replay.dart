import '../drive/compare.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/shop_habits.dart';
import '../trips/store.dart';
import 'engine.dart';
import 'kinds.dart';
import 'need.dart';
import 'plan.dart';
import 'record.dart';

/// One suggestion the replay made, next to what the driver really did.
class ReplayCase {
  const ReplayCase({
    required this.suggestion,
    required this.madeAt,
    this.stopped = false,
    this.arrived,
    this.leftAt,
  });

  final Suggestion suggestion;
  final DateTime madeAt;

  /// They did drive to the stop when they left.
  final bool stopped;

  /// When they reached the destination after leaving, if they did.
  final DateTime? arrived;

  /// When they really left.
  final DateTime? leftAt;

  /// The promise assumed the usual departure; a later one moves it.
  Duration get lateBy {
    final left = leftAt;
    if (left == null || !left.isAfter(suggestion.departAt)) return Duration.zero;
    return left.difference(suggestion.departAt);
  }

  /// Stopped and still arrived by the promised time (moved by any late
  /// departure).
  bool get keptPromise {
    final a = arrived;
    return stopped && a != null && !a.isAfter(suggestion.promised.add(lateBy));
  }

  /// How long the trip with the stop really took, minus the estimate: the
  /// departure time is taken as it really was, early or late.
  Duration? get arrivalError {
    final a = arrived;
    final left = leftAt;
    if (!stopped || a == null || left == null) return null;
    return a.difference(left) - suggestion.arriveAt.difference(suggestion.departAt);
  }
}

class ReplayReport {
  const ReplayReport({
    required this.days,
    required this.cases,
    required this.quiet,
    this.held = const [],
  });

  final int days;
  final List<ReplayCase> cases;

  /// Deferred suggestions: no notification, only waiting on Home.
  final List<ReplayCase> held;

  /// How often SawAI held back, by reason, counted once per departure.
  /// Departures with nothing to decide (no usual plan) aren't counted.
  final Map<QuietReason, int> quiet;

  int get stopped => cases.where((c) => c.stopped).length;
  int get kept => cases.where((c) => c.keptPromise).length;

  /// Median |real − estimated| trip time over the drives with the stop.
  Duration? get typicalArrivalError {
    final e = [
      for (final c in cases)
        if (c.arrivalError case final d?) d.abs(),
    ]..sort();
    if (e.isEmpty) return null;
    final mid = e.length ~/ 2;
    return e.length.isOdd ? e[mid] : (e[mid - 1] + e[mid]) ~/ 2;
  }
}

/// How a simulated driver answers a suggestion.
typedef SimulatedAnswer = ({SuggestionResponse? response, bool? useful});

/// [c] as the suggestion the app would have stored.
SuggestionRecord recordOf(
  ReplayCase c, {
  required int id,
  bool held = false,
  SuggestionResponse? response,
  bool? useful,
}) => SuggestionRecord(
  id: id,
  madeAt: c.madeAt,
  at: c.suggestion.at,
  stop: c.suggestion.stop,
  dest: c.suggestion.dest,
  departAt: c.suggestion.departAt,
  arriveAt: c.suggestion.arriveAt,
  promised: c.suggestion.promised,
  dwell: c.suggestion.dwell,
  weekdays: c.suggestion.weekdays,
  extra: c.suggestion.extra,
  response: response,
  useful: useful,
  held: held,
  need: c.suggestion.need,
);

/// Replays the recorded days as if SawAI had been running: on each day it
/// knows only what was recorded before that day, plus that day's drives
/// so far, and checks every [step] while parked. [past]: the real
/// suggestions, whose dismissals count from the day after. [respond]: a
/// simulated driver's answer to each replayed suggestion, which counts the
/// same way.
ReplayReport replay(
  LearnData data,
  List<Estimate> estimates, {
  int? homeBy,
  SuggestRule rule = SuggestRule.need,
  NeedSettings settings = const NeedSettings(),
  List<SuggestionRecord> past = const [],
  SimulatedAnswer Function(ReplayCase c, {required bool held})? respond,
  Duration step = const Duration(minutes: 5),
}) {
  DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
  final days = {for (final v in data.visits) dayOf(v.arrive)}.toList()..sort();
  final cases = <ReplayCase>[];
  final held = <ReplayCase>[];
  final quiet = <QuietReason, int>{};
  final answered = [...past];
  final ended = KindFinder();
  final notEnded = [...data.visits];

  for (final day in days) {
    final next = day.add(const Duration(days: 1));
    // Learned from everything before this day.
    final pastVisits = [
      for (final v in data.visits)
        if (v.arrive.isBefore(day))
          Visit(
            placeId: v.placeId,
            arrive: v.arrive,
            leave: v.leave == null || v.leave!.isAfter(day) ? day : v.leave,
            byCar: v.byCar,
          ),
    ];
    final pastTrips = [
      for (final t in data.trips)
        if (!t.end.isAfter(day)) t,
    ];
    final pastEstimates = [
      for (final e in estimates)
        if (e.askedAt.isBefore(day)) e,
    ];
    notEnded.removeWhere((v) {
      final leave = v.leave;
      if (leave == null || leave.isAfter(day)) return false;
      ended.add(v, until: leave);
      return true;
    });
    final soFar = ended.copy();
    for (final v in notEnded) {
      if (v.arrive.isBefore(day)) soFar.add(v, until: day);
    }
    final schedule = data.schedule.knownBy(day);
    final kinds = schedule.applyTo(soFar.kinds(), pastVisits);
    final routines = findRoutines(trips: pastTrips, visits: pastVisits, kinds: kinds, now: day);
    final shops = shopKinds(data.nearShops, pastVisits);
    // For what happened after a suggestion about a kind of shop.
    late final tripsByKind = asShopKinds(
      trips: data.trips,
      visits: data.visits,
      shops: shops,
      kinds: kinds,
    ).trips;
    final shopRoutines = findShopRoutines(
      trips: pastTrips,
      visits: pastVisits,
      shops: shops,
      kinds: kinds,
      now: day,
    );
    final comparison = DriveComparison.from(pastTrips, pastEstimates);
    final pastSuggestions = [
      for (final s in answered)
        if (s.madeAt.isBefore(day)) s,
    ];
    final suggested = <int>{};

    // Each stay that overlaps this day.
    final stays = [
      for (final v in data.visits)
        if (v.arrive.isBefore(next) && (v.leave == null || v.leave!.isAfter(day))) v,
    ];
    for (final stay in stays) {
      final from = stay.arrive.isAfter(day) ? stay.arrive : day;
      final until = stay.leave == null || stay.leave!.isAfter(next) ? next : stay.leave!;
      // The only times worth checking: around an expected departure from here.
      final windows = [
        for (final habits in [routines, shopRoutines])
          for (final p in plannedDrives(
            from: stay.placeId,
            midnight: day,
            routines: habits,
            trips: pastTrips,
            schedule: schedule,
            kinds: kinds,
            longestTo: (campus, depart) => legTime(
              stay.placeId,
              campus,
              depart,
              trips: pastTrips,
              estimates: pastEstimates,
              comparison: comparison,
            )?.longest,
          ))
            (p.opens, p.closes),
      ];
      if (windows.isEmpty) continue;
      QuietReason? last;
      for (var t = from; t.isBefore(until); t = t.add(step)) {
        if (!windows.any((w) => !t.isBefore(w.$1) && !t.isAfter(w.$2))) continue;
        final decision = decideBoth(
          SuggestInput(
            at: stay.placeId,
            now: t,
            midnight: day,
            routines: routines,
            kinds: kinds,
            // Today's drives count once they have ended.
            trips: [
              ...pastTrips,
              for (final d in data.trips)
                if (d.end.isAfter(day) && !d.end.isAfter(t)) d,
            ],
            visits: [
              ...pastVisits,
              for (final v in data.visits)
                if (!v.arrive.isBefore(day) && v.arrive.isBefore(t)) v,
            ],
            estimates: pastEstimates,
            comparison: comparison,
            schedule: schedule,
            homeBy: homeBy,
            suggestedToday: withKinds(suggested, shops),
            past: pastSuggestions,
            rule: rule,
            settings: settings,
          ),
          shopRoutines: shopRoutines,
          shops: shops,
        );
        switch (decision) {
          case Speak(:final suggestion) || Defer(:final suggestion):
            final deferred = decision is Defer;
            final c = outcomeOf(
              suggestion,
              t,
              stay,
              kindOfShop(suggestion.stop) == null ? data.trips : tripsByKind,
            );
            suggested.add(suggestion.stop);
            (deferred ? held : cases).add(c);
            if (respond != null) {
              final a = respond(c, held: deferred);
              answered.add(
                recordOf(
                  c,
                  id: answered.length + 1,
                  held: deferred,
                  response: a.response,
                  useful: a.useful,
                ),
              );
            }
            last = null;
          case Quiet(:final reason):
            if (reason != QuietReason.noPlan && reason != QuietReason.alreadySuggested) {
              last = reason;
            }
        }
        if (decision is! Quiet) break;
      }
      if (last != null) quiet[last] = (quiet[last] ?? 0) + 1;
    }
  }
  return ReplayReport(days: days.length, cases: cases, held: held, quiet: quiet);
}

/// What the driver did after leaving [stay]: used by the replay, and for
/// real suggestions in the study report.
ReplayCase outcomeOf(Suggestion s, DateTime madeAt, Visit stay, List<TripRecord> trips) {
  final left = stay.leave;
  if (left == null) return ReplayCase(suggestion: s, madeAt: madeAt);
  TripRecord? nextFrom(int place, DateTime after) {
    TripRecord? best;
    for (final t in trips) {
      if (t.fromPlace != place || t.start.isBefore(after.subtract(const Duration(minutes: 1)))) {
        continue;
      }
      if (best == null || t.start.isBefore(best.start)) best = t;
    }
    return best;
  }

  final first = nextFrom(s.at, left);
  if (first == null) return ReplayCase(suggestion: s, madeAt: madeAt, leftAt: left);
  if (first.toPlace == s.dest) {
    return ReplayCase(suggestion: s, madeAt: madeAt, leftAt: left, arrived: first.end);
  }
  if (first.toPlace != s.stop) return ReplayCase(suggestion: s, madeAt: madeAt, leftAt: left);
  final second = nextFrom(s.stop, first.end);
  return ReplayCase(
    suggestion: s,
    madeAt: madeAt,
    leftAt: left,
    stopped: true,
    arrived: second != null && second.toPlace == s.dest ? second.end : null,
  );
}
