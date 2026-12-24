import '../drive/route_time.dart';
import '../learn/shop_habits.dart';
import '../stops/rank.dart';
import '../trips/geo.dart';
import '../trips/store.dart';
import 'record.dart';

/// A stop the driver said yes to and hasn't made yet.
class AddedStop {
  const AddedStop(this.suggestion, this.at);

  final SuggestionRecord suggestion;

  /// Where it is.
  final LatLng at;
}

/// The stop still ahead at [now], from the last suggestions ([past], newest
/// first). Null once they were there, or at another shop of the same kind, or
/// at the end of the drive, or when the promised time has passed.
AddedStop? addedStop(DateTime now, List<SuggestionRecord> past, LearnData data) {
  final s = past.where((s) => s.response == SuggestionResponse.add).firstOrNull;
  if (s == null || !now.isBefore(s.promised)) return null;
  final places = {for (final p in data.places) p.id: p};
  final shop = s.shop?.poi, place = places[s.stop];
  final at = shop != null
      ? LatLng(shop.lat, shop.lng)
      : place != null
      ? LatLng(place.lat, place.lng)
      : null;
  if (at == null) return null;
  final kind = kindOfShop(s.stop), kinds = data.shops;
  for (final v in data.visits) {
    if (!v.arrive.isAfter(s.madeAt)) continue;
    if (v.placeId == s.stop || v.placeId == s.dest) return null;
    if (kind == null) continue;
    final p = places[v.placeId];
    if (kinds[v.placeId] == kind) return null;
    if (p != null && distanceM(p.lat, p.lng, at.lat, at.lng) <= atShopM) return null;
  }
  return AddedStop(s, at);
}
