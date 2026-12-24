import '../l10n/strings.dart';
import '../trips/store.dart';
import 'places.dart';
import 'routines.dart';
import 'shop_habits.dart';

/// What SawAI has learned so far, ready to show.
class Learned {
  Learned({
    required List<Place> places,
    required this.kinds,
    required this.routines,
    required this.daysRecorded,
    this.shopRoutines = const [],
  }) : places = {for (final p in places) p.id: p},
       // "Place 3" keeps its number: places are numbered in the order they
       // were first visited.
       _numbers = {
         for (final (i, p) in ([...places]..sort((a, b) => a.id.compareTo(b.id))).indexed)
           p.id: i + 1,
       };

  factory Learned.from(LearnData d, DateTime now) {
    final kinds = d.schedule.applyTo(inferKinds(d.visits, now), d.visits);
    return Learned(
      places: d.places,
      kinds: kinds,
      routines: findRoutines(trips: d.trips, visits: d.visits, kinds: kinds, now: now),
      shopRoutines: findShopRoutines(
        trips: d.trips,
        visits: d.visits,
        shops: d.shops,
        kinds: kinds,
        now: now,
      ),
      daysRecorded: d.daysRecorded,
    );
  }

  static final empty = Learned(
    places: const [],
    kinds: const {},
    routines: const [],
    daysRecorded: 0,
  );

  final Map<int, Place> places;
  final Map<int, PlaceKind> kinds;
  final List<Routine> routines;

  /// Habits of stopping at a kind of shop, and the drives they are on
  /// ([findShopRoutines]).
  final List<Routine> shopRoutines;

  /// Only the stops of [shopRoutines].
  Iterable<Routine> get shopHabits => shopRoutines.where((r) => r.type == RoutineType.stop);
  final int daysRecorded;
  final Map<int, int> _numbers;

  PlaceKind kindOf(int id) => kinds[id] ?? PlaceKind.other;

  /// The number in "Place 3".
  int numberOf(int id) => _numbers[id] ?? id;

  /// The user's name, else Home / Campus, else "Place 3". "Café" for a kind of
  /// shop.
  Bi label(int? placeId) {
    if (placeId == null) return S.stop;
    if (kindOfShop(placeId) case final shop?) return S.category(shop);
    final name = places[placeId]?.name;
    if (name != null) return Bi.same(name);
    return switch (kindOf(placeId)) {
      PlaceKind.home => S.home,
      PlaceKind.campus => S.campus,
      PlaceKind.other => S.placeN(numberOf(placeId)),
    };
  }

  /// Most visited first.
  List<Place> get placesByVisits =>
      places.values.toList()..sort((a, b) => b.visits.compareTo(a.visits));
}
