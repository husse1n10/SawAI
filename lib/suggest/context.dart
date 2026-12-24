import '../drive/compare.dart';
import '../learn/learned.dart';
import '../learn/shop_habits.dart';
import '../stops/poi.dart';
import '../trips/store.dart';
import 'engine.dart';
import 'kinds.dart';
import 'leaving.dart';
import 'need.dart';
import 'record.dart';

/// What SawAI would do now, worked out the same way by the recording service
/// (which speaks) and by Home (which explains why it doesn't): habits at one
/// place, then habits of stopping at a kind of shop.
Decision decideNow({
  required int at,
  required DateTime now,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required int? homeBy,
  required List<SuggestionRecord> past,
  bool leaving = false,
}) => decideBoth(
  suggestInputFor(
    at: at,
    now: now,
    data: data,
    learned: learned,
    estimates: estimates,
    homeBy: homeBy,
    past: past,
    leaving: leaving,
  ),
  shopRoutines: learned.shopRoutines,
  shops: data.shops,
  kindsOff: data.kindsOff,
);

/// The input to [decide] for habits at one place. [past]: the suggestions of
/// the last [needLookback], today's included. [leaving]: the driver just
/// opened a map.
SuggestInput suggestInputFor({
  required int at,
  required DateTime now,
  required LearnData data,
  required Learned learned,
  required List<Estimate> estimates,
  required int? homeBy,
  required List<SuggestionRecord> past,
  bool leaving = false,
}) {
  final shops = data.shops;
  return SuggestInput(
    at: at,
    now: now,
    routines: learned.routines,
    kinds: learned.kinds,
    trips: data.trips,
    visits: data.visits,
    estimates: estimates,
    comparison: DriveComparison.from(data.trips, estimates),
    schedule: data.schedule,
    homeBy: homeBy,
    turnedOff: {
      for (final p in data.places)
        if (p.noSuggest) p.id,
      // "Don't suggest cafés" is about each of them too.
      for (final MapEntry(key: place, value: kind) in shops.entries)
        if (data.kindsOff.contains(anyShop(kind))) place,
    },
    suggestedToday: withKinds(_suggestedToday(past, now, shops, leaving: leaving), shops),
    past: past,
    leaving: leaving,
  );
}

/// The stops not to suggest again today.
Set<int> _suggestedToday(
  List<SuggestionRecord> past,
  DateTime now,
  Map<int, Category> shops, {
  required bool leaving,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final made = [
    for (final s in past)
      if (!s.madeAt.isBefore(today)) s,
  ];
  // A shop and its kind on one day are the same suggestion twice.
  int stopOf(SuggestionRecord s) {
    final kind = shops[s.stop];
    if (kind == null) return s.stop;
    return made.any((o) => o.stop == anyShop(kind)) ? anyShop(kind) : s.stop;
  }

  final byStop = <int, List<SuggestionRecord>>{};
  for (final s in made) {
    (byStop[stopOf(s)] ??= []).add(s);
  }
  return {
    for (final MapEntry(key: stop, value: made) in byStop.entries)
      if (!(leaving && mayRepeat(made, now))) stop,
  };
}
