// Needs that aren't tied to one place: "a café, weekdays around 7:45",
// whichever café it is (docs/kind-needs.md).

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/answer.dart';
import 'package:sawai/ask/question.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/l10n/bi.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/pick.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/suggest/context.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/suggest/replay.dart';
import 'package:sawai/trips/store.dart';

const home = 1, campus = 2;
const cafeA = 11, cafeB = 12, cafeC = 13, pharmacy = 21, friend = 31;
const shops = {
  cafeA: Category.cafe,
  cafeB: Category.cafe,
  cafeC: Category.cafe,
  pharmacy: Category.pharmacy,
};
final cafe = anyShop(Category.cafe);

/// A Monday.
final monday = DateTime(2027, 1, 4);

/// The day [n] days after the first Monday, at [hour]:[minute].
DateTime at(int n, int hour, [int minute = 0]) =>
    DateTime(monday.year, monday.month, monday.day + n, hour, minute);

/// Workdays from home at 7:40 to campus, 40 minutes, and back at 16:00.
/// [stopOn]: where they stop on the way there on each workday, or null.
LearnData month(
  int? Function(int day) stopOn, {
  int days = 25,
  int stay = 8,
  Map<int, Category> shops = shops,
  Map<int, List<Category>>? near,
  Set<int> kindsOff = const {},
  Set<int> placesOff = const {},
}) {
  final visits = <Visit>[], trips = <TripRecord>[];
  var place = home, arrived = at(-1, 18);
  var byCar = false;
  void go(int to, DateTime leave, int minutes) {
    visits.add(Visit(placeId: place, arrive: arrived, leave: leave, byCar: byCar));
    final end = leave.add(Duration(minutes: minutes));
    trips.add(TripRecord(fromPlace: place, toPlace: to, start: leave, end: end));
    (place, arrived, byCar) = (to, end, true);
  }

  for (var d = 0; d < days; d++) {
    if (at(d, 0).weekday > DateTime.friday) continue;
    final stop = stopOn(d);
    if (stop == null) {
      go(campus, at(d, 7, 40), 40);
    } else {
      go(stop, at(d, 7, 40), 15);
      go(campus, at(d, 7, 55 + stay), 27);
    }
    go(home, at(d, 16), 40);
  }
  visits.add(Visit(placeId: place, arrive: arrived, byCar: byCar));
  return LearnData(
    places: [
      for (final id in {home, campus, ...shops.keys, ...?near?.keys, friend})
        Place(id: id, lat: 33.8, lng: 35.5, noSuggest: placesOff.contains(id)),
    ],
    visits: visits,
    trips: trips,
    daysRecorded: days,
    nearShops: near ?? only(shops),
    kindsOff: kindsOff,
  );
}

/// Every place with one kind of shop near it.
Map<int, List<Category>> only(Map<int, Category> shops) => {
  for (final MapEntry(:key, :value) in shops.entries) key: [value],
};

int? rotating(int d) => [cafeA, cafeB, cafeC][d % 3];

Decision said(
  LearnData d,
  DateTime now, {
  List<SuggestionRecord> past = const [],
  int? homeBy,
  bool leaving = false,
}) => decideNow(
  at: home,
  now: now,
  data: d,
  learned: Learned.from(d, now),
  estimates: const [],
  homeBy: homeBy,
  past: past,
  leaving: leaving,
);

SuggestionRecord made(DateTime t, {required int stop, int id = 1, SuggestionResponse? response}) =>
    SuggestionRecord(
      id: id,
      madeAt: t,
      at: home,
      stop: stop,
      dest: campus,
      departAt: t,
      arriveAt: t,
      promised: t,
      dwell: const Duration(minutes: 8),
      weekdays: const {1, 2, 3, 4, 5},
      response: response,
    );

/// The Friday after four weeks of drives, a few minutes before leaving.
final friday = at(25, 7, 30);

