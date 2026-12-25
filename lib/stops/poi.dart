/// Kinds of stop SawAI can look for on the way. The order is stored with
/// suggestions (`anyShop`): add new ones at the end.
enum Category { pharmacy, fuel, bakery, cafe, atm, supermarket, food }

/// What a place to eat serves. Known for about three in ten of them.
enum Food { lebanese, sandwiches, burgers, pizza, chicken, seafood, asian }

/// Reads a list of [Food] names. Ones this version doesn't know are left out.
Set<Food> foodsFrom(Object? names) => {
  if (names is List)
    for (final n in names) ?Food.values.asNameMap()[n],
};

/// A shop or service from OpenStreetMap, from the list for all of Lebanon
/// that the phone downloads. Matching it to the driver's road happens on the
/// phone.
class Poi {
  const Poi({
    required this.id,
    required this.category,
    required this.lat,
    required this.lng,
    this.name,
    this.nameAr,
    this.foods = const {},
  });

  /// The OpenStreetMap id.
  final int id;
  final Category category;
  final double lat;
  final double lng;
  final String? name;
  final String? nameAr;

  /// For a place to eat, what it serves. Empty when the map doesn't say.
  final Set<Food> foods;

  factory Poi.fromJson(Category category, Map<String, Object?> j) => Poi(
    id: (j['id']! as num).toInt(),
    category: category,
    lat: (j['lat']! as num).toDouble(),
    lng: (j['lng']! as num).toDouble(),
    name: j['name'] as String?,
    nameAr: j['name_ar'] as String?,
    foods: foodsFrom(j['foods']),
  );
}

/// The shop a suggestion names, and how far along the drive it is.
class ShopStop {
  const ShopStop(this.poi, {required this.alongM});

  final Poi poi;
  final double alongM;
}

/// How long a stop of each kind takes, when the driver has no stop of their
/// own there to go by.
Duration usualStop(Category c) => Duration(
  minutes: switch (c) {
    Category.atm => 3,
    Category.fuel || Category.pharmacy || Category.bakery => 5,
    Category.cafe => 10,
    Category.supermarket => 15,
    Category.food => 20,
  },
);

/// A stop at a shop is no longer than this. A longer stay next to one is
/// something else: work, a friend's house. A meal can take a while.
Duration longestStop(Category c) => Duration(minutes: c == Category.food ? 90 : 45);
