// Which roads a question or the offers look along (lib/stops/roads.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/ask/answer.dart';
import 'package:sawai/ask/question.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/home/other_stop.dart';
import 'package:sawai/l10n/bi.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/stops/offers.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/roads.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/store.dart';

const home = 1, campus = 2, grill = 3, pizzeria = 4, sushi = 5, gym = 6;

DateTime at(int day, int hour, [int minute = 0]) => DateTime(2027, 1, day, hour, minute);

TripRecord trip(int from, int to, DateTime start, int minutes) => TripRecord(
  fromPlace: from,
  toPlace: to,
  start: start,
  end: start.add(Duration(minutes: minutes)),
);

/// Campus to home on four Mondays, always with a meal on the way, at another
/// place each time but one.
LearnData meals({int stay = 30}) {
  final trips = <TripRecord>[], visits = <Visit>[];
  for (final (i, place) in [grill, pizzeria, sushi, grill].indexed) {
    final leave = at(4 + 7 * i, 13);
    final first = trip(campus, place, leave, 15);
    final on = first.end.add(Duration(minutes: stay));
    trips.addAll([first, trip(place, home, on, 20)]);
    visits.add(Visit(placeId: place, arrive: first.end, leave: on, byCar: true));
  }
  return LearnData(
    places: [
      for (final id in [home, campus, grill, pizzeria, sushi, gym])
        Place(id: id, lat: 34 + id / 100, lng: 35.5),
    ],
    visits: visits,
    trips: trips,
    daysRecorded: 28,
    nearShops: {
      for (final id in [grill, pizzeria, sushi]) id: [Category.food],
    },
  );
}

Learned learnedFrom(LearnData d) {
  final l = Learned.from(d, at(26, 12));
  return Learned(
    places: d.places,
    kinds: const {home: PlaceKind.home, campus: PlaceKind.campus},
    routines: l.routines,
    shopRoutines: l.shopRoutines,
    daysRecorded: d.daysRecorded,
  );
}

void main() {
  test('always a meal on the way home: the road home is still one to look along', () {
    final data = meals();
    final learned = learnedFrom(data);
    // At a place: home and campus, whatever was driven.
    expect(roadsFor(learned, data.trips, here: campus), contains((campus, home)));
    // On the Offers screen there is no "here": the habit says it.
    expect(learned.routines.where((r) => r.place == home), isEmpty, reason: 'never the same drive');
    expect(roadsFor(learned, data.trips), contains((campus, home)));
  });

  test('the usual drives, those made from here, and the place asked about', () {
    final data = LearnData(
      places: meals().places,
      visits: const [],
      trips: [
        for (final d in [4, 11, 18]) trip(home, campus, at(d, 8), 30),
        trip(home, gym, at(5, 18), 10),
      ],
      daysRecorded: 28,
    );
    final learned = learnedFrom(data);
    expect(roadsFor(learned, data.trips), {(home, campus)});
    expect(roadsFor(learned, data.trips, here: home), {(home, campus), (home, gym)});
    expect(roadsFor(learned, data.trips, here: gym, to: grill), {
      (home, campus),
      (gym, grill),
      (gym, home),
      (gym, campus),
    });
  });

  test('times for a drive that never happened without a stop', () {
    final data = meals();
    final joined = joinedTrips(data.trips, campus, home);
    expect(joined, hasLength(4));
    expect(joined.first.start, at(4, 13));
    expect(joined.first.end.difference(joined.first.start), const Duration(minutes: 35));
    expect(joinedTrips(data.trips, home, campus), isEmpty);

    final now = at(27, 13);
    final parked = LearnData(
      places: data.places,
      visits: [
        ...data.visits,
        Visit(placeId: campus, arrive: at(27, 8), byCar: true),
      ],
      trips: data.trips,
      daysRecorded: 30,
      nearShops: data.nearShops,
    );
    final learned = learnedFrom(parked);
    const road = {
      (campus, home): [LatLng(34.02, 35.5), LatLng(34.01, 35.5)],
    };
    final homeView = homeNow(
      now: now,
      running: true,
      data: parked,
      learned: learned,
      estimates: const [],
      homeBy: null,
      past: const [],
      departure: null,
    );
    Answer ask(Question q) => answer(
      q,
      AskContext(
        now: now,
        learned: learned,
        data: parked,
        home: homeView,
        pois: const {
          Category.food: [
            Poi(id: 1, category: Category.food, lat: 34.015, lng: 35.5, name: 'Grill'),
          ],
        },
        paths: road,
      ),
    );
    expect(ask(const Question(Ask.onTime, by: 14 * 60)).text.en, contains('around 1:35 PM'));
    // With 10 minutes to be safe and 20 for the meal: home by 2:05, so not by 2.
    // However it was understood: a time in the question asks for a yes or no.
    const find = Question(Ask.findStop, category: Category.food, by: 14 * 60 + 30);
    expect(ask(find).text.en, allOf(startsWith('Yes'), contains('2:05 PM')));
    expect(
      ask(const Question(Ask.findStop, category: Category.food)).text.en,
      isNot(startsWith('Yes')),
    );
    final meal = ask(const Question(Ask.canStop, category: Category.food, by: 14 * 60 + 30));
    expect(meal.text.en, contains('2:05 PM'));
    expect(
      ask(const Question(Ask.canStop, category: Category.food, by: 14 * 60)).text.en,
      isNot(contains('2:05 PM')),
    );

    // The offer at the place a suggestion names shows on Home too.
    const grillPoi = Poi(id: 1, category: Category.food, lat: 34.015, lng: 35.5, name: 'Grill');
    final other = otherStop(
      active: SuggestionRecord(
        id: 1,
        at: campus,
        stop: anyShop(Category.food),
        dest: home,
        departAt: now,
        arriveAt: at(27, 14, 5),
        promised: at(27, 14, 30),
        madeAt: now,
        dwell: const Duration(minutes: 30),
        weekdays: const {DateTime.monday},
        shop: const ShopStop(grillPoi, alongM: 500),
      ),
      home: homeView,
      data: parked,
      learned: learned,
      estimates: const [],
      pois: const {
        Category.food: [grillPoi],
      },
      paths: road,
      offers: const [
        Offer(
          id: 'o',
          business: Bi('Grill', 'غريل'),
          headline: Bi('Lunch', 'غداء'),
          category: Category.food,
          lat: 34.015,
          lng: 35.5,
          verified: true,
          price: 4,
        ),
      ],
      now: now,
    );
    expect(other?.same, isTrue);
    expect(other?.choice.price, 4);
  });

  test('a road is joined at a meal of up to 90 minutes, not at a longer stay', () {
    final long = latestWay(meals(stay: 80).trips, campus, home);
    expect(long?.start, at(25, 13));
    expect(long?.end, at(25, 13).add(const Duration(minutes: 15 + 80 + 20)));
    expect(latestWay(meals(stay: 100).trips, campus, home), isNull);
  });
}
