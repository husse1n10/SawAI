// Which shop on the way comes first: what is feasible, the extra time, the
// shop the driver usually stops at, and verified offers.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/l10n/bi.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/prefs.dart';
import 'package:sawai/stops/rank.dart';

/// A straight road east, about 18.5 km. 0.001° of latitude is 111 m off it.
const road = [LatLng(33.8, 35.5), LatLng(33.8, 35.6), LatLng(33.8, 35.7)];
final now = DateTime(2027, 2, 1, 16);

Poi shop(
  int id,
  double lng, {
  double off = 0.0005,
  Category kind = Category.pharmacy,
  String? name,
}) => Poi(id: id, category: kind, lat: 33.8 + off, lng: lng, name: name);

Offer offer(
  Poi at, {
  String? name,
  bool verified = true,
  bool sample = false,
  bool students = false,
  DateTime? until,
  Category kind = Category.pharmacy,
  double? price,
}) => Offer(
  id: 'o${at.id}',
  business: Bi.same(name ?? at.name ?? 'Shop'),
  headline: const Bi.same('10% off'),
  lat: at.lat,
  lng: at.lng,
  category: kind,
  eligibility: students ? Eligibility.students : Eligibility.everyone,
  verified: verified,
  sample: sample,
  until: until,
  price: price,
);

/// The place the phone made where the driver parks for [p].
Place placeAt(int id, Poi p, {bool noSuggest = false}) =>
    Place(id: id, lat: p.lat + 0.0003, lng: p.lng, noSuggest: noSuggest);

/// [n] stops of [minutes] at [place], one a day, the last one [daysAgo].
List<Visit> stops(int place, int n, {int daysAgo = 1, int minutes = 6}) => [
  for (var i = 0; i < n; i++)
    Visit(
      placeId: place,
      arrive: now.subtract(Duration(days: daysAgo + i)),
      leave: now.subtract(Duration(days: daysAgo + i)).add(Duration(minutes: minutes)),
      byCar: true,
    ),
];

List<StopChoice> rank(
  List<Poi> pois, {
  List<Offer> offers = const [],
  List<Place> places = const [],
  Map<int, PlaceKind> kinds = const {},
  List<Visit> visits = const [],
  StopPrefs prefs = StopPrefs.none,
  double? maxPrice,
  Food? food,
  Category kind = Category.pharmacy,
  bool samples = false,
  LatLng? position,
  DateTime? Function(OnTheWay)? arriveBy,
  DateTime? goal,
}) => rankStops(
  kind,
  path: road,
  position: position,
  pois: pois,
  offers: offers,
  places: places,
  kinds: kinds,
  visits: visits,
  now: now,
  prefs: prefs,
  maxPrice: maxPrice,
  food: food,
  samples: samples,
  arriveBy: arriveBy,
  goal: goal,
);

List<int> ids(List<StopChoice> c) => [for (final x in c) x.poi.id];

