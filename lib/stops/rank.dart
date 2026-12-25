import 'dart:math' as math;

import '../drive/route_time.dart';
import '../learn/places.dart';
import '../trips/geo.dart';
import 'corridor.dart';
import 'offers.dart';
import 'poi.dart';
import 'prefs.dart';

/// What the driver's own habit, an offer and food they like are worth, in
/// minutes of detour.
/// Chosen, not learned: docs/ranking.md says why, and what changes when they
/// do.
class RankWeights {
  const RankWeights({this.habit = 5, this.offer = 3, this.food = 3});

  /// For the shop where all their stops of this kind are.
  final double habit;

  /// For a verified offer they can use.
  final double offer;

  /// For a place that serves food they said they like.
  final double food;
}

/// The sample offers are for shops that don't exist, so they don't count,
/// except in a build made for a demo:
/// `--dart-define=SAWAI_SAMPLE_OFFERS=true`.
const sampleOffersCount = bool.fromEnvironment('SAWAI_SAMPLE_OFFERS');

/// A place this close to a shop is where the driver parks for it.
const atShopM = 100.0;

/// An offer with the shop's name this close to it is that shop's.
const sameShopM = 150.0;

/// So is one this close to a shop the map has no name for.
const unnamedShopM = 40.0;

/// A stop this old counts half as much as one from today, as in the need
/// score.
const habitHalfLife = Duration(days: 28);

/// Further than this from the usual road, the driver took another one.
const offRoadLimitM = 500.0;

/// One shop on the way, and what speaks for it.
class StopChoice {
  const StopChoice(
    this.way, {
    this.arriveBy,
    this.offer,
    this.times = 0,
    this.late = false,
    this.overBudget = false,
    this.unmet = 0,
    this.avoided = false,
    this.score = 0,
  });

  final OnTheWay way;

  /// When they would arrive with a stop there. Null when SawAI can't time
  /// the drive.
  final DateTime? arriveBy;

  /// A verified offer there that this driver can use.
  final Offer? offer;

  /// How often they stopped there before.
  final int times;

  /// It would make them miss their goal, or their class.
  final bool late;

  /// All SawAI knows of there costs more than they want to spend.
  final bool overBudget;

  /// 0 when SawAI knows this place to have what was asked for. A kind of food it
  /// isn't known to serve (2) weighs more than a price nobody knows (1): asked
  /// for a cheap pizza, a cheap burger is no answer.
  final int unmet;

  /// They asked SawAI not to suggest this place.
  final bool avoided;

  /// Extra minutes, less what the habit, the offer and the food are worth. The
  /// lowest comes first.
  final double score;

  Poi get poi => way.poi;

  /// What they would pay there, when SawAI knows.
  double? get price => offer?.price;
}

/// Whether [o] is a real offer from a checked business.
bool offerIsReal(Offer o, {bool samples = sampleOffersCount}) =>
    o.verified && (samples || !o.sample);

/// Whether [o] counts for this driver on [now]'s day: real, not over, for
/// them, and not more than they want to spend. One without a price counts.
bool offerCounts(
  Offer o, {
  required DateTime now,
  required StopPrefs prefs,
  bool samples = sampleOffersCount,
}) => _isForThem(o, now, prefs, samples) && !overBudget(o, prefs.budget);

bool _isForThem(Offer o, DateTime now, StopPrefs prefs, bool samples) =>
    offerIsReal(o, samples: samples) &&
    !(o.until?.isBefore(DateTime(now.year, now.month, now.day)) ?? false) &&
    (o.eligibility == Eligibility.everyone || prefs.student);

/// Whether [o] is known to cost more than [budget].
bool overBudget(Offer o, double? budget) => budget != null && o.price != null && o.price! > budget;

/// The shop [p] is at, or null.
Poi? shopAt(Place p, Iterable<Poi> shops) => shopsAt(p, shops).firstOrNull;

