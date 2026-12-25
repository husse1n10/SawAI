import '../drive/compare.dart';
import '../drive/route_time.dart';
import '../learn/learned.dart';
import '../learn/shop_habits.dart';
import '../stops/offers.dart';
import '../stops/poi.dart';
import '../stops/prefs.dart';
import '../stops/rank.dart';
import '../suggest/engine.dart';
import '../suggest/record.dart';
import '../trips/store.dart';
import 'now.dart';

/// A shop worth knowing about besides the usual stop. Shown on Home, never
/// as a notification.
class OtherStop {
  const OtherStop(this.choice, {required this.dest, this.same = false});

  final StopChoice choice;

  /// Where the drive goes.
  final int dest;

  /// It is the usual stop itself, which has an offer.
  final bool same;
}

/// Looks for another shop of the same kind as the usual stop, on the road
/// driven last time:
/// - The usual stop would make them late: the best one that doesn't.
/// - The usual stop is suggested: the best one with an offer they can use, or
///   the offer at the usual stop.
///
/// Null when SawAI doesn't know what kind of shop the usual stop is, or can't
/// time the drive.
OtherStop? otherStop({
  required SuggestionRecord? active,
  required HomeNow home,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required Map<Category, List<Poi>> pois,
  required Map<(int, int), List<LatLng>> paths,
  required List<Offer> offers,
  required DateTime now,
  StopPrefs prefs = StopPrefs.none,
  bool samples = sampleOffersCount,
}) {
  final late = active == null ? home.late : null;
  final (at, stop, dest, departAt) = switch ((active, late)) {
    (final a?, _) => (a.at, a.stop, a.dest, a.departAt.isBefore(now) ? now : a.departAt),
    (_, final l?) => (home.place, l.stop, l.dest, l.departAt),
    _ => (null, 0, 0, now),
  };
  final path = paths[(at, dest)];
  if (at == null || path == null) return null;

  // The shop at the usual place, or the one named for a kind of shop. Late for
  // a kind of shop, there is no usual one.
  final usualPlace = learned.places[stop];
  final usual = usualPlace == null
      ? active?.shop?.poi
      : shopAt(usualPlace, switch (data.shops[stop]) {
          final kind? => pois[kind] ?? const [],
          null => pois.values.expand((l) => l),
        });
  final kind = kindOfShop(stop) ?? usual?.category;
  if (kind == null) return null;
  bool isUsual(StopChoice c) => c.poi.category == usual?.category && c.poi.id == usual?.id;
  final direct = driveLeg(
    at,
    dest,
    departAt,
    trips: data.trips,
    estimates: estimates,
    comparison: DriveComparison.from(data.trips, estimates),
  );
  if (direct == null || direct.margin > maxMargin) return null;

  final ranked = rankStops(
    kind,
    path: path,
    pois: pois[kind] ?? const [],
    offers: offers,
    places: data.places,
    kinds: learned.kinds,
    visits: data.visits,
    now: now,
    prefs: prefs,
    samples: samples,
    arriveBy: (w) => arriveWith(w, departAt, direct),
    goal: home.goalAt(dest, departAt),
  );
  if (late == null) {
    final here = ranked.where((c) => isUsual(c) && c.offer != null).firstOrNull;
    if (here != null) return OtherStop(here, dest: dest, same: true);
  }
  for (final c in ranked) {
    if (c.late || c.avoided || c.overBudget || isUsual(c)) continue;
    if (late == null && c.offer == null) continue;
    return OtherStop(c, dest: dest);
  }
  return null;
}
