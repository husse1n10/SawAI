import '../stops/poi.dart';
import '../stops/rank.dart';
import 'places.dart';
import 'routines.dart';

/// Stands for any shop of kind [c] where a place's id goes: in routines,
/// drives and suggestions. Stored with suggestions, so a new kind goes at the
/// end of [Category].
int anyShop(Category c) => -1 - c.index;

/// The kind of shop that [id] stands for. Null for a place.
Category? kindOfShop(int id) =>
    id < 0 && id >= -Category.values.length ? Category.values[-1 - id] : null;

/// The kinds of shop at each place ([shopsAt]), the nearest first. Places
/// without one are left out.
Map<int, List<Category>> kindsNear(Iterable<Place> places, Iterable<Poi> shops) => {
  for (final p in places)
    if (shopsAt(p, shops) case final found when found.isNotEmpty)
      p.id: {for (final s in found) s.category}.toList(),
};

/// What kind of shop each place counts as. [near]: from [kindsNear].
///
/// In a town several kinds are often close by. Then it is the kind found at
/// the most of the different places they stop at ([visits]), and the nearest one
/// when that doesn't tell.
Map<int, Category> shopKinds(Map<int, List<Category>> near, Iterable<Visit> visits) {
  if (near.isEmpty) return const {};
  // At which places they stopped long or short enough for each kind.
  final stopped = <(int, Category)>{
    for (final v in visits)
      for (final kind in near[v.placeId] ?? const <Category>[])
        if (_couldBeShop(v, kind)) (v.placeId, kind),
  };
  final count = <Category, int>{};
  for (final (_, kind) in stopped) {
    count[kind] = (count[kind] ?? 0) + 1;
  }
  return {
    // The nearest comes first, so on a tie it stays.
    for (final MapEntry(key: id, value: kinds) in near.entries)
      id: kinds.reduce((a, b) => (count[b] ?? 0) > (count[a] ?? 0) ? b : a),
  };
}

/// A stop reached by car, and not too long to be one at a shop.
bool _couldBeShop(Visit v, Category kind) {
  final leave = v.leave;
  return v.byCar && leave != null && leave.difference(v.arrive) <= longestStop(kind);
}

/// The same drives and visits, with every stop at a shop as a stop at [anyShop]
/// of its kind. [shops]: which places are one.
///
/// Only a stop that can be a visit to that shop counts: reached by car, not
/// longer than [longestStop], and not at home or campus.
({List<TripRecord> trips, List<Visit> visits}) asShopKinds({
  required List<TripRecord> trips,
  required List<Visit> visits,
  required Map<int, Category> shops,
  required Map<int, PlaceKind> kinds,
}) {
  final stops = <int, List<Visit>>{};
  final outVisits = <Visit>[];
  for (final v in visits) {
    final kind = shops[v.placeId];
    if (kind == null ||
        !_couldBeShop(v, kind) ||
        (kinds[v.placeId] ?? PlaceKind.other) != PlaceKind.other) {
      outVisits.add(v);
      continue;
    }
    (stops[v.placeId] ??= []).add(v);
    outVisits.add(
      Visit(
        placeId: anyShop(kind),
        arrive: v.arrive,
        leave: v.leave,
        byCar: true,
        shopPlace: v.placeId,
      ),
    );
  }
  if (stops.isEmpty) return (trips: trips, visits: visits);

  bool same(DateTime a, DateTime b) => a.difference(b).abs() <= const Duration(minutes: 2);
  int kindAt(int place, bool Function(Visit) during) =>
      stops[place]?.any(during) ?? false ? anyShop(shops[place]!) : place;
  return (
    trips: [
      for (final t in trips)
        TripRecord(
          fromPlace: t.fromPlace == null
              ? null
              : kindAt(t.fromPlace!, (v) => same(v.leave!, t.start)),
          toPlace: kindAt(t.toPlace, (v) => same(v.arrive, t.end)),
          start: t.start,
          end: t.end,
        ),
    ],
    visits: outVisits,
  );
}

/// Habits of stopping at a kind of shop, whichever shop it is, with the usual
/// drives they are on. Empty when there are none.
///
/// The rules are those of [findRoutines], on [asShopKinds]. A habit needs at
/// least two different shops: with one, it is a habit at that place.
List<Routine> findShopRoutines({
  required List<TripRecord> trips,
  required List<Visit> visits,
  required Map<int, Category> shops,
  required Map<int, PlaceKind> kinds,
  required DateTime now,
}) {
  if (shops.isEmpty) return const [];
  final byKind = asShopKinds(trips: trips, visits: visits, shops: shops, kinds: kinds);
  if (identical(byKind.visits, visits)) return const [];
  final found = [
    for (final r in findRoutines(
      trips: byKind.trips,
      visits: byKind.visits,
      kinds: kinds,
      now: now,
      // A stop at a shop is already no longer than that kind can take.
      maxStop: longestStop(Category.food),
    ))
      if (r.type == RoutineType.trip || kindOfShop(r.place) != null && r.shops >= 2) r,
  ];
  return found.any((r) => r.type == RoutineType.stop) ? found : const [];
}