void main() {
  group('which kind of shop a place is', () {
    const shop = Poi(id: 5, category: Category.cafe, lat: 33.8, lng: 35.5);
    const other = Poi(id: 6, category: Category.pharmacy, lat: 33.8, lng: 35.5005);

    test('the nearest shop within 100 m', () {
      expect(
        shopKinds(
          kindsNear(
            [
              Place(id: 1, lat: 33.8001, lng: 35.5), // 11 m from the café
              Place(id: 2, lat: 33.8, lng: 35.5006), // 9 m from the pharmacy
              Place(id: 3, lat: 33.8012, lng: 35.5), // 133 m away
            ],
            [shop, other],
          ),
          const [],
        ),
        {1: Category.cafe, 2: Category.pharmacy},
      );
    });

    test('several kinds close by: the one they stop at elsewhere', () {
      const second = Poi(id: 7, category: Category.cafe, lat: 33.9, lng: 35.5);
      final between = Place(id: 1, lat: 33.8, lng: 35.5004); // the pharmacy is nearer
      final atSecond = Place(id: 2, lat: 33.9, lng: 35.5);
      final all = [shop, other, second];
      Visit stop(int place, {int minutes = 8, bool byCar = true}) =>
          Visit(placeId: place, arrive: at(0, 8), leave: at(0, 8, minutes), byCar: byCar);
      Category? kind(List<Visit> visits) =>
          shopKinds(kindsNear([between, atSecond], all), visits)[1];

      expect(kind([stop(1), stop(2)]), Category.cafe);
      // Nothing else to go by: the nearest.
      expect(kind([stop(1)]), Category.pharmacy);
      // How often doesn't matter, only at how many places.
      expect(kind([for (var i = 0; i < 9; i++) stop(1)]), Category.pharmacy);
      // Living or walking next to a café says nothing about stopping at one.
      expect(kind([stop(1), stop(2, minutes: 300)]), Category.pharmacy);
      expect(kind([stop(1), stop(2, byCar: false)]), Category.pharmacy);
    });

    test('an hour at a table is a meal, not a coffee', () {
      final place = Place(id: 1, lat: 33.8, lng: 35.5);
      const food = Poi(id: 8, category: Category.food, lat: 33.8003, lng: 35.5);
      Visit stop(int minutes) =>
          Visit(placeId: 1, arrive: at(0, 13), leave: at(0, 13, minutes), byCar: true);
      Category? kind(int minutes) =>
          shopKinds(kindsNear([place], [shop, food]), [stop(minutes)])[1];
      expect(kind(10), Category.cafe, reason: 'could be either: the nearest');
      expect(kind(60), Category.food);
      final byKind = asShopKinds(
        trips: const [],
        visits: [stop(60)],
        shops: const {1: Category.food},
        kinds: const {},
      );
      expect(byKind.visits.single.placeId, anyShop(Category.food));
    });

    test('a kind has its own id, and gives it back', () {
      for (final c in Category.values) {
        expect(anyShop(c), isNegative);
        expect(kindOfShop(anyShop(c)), c);
      }
      expect(kindOfShop(cafeA), isNull);
      expect(kindOfShop(-1 - Category.values.length), isNull);
    });
  });

  group('the habit', () {
    List<Routine> stops(LearnData d) => [
      for (final r in Learned.from(d, friday).shopRoutines)
        if (r.type == RoutineType.stop) r,
    ];

    test('a different café each morning is one habit', () {
      final d = month(rotating);
      final r = stops(d).single;
      expect(r.place, cafe);
      expect(r.nextPlace, campus);
      expect(r.weekdays, {1, 2, 3, 4, 5});
      expect(r.minuteOfDay, 7 * 60 + 55);
      expect(r.typical, const Duration(minutes: 8));
      expect((r.count, r.shops), (19, 3));
    });

    test('always the same café is a habit at that place, not a kind', () {
      final d = month((_) => cafeA);
      expect(stops(d), isEmpty);
      expect(Learned.from(d, friday).shopRoutines, isEmpty);
      expect(
        Learned.from(d, friday).routines.where((r) => r.type == RoutineType.stop).single.place,
        cafeA,
      );
    });

    test('fewer than three days is no habit', () {
      expect(
        stops(
          month(
            (d) => d == 7
                ? cafeA
                : d == 14
                ? cafeB
                : null,
          ),
        ),
        isEmpty,
      );
    });

    test('stops at no shop, or longer than a shop takes, don’t count', () {
      expect(stops(month((_) => friend)), isEmpty);
      expect(stops(month(rotating, stay: 50)), isEmpty);
    });

    test('nothing without the shop lists', () {
      expect(stops(month(rotating, shops: const {})), isEmpty);
    });

    test('home above a pharmacy is still home', () {
      final d = month(rotating, shops: const {...shops, home: Category.pharmacy});
      final l = Learned.from(d, friday);
      expect(l.kindOf(home), PlaceKind.home);
      expect(l.shopRoutines.where((r) => r.type == RoutineType.trip).first.fromPlace, home);
      expect(stops(d).single.place, cafe);
    });

    test('it has a name', () {
      final l = Learned.from(month(rotating), friday);
      expect(l.label(cafe).en, 'Café');
      expect(l.label(cafe).ar, 'مقهى');
    });
  });

  group('the decision', () {
    test('speaks about a café, with a time from such drives', () {
      final s = (said(month(rotating), friday) as Speak).suggestion;
      expect((s.at, s.stop, s.dest), (home, cafe, campus));
      expect(s.departAt, at(25, 7, 40));
      // 15 + 8 + 27 minutes.
      expect(s.arriveAt, at(25, 8, 30));
      expect(s.need, greaterThan(0.6));
    });

    test('a place they always stop at still goes first', () {
      // The pharmacy every day, a café never.
      final s = (said(month((_) => pharmacy), friday) as Speak).suggestion;
      expect(s.stop, pharmacy);
    });

    test('mostly one café: the kind is sure when the place isn’t', () {
      // A on half of the days, B and C on the rest.
      final d = month((d) => d.isEven ? cafeA : (d % 4 == 1 ? cafeB : cafeC));
      final s = (said(d, friday) as Speak).suggestion;
      expect(s.stop, cafe);
    });

    test('some of the time: deferred', () {
      final d = month((d) => d.isEven ? rotating(d) : null);
      expect(said(d, friday), isA<Defer>());
    });

    test('not twice a day, for the kind or for one of its shops', () {
      final d = month(rotating);
      QuietReason why(int stop) =>
          (said(d, friday, past: [made(at(25, 7, 15), stop: stop)]) as Quiet).reason;
      expect(why(cafe), QuietReason.alreadySuggested);
      expect(why(cafeB), QuietReason.alreadySuggested);
      // Another kind doesn't count.
      expect(said(d, friday, past: [made(at(25, 7, 15), stop: pharmacy)]), isA<Speak>());
    });

    test('after a suggestion for a café, not for the café they always go to', () {
      final d = month((_) => cafeA);
      final first = said(d, friday, past: [made(at(25, 7, 15), stop: cafe)]);
      expect((first as Quiet).reason, QuietReason.alreadySuggested);
    });

    test('leaving now: once more, whichever of the two it was', () {
      final d = month(rotating);
      final ranOut = made(at(25, 6, 30), stop: cafe);
      final repeated = made(at(25, 6, 55), stop: cafeA, id: 2);
      expect(said(d, friday, past: [ranOut], leaving: true), isA<Speak>());
      expect(said(d, friday, past: [ranOut, repeated], leaving: true), isA<Quiet>());
    });

    test('already had one today, anywhere', () {
      final d = month(rotating);
      final today = LearnData(
        places: d.places,
        visits: [
          ...d.visits.take(d.visits.length - 1),
          // Friday, early: to a café and back home.
          Visit(placeId: home, arrive: at(24, 16, 40), leave: at(25, 6), byCar: true),
          Visit(placeId: cafeB, arrive: at(25, 6, 10), leave: at(25, 6, 20), byCar: true),
          Visit(placeId: home, arrive: at(25, 6, 30), byCar: true),
        ],
        trips: d.trips.where((t) => t.start.isBefore(at(25, 0))).toList(),
        daysRecorded: 25,
        nearShops: d.nearShops,
      );
      expect((said(today, friday) as Quiet).reason, QuietReason.alreadyStopped);
    });

    test('dismissals count, whichever café was suggested', () {
      final d = month((d) => d % 7 == 3 ? null : rotating(d));
      final before = (said(d, friday) as Speak).suggestion.need!;
      final after = said(
        d,
        friday,
        past: [
          for (var i = 0; i < 6; i++)
            made(
              at(14 + i, 7, 15),
              id: i,
              stop: i.isEven ? cafe : cafeA,
              response: SuggestionResponse.straight,
            ),
        ],
      );
      final need = switch (after) {
        Speak(:final suggestion) || Defer(:final suggestion) => suggestion.need!,
        Quiet() => 0.0,
      };
      expect(need, lessThan(before - 0.1));
    });

    test('“Don’t suggest cafés” is kept', () {
      final d = month(rotating, kindsOff: {cafe});
      expect((said(d, friday) as Quiet).reason, QuietReason.turnedOff);
      // Also for the one café they always go to.
      final one = month((_) => cafeA, kindsOff: {cafe});
      expect((said(one, friday) as Quiet).reason, QuietReason.turnedOff);
    });

    test('turning off one café leaves the others', () {
      final s = (said(month(rotating, placesOff: {cafeA}), friday) as Speak).suggestion;
      expect(s.stop, cafe);
    });

    test('late for class: says so, and keeps quiet', () {
      final d = month(rotating);
      LearnData withClassAt(int minute) => LearnData(
        places: d.places,
        visits: d.visits,
        trips: d.trips,
        daysRecorded: d.daysRecorded,
        nearShops: d.nearShops,
        schedule: Schedule([
          ClassTime(weekday: 5, start: minute, end: minute + 90, since: at(0, 0)),
        ]),
      );
      final late = said(withClassAt(8 * 60 + 25), at(25, 7, 25)) as Quiet;
      expect((late.reason, late.late?.stop), (QuietReason.lateForClass, cafe));
      expect(said(withClassAt(9 * 60), at(25, 7, 30)), isA<Speak>());
    });
  });

  group('Home and Ask', () {
    HomeNow homeAt(LearnData d, DateTime now) => homeNow(
      now: now,
      running: true,
      data: d,
      learned: Learned.from(d, now),
      estimates: const [],
      homeBy: null,
      past: const [],
      departure: null,
    );

    test('the next drive is to a café, whichever one', () {
      final next = homeAt(month(rotating), friday).next!;
      expect(next.to, cafe);
      expect(next.usual, at(25, 7, 40));
      expect(next.leg!.duration, const Duration(minutes: 15));
    });

    test('a usual drive to one place goes first', () {
      expect(homeAt(month((_) => null), friday).next!.to, campus);
      // The same café nearly always: named by its place.
      expect(homeAt(month((d) => d % 7 == 3 ? cafeB : cafeA), friday).next!.to, cafeA);
    });

    test('questions without a place are still about the way home', () {
      final d = month(rotating), learned = Learned.from(d, friday);
      final a = answer(
        const Question(Ask.driveTime),
        AskContext(now: friday, home: homeAt(d, friday), learned: learned, data: d),
      );
      expect(a.text.en, isNot(contains('Café')));
    });

    test('a usual day mentions the café', () {
      final d = month(rotating), learned = Learned.from(d, friday);
      final a = answer(
        const Question(Ask.usual),
        AskContext(now: friday, home: homeAt(d, friday), learned: learned, data: d),
      );
      expect(a.text.en, contains('a café'));
    });
  });

  group('the replay', () {
    test('counts any shop of the kind as the stop', () {
      final d = month(rotating, days: 40);
      final r = replay(d, const []);
      final any = [
        for (final c in r.cases)
          if (c.suggestion.stop == cafe) c,
      ];
      expect(any.length, greaterThan(15));
      expect(any.every((c) => c.stopped && c.keptPromise), isTrue);
    });

    test('what kind of shop a stop was: only from the days before', () {
      // A pharmacy next to a café. For five weeks they rotate between two
      // pharmacies, then between cafés, which makes the first one a café too.
      const both = 41;
      const near = {
        both: [Category.pharmacy, Category.cafe],
        pharmacy: [Category.pharmacy],
        cafeA: [Category.cafe],
        cafeB: [Category.cafe],
        cafeC: [Category.cafe],
      };
      int stop(int d) => d < 35 ? [both, pharmacy][d % 2] : rotating(d)!;
      List<(DateTime, int)> firstWeeks(int days) => [
        for (final c in replay(month(stop, days: days, near: near), const []).cases)
          if (c.madeAt.isBefore(at(33, 0))) (c.madeAt, c.suggestion.stop),
      ];
      expect(month(stop, days: 34, near: near).shops[both], Category.pharmacy);
      expect(month(stop, days: 70, near: near).shops[both], Category.cafe);
      final then = firstWeeks(34);
      expect(then.where((c) => c.$2 == anyShop(Category.pharmacy)).length, greaterThan(5));
      expect(firstWeeks(70), then);
    });

    test('without the lists it is what it was', () {
      final r = replay(month(rotating, days: 40, shops: const {}), const []);
      expect(r.cases.where((c) => kindOfShop(c.suggestion.stop) != null), isEmpty);
    });

    test('one suggestion a day, place or kind', () {
      // Mostly at A, so both the place and the kind are habits.
      final d = month((d) => d % 5 == 2 ? cafeB : cafeA, days: 40);
      final r = replay(d, const []);
      final days = [for (final c in r.cases) c.madeAt.day * 100 + c.madeAt.month];
      expect(days.toSet().length, days.length);
      expect(r.cases, isNotEmpty);
    });
  });

  group('picking the shop', () {
    // A straight road north, about 11 km.
    const path = [LatLng(33.80, 35.5), LatLng(33.85, 35.5), LatLng(33.90, 35.5)];
    Poi shop(int id, double lat, {double off = 0.0002, String? name}) =>
        Poi(id: id, category: Category.cafe, lat: lat, lng: 35.5 + off, name: name);
    final near = shop(1, 33.82, name: 'Near');
    final further = shop(2, 33.86, off: 0.002, name: 'Further');
    final unnamed = shop(3, 33.84, off: 0);

    Suggestion? pick({
      List<Poi>? pois,
      List<Place> places = const [],
      List<Visit> visits = const [],
      List<Offer> offers = const [],
      Leg? direct = const Leg(Duration(minutes: 40), Duration(minutes: 3), DriveSource.history),
      DateTime? goal,
      List<LatLng> road = path,
    }) {
      final s = (said(month(rotating), friday) as Speak).suggestion;
      return pickShop(
        s,
        path: road,
        pois: pois ?? [near, further, unnamed],
        offers: offers,
        places: places,
        kinds: const {},
        visits: visits,
        now: friday,
        direct: direct,
        goal: goal,
      );
    }

    test('the best one on the road, and how far along it is', () {
      final s = pick()!;
      expect(s.shop!.poi.name, 'Near');
      expect(s.shop!.alongM, closeTo(2226, 30));
      expect(s.stop, cafe);
    });

    test('one without a name can’t be pointed out', () {
      expect(pick(pois: [unnamed]), isNull);
    });

    test('an offer there gives it one', () {
      final s = pick(
        pois: [unnamed],
        offers: [
          Offer(
            id: 'o',
            business: const Bi('Corner Café', 'مقهى الزاوية'),
            headline: const Bi.same('-10%'),
            lat: unnamed.lat,
            lng: unnamed.lng,
            category: Category.cafe,
            eligibility: Eligibility.everyone,
            verified: true,
          ),
        ],
      )!;
      expect((s.shop!.poi.name, s.shop!.poi.nameAr), ('Corner Café', 'مقهى الزاوية'));
      expect(s.shop!.poi.id, unnamed.id);
    });

    test('not one they asked not to hear about', () {
      final off = Place(id: 40, lat: near.lat, lng: near.lng, noSuggest: true);
      expect(pick(places: [off])!.shop!.poi.name, 'Further');
      expect(pick(places: [off], pois: [near]), isNull);
    });

    test('the one they like, though it is further off the road', () {
      final place = Place(id: 41, lat: further.lat, lng: further.lng);
      final s = pick(
        places: [place],
        visits: [
          for (var i = 1; i < 9; i++)
            Visit(placeId: 41, arrive: at(25 - i, 8), leave: at(25 - i, 8, 8), byCar: true),
        ],
      )!;
      expect(s.shop!.poi.name, 'Further');
    });

    test('the later of the two times is promised', () {
      final usual = (said(month(rotating), friday) as Speak).suggestion.promised;
      expect(pick()!.promised, usual, reason: 'drives with a stop take longer than this one');
      final slow = pick(
        direct: const Leg(Duration(minutes: 70), Duration(minutes: 5), DriveSource.history),
      )!;
      // 7:40 + 70 + 5, and ten minutes at a café.
      expect(slow.promised, at(25, 9, 10));
      expect(pick(direct: null)!.promised, usual);
    });

    test('nothing when none of them makes the goal', () {
      expect(pick(goal: at(25, 8, 30)), isNull);
      expect(pick(goal: at(25, 9)), isNotNull);
    });

    test('nothing without a road or a shop on it', () {
      expect(pick(road: const []), isNull);
      expect(pick(pois: const []), isNull);
    });
  });
}