void main() {
  final near = shop(1, 35.65), far = shop(2, 35.55, off: 0.0025);

  test('with nothing else to go by, the least extra time comes first', () {
    expect(ids(rank([far, near])), [1, 2]);
  });

  group('budget and food', () {
    const five = StopPrefs(budget: 5);

    test('an offer over the budget doesn’t count, and its shop goes last', () {
      final dear = offer(near, price: 9), fine = offer(near, price: 4);
      expect(offerCounts(dear, now: now, prefs: five), isFalse);
      expect(offerCounts(dear, now: now, prefs: StopPrefs.none), isTrue);
      expect(offerCounts(fine, now: now, prefs: five), isTrue);
      expect(
        offerCounts(offer(near), now: now, prefs: five),
        isTrue,
        reason: 'no price',
      );

      final ranked = rank([near, far], offers: [dear], prefs: five);
      expect(ids(ranked), [2, 1]);
      expect(ranked.last.overBudget, isTrue);
      expect((ranked.last.offer, ranked.last.price), (null, null));
      expect(ids(rank([near, far], offers: [dear])), [1, 2], reason: 'no budget set');
    });

    test('a student price they can’t have says nothing about their budget', () {
      final ranked = rank(
        [near, far],
        offers: [offer(near, price: 9, students: true)],
        prefs: five,
      );
      expect(ids(ranked), [1, 2]);
      expect(ranked.first.overBudget, isFalse);
    });

    test('of two offers at a shop, the cheaper one that fits is shown', () {
      final two = [
        offer(near, price: 9),
        offer(near),
        offer(near, price: 4),
        offer(near, price: 3),
      ];
      expect(rank([near], offers: two, prefs: five).single.price, 3);
      expect(rank([near], offers: two.take(2).toList(), prefs: five).single.overBudget, isFalse);
    });

    test('asked for a price: known ones first, and it replaces the budget', () {
      final offers = [offer(far, price: 8)];
      expect(ids(rank([near, far], offers: offers, maxPrice: 8, prefs: five)), [2, 1]);
      final ranked = rank([near, far], offers: offers, maxPrice: 8);
      expect([for (final c in ranked) c.unmet], [0, 1]);
      expect(rank([near, far], offers: offers, maxPrice: 7).map((c) => c.unmet), [1, 1]);
    });

    test('“Pizza under \$5?”: pizza at an unknown price goes before a cheap burger', () {
      const grill = Poi(
        id: 7,
        category: Category.food,
        lat: 33.8005,
        lng: 35.55,
        foods: {Food.burgers},
      );
      const pizza = Poi(
        id: 8,
        category: Category.food,
        lat: 33.8005,
        lng: 35.65,
        foods: {Food.pizza},
      );
      final ranked = rank(
        [grill, pizza],
        kind: Category.food,
        offers: [offer(grill, price: 4, kind: Category.food)],
        maxPrice: 5,
        food: Food.pizza,
      );
      expect(ids(ranked), [8, 7]);
      expect(ranked.every((c) => c.unmet > 0), isTrue);
    });

    test('food they like is worth three minutes, food they ask for goes first', () {
      Poi place(int id, double lng, {double off = 0.0005, Set<Food> foods = const {}}) =>
          Poi(id: id, category: Category.food, lat: 33.8 + off, lng: lng, foods: foods);
      final close = place(1, 35.65), pizza = place(2, 35.55, off: 0.0025, foods: {Food.pizza});
      final all = [close, pizza];
      List<int> order({StopPrefs prefs = StopPrefs.none, Food? food}) =>
          ids(rank(all, kind: Category.food, prefs: prefs, food: food));
      expect(order(), [1, 2]);
      expect(order(prefs: const StopPrefs(foods: {Food.pizza, Food.asian})), [2, 1]);
      expect(order(prefs: const StopPrefs(foods: {Food.asian})), [1, 2]);
      expect(order(food: Food.pizza), [2, 1]);
      expect(order(food: Food.asian), [1, 2], reason: 'nobody is known to have it');
    });

    test('a meal of an hour is a stop there, an hour next to a pharmacy isn’t', () {
      final food = Poi(id: 7, category: Category.food, lat: far.lat, lng: far.lng);
      final here = [placeAt(10, far)], hour = stops(10, 3, minutes: 60);
      expect(rank([food], kind: Category.food, places: here, visits: hour).single.times, 3);
      expect(rank([far], places: here, visits: hour).single.times, 0);
    });
  });

  test('the shop they usually stop at comes first', () {
    final places = [placeAt(10, far)];
    expect(ids(rank([far, near], places: places, visits: stops(10, 3))), [2, 1]);
    expect(rank([far, near], places: places, visits: stops(10, 3)).first.times, 3);
    // Three stops at another pharmacy, elsewhere: that is the usual one.
    final elsewhere = Poi(id: 9, category: Category.pharmacy, lat: 33.9, lng: 35.5);
    final habits = [...places, placeAt(11, elsewhere)];
    final split = rank(
      [far, near, elsewhere],
      places: habits,
      visits: [...stops(10, 1), ...stops(11, 8)],
    );
    expect(ids(split), [1, 2]);
  });

  test('one visit doesn’t outweigh an offer at another shop, a habit does', () {
    final a = shop(1, 35.55), b = shop(2, 35.65);
    List<int> after(int visits) =>
        ids(rank([a, b], offers: [offer(b)], places: [placeAt(10, a)], visits: stops(10, visits)));
    expect(after(1), [2, 1]);
    expect(after(5), [1, 2]);
  });

  test('old stops fade: the shop used lately wins', () {
    final a = shop(1, 35.55), b = shop(2, 35.65);
    final ranked = rank(
      [a, b],
      places: [placeAt(10, a), placeAt(11, b)],
      visits: [...stops(10, 5, daysAgo: 120), ...stops(11, 3)],
    );
    expect(ids(ranked), [2, 1]);
  });

  test('long stays, home and campus next to a shop are not stops at it', () {
    final places = [placeAt(10, far)];
    int times(List<Visit> v, [Map<int, PlaceKind> kinds = const {}]) =>
        rank([far, near], places: places, visits: v, kinds: kinds).fold(0, (n, c) => n + c.times);
    expect(times(stops(10, 3)), 3);
    expect(times(stops(10, 3, minutes: 180)), 0);
    expect(times(stops(10, 3), {10: PlaceKind.home}), 0);
    expect(times(stops(10, 3), {10: PlaceKind.campus}), 0);
  });

  test('a place between two shops counts for the nearest one only', () {
    final a = shop(1, 35.6), b = shop(2, 35.6008);
    final ranked = rank([a, b], places: [placeAt(10, a)], visits: stops(10, 4));
    expect([for (final c in ranked) (c.poi.id, c.times)], [(1, 4), (2, 0)]);
  });

  test('a verified offer moves a shop up, and says which', () {
    final ranked = rank([near, far], offers: [offer(far)]);
    expect(ids(ranked), [2, 1]);
    expect(ranked.first.offer?.id, 'o2');
    expect(ranked.last.offer, isNull);
  });

  test('an offer the driver can’t use changes nothing', () {
    final yesterday = DateTime(2027, 1, 31), today = DateTime(2027, 2, 1);
    for (final (o, student, why) in [
      (offer(far, verified: false), false, 'not verified'),
      (offer(far, sample: true), false, 'made up'),
      (offer(far, until: yesterday), false, 'over'),
      (offer(far, students: true), false, 'for students'),
    ]) {
      final ranked = rank(
        [near, far],
        offers: [o],
        prefs: StopPrefs(student: student),
      );
      expect(ids(ranked), [1, 2], reason: why);
      expect(ranked.last.offer, isNull, reason: why);
    }
    expect(ids(rank([near, far], offers: [offer(far, until: today)])), [2, 1]);
    expect(
      ids(
        rank(
          [near, far],
          offers: [offer(far, students: true)],
          prefs: const StopPrefs(student: true),
        ),
      ),
      [2, 1],
    );
    expect(ids(rank([near, far], offers: [offer(far, sample: true)], samples: true)), [2, 1]);
  });

  test('an offer belongs to the shop on the map, or adds its own', () {
    final named = shop(2, 35.55, name: 'Nour Pharmacy');
    // The same shop, put 60 m away by hand.
    final moved = Poi(id: 0, category: Category.pharmacy, lat: named.lat, lng: named.lng + 0.0006);
    expect(ids(rank([near, named], offers: [offer(moved, name: 'nour pharmacy ')])), [2, 1]);
    // Another name right there is another shop.
    final other = rank([near, named], offers: [offer(moved, name: 'Cedar Pharmacy')]);
    expect(other, hasLength(3));
    expect(other.first.poi.name, 'Cedar Pharmacy');
    // The map has the shop, but not its name.
    expect(rank([near, far], offers: [offer(far, name: 'Cedar Pharmacy')]), hasLength(2));
    // Not on the map at all, and made up or unverified: it isn't added.
    expect(rank([near], offers: [offer(named, sample: true)]), hasLength(1));
    expect(rank([near], offers: [offer(named, verified: false)]), hasLength(1));
    // Another kind of shop.
    expect(rank([near], offers: [offer(named, kind: Category.cafe)]), hasLength(1));
  });

  test('shops that miss the goal go last, whatever else speaks for them', () {
    DateTime arrive(OnTheWay w) =>
        w.poi.id == 2 ? DateTime(2027, 2, 1, 18, 5) : DateTime(2027, 2, 1, 18);
    final ranked = rank(
      [near, far],
      offers: [offer(far)],
      places: [placeAt(10, far)],
      visits: stops(10, 5),
      arriveBy: arrive,
      goal: DateTime(2027, 2, 1, 18),
    );
    expect([for (final c in ranked) (c.poi.id, c.late)], [(1, false), (2, true)]);
    expect(ranked.first.arriveBy, DateTime(2027, 2, 1, 18));
  });

  test('a place they asked not to hear about goes after the others', () {
    final ranked = rank(
      [near, far],
      places: [placeAt(10, near, noSuggest: true)],
      visits: stops(10, 5),
    );
    expect(ids(ranked), [2, 1]);
    expect(ranked.last.avoided, isTrue);
  });

  test('while driving, only shops still ahead', () {
    final early = shop(1, 35.55), late = shop(2, 35.65);
    expect(ids(rank([early, late], position: const LatLng(33.8003, 35.6))), [2]);
    expect(ids(rank([early, late], position: const LatLng(33.8, 35.51))), [1, 2]);
    expect(offRoadM(road, const LatLng(33.8003, 35.6)), closeTo(33, 2));
    expect(offRoadM(road, const LatLng(33.82, 35.6)), greaterThan(2000));
  });

  test('the same shops in another order give the same ranking', () {
    final many = [for (var i = 0; i < 12; i++) shop(i, 35.52 + i * 0.013, off: 0.0005 * (i % 4))];
    expect(ids(rank(many.reversed.toList())), ids(rank(many)));
  });

  test('the shop a place is at, of any kind', () {
    final cafe = shop(5, 35.6, kind: Category.cafe), chemist = shop(6, 35.61);
    expect(shopAt(placeAt(1, cafe), [chemist, cafe]), same(cafe));
    expect(shopAt(Place(id: 1, lat: 33.85, lng: 35.6), [chemist, cafe]), isNull);
  });
}
