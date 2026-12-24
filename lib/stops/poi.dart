/// Kinds of stop SawAI can look for on the way. The order is stored with
/// suggestions (`anyShop`): add new ones at the end.
enum Category { pharmacy, fuel, bakery, cafe, atm, supermarket }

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
  });

  /// The OpenStreetMap id.
  final int id;
  final Category category;
  final double lat;
  final double lng;
  final String? name;
  final String? nameAr;

  factory Poi.fromJson(Category category, Map<String, Object?> j) => Poi(
    id: (j['id']! as num).toInt(),
    category: category,
    lat: (j['lat']! as num).toDouble(),
    lng: (j['lng']! as num).toDouble(),
    name: j['name'] as String?,
    nameAr: j['name_ar'] as String?,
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
  },
);
