import '../l10n/strings.dart';
import '../trips/store.dart';
import 'places.dart';
import 'routines.dart';

/// What SawAI has learned so far, ready to show.
class Learned {
  Learned({
    required List<Place> places,
    required this.kinds,
    required this.routines,
    required this.daysRecorded,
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
  final int daysRecorded;
  final Map<int, int> _numbers;

  PlaceKind kindOf(int id) => kinds[id] ?? PlaceKind.other;

  /// The number in "Place 3".
  int numberOf(int id) => _numbers[id] ?? id;

  /// The user's name, else Home / Campus, else "Place 3".
  Bi label(int? placeId) {
    if (placeId == null) return S.stop;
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
