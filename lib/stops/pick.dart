import '../drive/route_time.dart';
import '../learn/places.dart';
import '../learn/shop_habits.dart';
import '../suggest/engine.dart';
import 'offers.dart';
import 'poi.dart';
import 'prefs.dart';
import 'rank.dart';

/// Names the shop for [s], a suggestion to stop at some shop of a kind: the
/// first in the ranking ([rankStops]) on [path], the road to where they are
/// heading.
///
/// Null when there is none to name: no shop on the road, none with a name the
/// driver could look for, only ones they asked not to hear about or that cost
/// more than their budget, or none that still makes [goal].
///
/// [direct] is the drive without a stop. A shop that takes longer than their
/// usual stop of this kind moves the promised time.
Suggestion? pickShop(
  Suggestion s, {
  required List<LatLng> path,
  required List<Poi> pois,
  required List<Offer> offers,
  required List<Place> places,
  required Map<int, PlaceKind> kinds,
  required List<Visit> visits,
  required DateTime now,
  required Leg? direct,
  DateTime? goal,
  StopPrefs prefs = StopPrefs.none,
  bool samples = sampleOffersCount,
}) {
  final kind = kindOfShop(s.stop);
  if (kind == null) return s;
  final ranked = rankStops(
    kind,
    path: path,
    pois: pois,
    offers: offers,
    places: places,
    kinds: kinds,
    visits: visits,
    now: now,
    prefs: prefs,
    samples: samples,
    goal: goal,
    arriveBy: (w) {
      final by = direct == null ? s.promised : arriveWith(w, s.departAt, direct);
      return by.isAfter(s.promised) ? by : s.promised;
    },
  );
  for (final c in ranked) {
    if (c.late || c.avoided || c.overBudget) continue;
    final poi = c.poi, business = c.offer?.business;
    if (poi.name == null && poi.nameAr == null && business == null) continue;
    return s.withShop(
      ShopStop(
        Poi(
          id: poi.id,
          category: poi.category,
          lat: poi.lat,
          lng: poi.lng,
          name: poi.name ?? (poi.nameAr == null ? business?.en : null),
          nameAr: poi.nameAr ?? (poi.name == null ? business?.ar : null),
        ),
        alongM: c.way.alongM,
      ),
      promised: c.arriveBy!,
    );
  }
  return null;
}
