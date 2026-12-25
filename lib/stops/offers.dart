import '../drive/route_time.dart';
import '../l10n/bi.dart';
import '../learn/places.dart';
import '../trips/geo.dart';
import 'corridor.dart';
import 'poi.dart';

enum Eligibility { everyone, students }

/// A local offer. The phone downloads the whole list and keeps only the
/// ones near the driver's own places and drives.
class Offer {
  const Offer({
    required this.id,
    required this.business,
    required this.headline,
    required this.lat,
    required this.lng,
    this.category,
    this.eligibility = Eligibility.everyone,
    this.until,
    this.verified = false,
    this.sample = false,
    this.price,
    this.foods = const {},
  });

  final String id;
  final Bi business;
  final Bi headline;
  final double lat;
  final double lng;
  final Category? category;
  final Eligibility eligibility;

  /// The last day it is valid, if it ends.
  final DateTime? until;

  /// The business was checked by the people running the server.
  final bool verified;

  /// Test data, not a real offer. Shown as such.
  final bool sample;

  /// What one person pays with it, in dollars. Null when it isn't a price
  /// ("15% off").
  final double? price;

  /// For a place to eat, what it serves.
  final Set<Food> foods;

  factory Offer.fromJson(Map<String, Object?> j) {
    Bi bi(String key) => Bi(j[key]! as String, (j['${key}_ar'] ?? j[key])! as String);
    final until = j['until'] as String?;
    return Offer(
      id: j['id']! as String,
      business: bi('business'),
      headline: bi('headline'),
      lat: (j['lat']! as num).toDouble(),
      lng: (j['lng']! as num).toDouble(),
      category: Category.values.asNameMap()[j['category']],
      eligibility: j['eligibility'] == 'students' ? Eligibility.students : Eligibility.everyone,
      until: until == null ? null : DateTime.parse(until),
      verified: j['verified'] == true,
      sample: j['sample'] == true,
      price: (j['price'] as num?)?.toDouble(),
      foods: foodsFrom(j['foods']),
    );
  }

  /// A shop shape, so offers can be put on the road like any other stop.
  Poi get asPoi => Poi(
    id: id.hashCode,
    category: category ?? Category.supermarket,
    lat: lat,
    lng: lng,
    name: business.en,
    nameAr: business.ar,
    foods: foods,
  );
}

/// An offer near the driver: at one of their places, or on a usual drive.
class OfferMatch {
  const OfferMatch(this.offer, {this.atPlace, this.way, this.toPlace});

  final Offer offer;

  /// Within [nearPlaceM] of this place.
  final int? atPlace;

  /// On the way to [toPlace].
  final OnTheWay? way;
  final int? toPlace;
}

const nearPlaceM = 300.0;

/// Offers near [places] or on the [paths] of usual drives, keyed by
/// (from, to). Expired offers are dropped. On the way comes first, nearest
/// to the road first.
List<OfferMatch> matchOffers(
  List<Offer> offers, {
  required List<Place> places,
  required Map<(int, int), List<LatLng>> paths,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final out = <OfferMatch>[];
  for (final o in offers) {
    if (o.until != null && o.until!.isBefore(today)) continue;
    OfferMatch? best;
    for (final MapEntry(key: (_, to), value: path) in paths.entries) {
      final w = onTheWay(path, [o.asPoi]).firstOrNull;
      if (w != null && (best?.way == null || w.offM < best!.way!.offM)) {
        best = OfferMatch(o, way: w, toPlace: to);
      }
    }
    if (best == null) {
      for (final p in places) {
        if (distanceM(p.lat, p.lng, o.lat, o.lng) <= nearPlaceM) {
          best = OfferMatch(o, atPlace: p.id);
          break;
        }
      }
    }
    if (best != null) out.add(best);
  }
  out.sort((a, b) {
    if ((a.way == null) != (b.way == null)) return a.way == null ? 1 : -1;
    return (a.way?.offM ?? 0).compareTo(b.way?.offM ?? 0);
  });
  return out;
}