/// The shops within [atShopM] of [p], the nearest first.
List<Poi> shopsAt(Place p, Iterable<Poi> shops) {
  final found = [
    for (final s in shops)
      // A degree of latitude is 111 km everywhere: a cheap first check.
      if ((s.lat - p.lat).abs() <= 0.001) (s, distanceM(p.lat, p.lng, s.lat, s.lng)),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [
    for (final (s, m) in found)
      if (m <= atShopM) s,
  ];
}

/// Ranks the shops of one kind along [path], the best first.
///
/// 1. Only shops within [maxOffM] of the road, and still ahead of
///    [position] while driving.
/// 2. Those that would make the driver miss [goal] go last. Before them, places
///    they asked not to hear about, and before those, places where all SawAI
///    knows of costs more than their budget.
/// 3. A question can ask for a price ([maxPrice], in place of the budget from
///    Settings) or a kind of [food]: places known to have it go first, the food
///    before the price.
/// 4. The rest by [StopChoice.score]: the detour in minutes, less up to
///    [RankWeights.habit] for the shop they usually stop at, less
///    [RankWeights.offer] for a verified offer they can use, less
///    [RankWeights.food] for food they like.
///
/// Everything runs on the phone, on lists that are the same for everyone.
List<StopChoice> rankStops(
  Category category, {
  required List<LatLng> path,
  required List<Poi> pois,
  required List<Place> places,
  required Map<int, PlaceKind> kinds,
  required List<Visit> visits,
  required DateTime now,
  List<Offer> offers = const [],
  StopPrefs prefs = StopPrefs.none,
  double? maxPrice,
  Food? food,
  LatLng? position,
  DateTime? Function(OnTheWay)? arriveBy,
  DateTime? goal,
  RankWeights weights = const RankWeights(),
  bool samples = sampleOffersCount,
}) {
  // The shops on the map, plus those only an offer knows.
  final shops = [...pois];
  final usable = <Poi, Offer>{};
  final tooMuch = <Poi>{};
  final able = StopPrefs(student: prefs.student, budget: maxPrice ?? prefs.budget);
  for (final o in offers) {
    if (o.category != category || !offerIsReal(o, samples: samples)) continue;
    var shop = _shopOf(o, pois);
    if (shop == null) shops.add(shop = o.asPoi);
    if (!_isForThem(o, now, able, samples)) continue;
    if (overBudget(o, able.budget)) {
      tooMuch.add(shop);
      continue;
    }
    // Of two there, the one with the lower price.
    final other = usable[shop];
    if (other == null || (o.price ?? double.infinity) < (other.price ?? double.infinity)) {
      usable[shop] = o;
    }
  }

  final (weight: habit, :times, :avoided) = _habits(
    shops,
    places,
    kinds,
    visits,
    now,
    longestStop(category),
  );
  final total = habit.values.fold(0.0, (a, b) => a + b);

  final out = [
    for (final w in onTheWay(path, shops, position: position))
      () {
        final arrive = arriveBy?.call(w);
        final offer = usable[w.poi];
        final detour = (w.added - usualStop(category)).inSeconds / 60;
        // One more stop than there were, so a single visit isn't a habit yet.
        final share = (habit[w.poi] ?? 0) / (total + 1);
        final liked = w.poi.foods.any(prefs.foods.contains);
        return StopChoice(
          w,
          arriveBy: arrive,
          offer: offer,
          times: times[w.poi] ?? 0,
          late: goal != null && arrive != null && arrive.isAfter(goal),
          overBudget: offer == null && tooMuch.contains(w.poi),
          unmet:
              (maxPrice != null && offer?.price == null ? 1 : 0) +
              (food != null && !w.poi.foods.contains(food) ? 2 : 0),
          avoided: avoided.contains(w.poi),
          score:
              detour -
              weights.habit * share -
              (offer == null ? 0 : weights.offer) -
              (liked ? weights.food : 0),
        );
      }(),
  ];
  int last(bool b) => b ? 1 : 0;
  out.sort((a, b) {
    for (final c in [
      last(a.late).compareTo(last(b.late)),
      last(a.avoided).compareTo(last(b.avoided)),
      last(a.overBudget).compareTo(last(b.overBudget)),
      a.unmet.compareTo(b.unmet),
      a.score.compareTo(b.score),
      a.way.alongM.compareTo(b.way.alongM),
    ]) {
      if (c != 0) return c;
    }
    return a.poi.id.compareTo(b.poi.id);
  });
  return out;
}

/// The shop on the map that [o] is from: the same name close by, or a shop
/// without a name right there.
Poi? _shopOf(Offer o, List<Poi> pois) {
  String key(String s) => s.trim().toLowerCase();
  final names = {key(o.business.en), key(o.business.ar)};
  Poi? best;
  var bestM = double.infinity;
  for (final p in pois) {
    if ((p.lat - o.lat).abs() > 0.0015) continue;
    final known = [p.name, p.nameAr].nonNulls.map(key);
    if (known.isNotEmpty && !known.any(names.contains)) continue;
    final m = distanceM(p.lat, p.lng, o.lat, o.lng);
    if (m <= (known.isEmpty ? unnamedShopM : sameShopM) && m < bestM) {
      best = p;
      bestM = m;
    }
  }
  return best;
}

/// How often the driver stopped at each shop, recent stops counting more,
/// and the shops they asked not to hear about.
({Map<Poi, double> weight, Map<Poi, int> times, Set<Poi> avoided}) _habits(
  List<Poi> shops,
  List<Place> places,
  Map<int, PlaceKind> kinds,
  List<Visit> visits,
  DateTime now,
  Duration longest,
) {
  final weight = <Poi, double>{};
  final times = <Poi, int>{};
  final avoided = <Poi>{};
  final at = <int, Poi>{};
  for (final p in places) {
    if ((kinds[p.id] ?? PlaceKind.other) != PlaceKind.other) continue;
    final shop = shopAt(p, shops);
    if (shop == null) continue;
    at[p.id] = shop;
    if (p.noSuggest) avoided.add(shop);
  }
  for (final v in visits) {
    final shop = at[v.placeId];
    final leave = v.leave;
    if (shop == null || leave == null || leave.difference(v.arrive) > longest) continue;
    final days = now.difference(v.arrive).inHours / 24;
    if (days < 0) continue;
    weight[shop] = (weight[shop] ?? 0) + math.pow(0.5, days / habitHalfLife.inDays);
    times[shop] = (times[shop] ?? 0) + 1;
  }
  return (weight: weight, times: times, avoided: avoided);
}
