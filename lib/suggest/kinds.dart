import '../learn/routines.dart';
import '../learn/shop_habits.dart';
import '../stops/poi.dart';
import 'engine.dart';

/// [decide], for habits at one place and for habits of stopping at a kind of
/// shop ([shopRoutines], from [findShopRoutines]).
///
/// A place goes first: it says exactly where. The kind is tried, with the same
/// rules, when that doesn't lead to a notification. [i] is the input for
/// places, with [SuggestInput.suggestedToday] from [withKinds]. A suggestion
/// for a kind doesn't name the shop yet (`pickShop`).
Decision decideBoth(
  SuggestInput i, {
  required List<Routine> shopRoutines,
  required Map<int, Category> shops,
  Set<int> kindsOff = const {},
}) {
  final place = decide(i);
  if (shopRoutines.isEmpty || place is Speak) return place;
  if (place is Quiet && place.reason == QuietReason.inClass) return place;

  final byKind = asShopKinds(trips: i.trips, visits: i.visits, shops: shops, kinds: i.kinds);
  final kind = decide(
    SuggestInput(
      at: i.at,
      now: i.now,
      midnight: i.midnight,
      routines: shopRoutines,
      kinds: i.kinds,
      trips: byKind.trips,
      visits: byKind.visits,
      estimates: i.estimates,
      comparison: i.comparison,
      schedule: i.schedule,
      homeBy: i.homeBy,
      turnedOff: kindsOff,
      suggestedToday: i.suggestedToday,
      past: [
        for (final s in i.past)
          if (shops[s.stop] case final shop?) s.about(anyShop(shop)) else s,
      ],
      rule: i.rule,
      settings: i.settings,
      leaving: i.leaving,
    ),
  );
  return switch ((place, kind)) {
    (_, Speak()) => kind,
    (Defer(), _) => place,
    (_, Defer()) => kind,
    // Nothing usual at one place here: the kind may know why not.
    (Quiet(reason: QuietReason.noPlan || QuietReason.noErrand), Quiet(:final reason))
        when reason != QuietReason.noPlan =>
      kind,
    _ => place,
  };
}

/// The stops suggested today, [made], with all they stand for: a shop counts
/// for its kind, and a kind for every shop of it.
Set<int> withKinds(Set<int> made, Map<int, Category> shops) => {
  ...made,
  for (final id in made)
    if (shops[id] case final kind?) anyShop(kind),
  for (final MapEntry(key: place, value: kind) in shops.entries)
    if (made.contains(anyShop(kind))) place,
};
