// On the road: when somebody counts as driving, so that the app waits, and
// how long a stop the driver added stays ahead of them.

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/home/driving.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/suggest/added.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/store.dart';

import 'support/sim.dart' hide home;
import 'support/sim.dart' as sim;

void main() {
  final nine = DateTime(2026, 12, 14, 9);
  const min = Duration(minutes: 1);

  group('driving', () {
    final trip = drive(campus, sim.home, nine);
    bool at(List<Fix> fixes) => isDriving(fixes, fixes.last.time);

    test('from the first minute to the last', () {
      for (var i = 6; i < trip.length; i += 20) {
        expect(at(trip.sublist(0, i)), isTrue, reason: 'after $i locations');
      }
    });

    test('nothing recorded, or only just moving off: not yet', () {
      expect(isDriving(const [], nine), isFalse);
      expect(at(drive(campus, sim.home, nine, speed: 3).take(20).toList()), isFalse);
    });

    test('walking isn’t driving, however far', () {
      expect(at(drive(campus, (33.8456, 35.5408), nine, speed: 1.5)), isFalse);
    });

    test('a phone that doesn’t report its speed', () {
      final quiet = [
        for (final f in trip.take(30))
          Fix(time: f.time, lat: f.lat, lng: f.lng, accuracy: f.accuracy),
      ];
      expect(at(quiet), isTrue);
    });

    test('one jump of the location isn’t driving', () {
      // Parked, and one location 200 m off.
      final parked = [
        for (final f in still(campus, nine, min * 6))
          Fix(time: f.time, lat: f.lat, lng: f.lng, accuracy: f.accuracy),
      ];
      parked[4] = Fix(time: parked[4].time, lat: campus.$1 + 0.002, lng: campus.$2, accuracy: 40);
      expect(at(parked), isFalse);
    });

    test('a red light doesn’t end it, parking does', () {
      final road = trip.take(60).toList();
      final here = (road.last.lat, road.last.lng);
      List<Fix> standing(Duration d) => [
        ...road,
        ...still(here, road.last.time.add(const Duration(seconds: 10)), d, every: 10),
      ];
      expect(at(standing(const Duration(seconds: 90))), isTrue);
      expect(at(standing(min * 3)), isFalse);
      // And on again after the jam.
      final jam = standing(min * 3);
      expect(at([...jam, ...drive(here, sim.home, jam.last.time).take(4)]), isTrue);
    });

    test('a tunnel doesn’t end it, a quarter of an hour of nothing does', () {
      final road = trip.take(60).toList();
      expect(isDriving(road, road.last.time.add(min * 5)), isTrue);
      expect(isDriving(road, road.last.time.add(min * 20)), isFalse);
    });
  });

  group('a stop the driver added', () {
    final made = DateTime(2026, 12, 18, 15, 10);
    SuggestionRecord s({
      int stop = 3,
      SuggestionResponse? response = SuggestionResponse.add,
      ShopStop? shop,
    }) => SuggestionRecord(
      id: 7,
      madeAt: made,
      at: 2,
      stop: stop,
      dest: 1,
      departAt: DateTime(2026, 12, 18, 15, 35),
      arriveAt: DateTime(2026, 12, 18, 17, 1),
      promised: DateTime(2026, 12, 18, 17, 10),
      dwell: const Duration(minutes: 8),
      weekdays: const {DateTime.friday},
      response: response,
      shop: shop,
    );
    const stories = ShopStop(
      Poi(id: 5, category: Category.cafe, lat: 33.9, lng: 35.57, name: 'Stories'),
      alongM: 8000,
    );
    final places = [
      Place(id: 1, lat: sim.home.$1, lng: sim.home.$2, visits: 9),
      Place(id: 2, lat: campus.$1, lng: campus.$2, visits: 9),
      Place(id: 3, lat: pharmacy.$1, lng: pharmacy.$2, visits: 4),
      Place(id: 4, lat: 33.9003, lng: 35.5702, visits: 1),
      Place(id: 5, lat: 33.95, lng: 35.60, visits: 1),
    ];
    AddedStop? at(int h, int m, SuggestionRecord s, {List<Visit> visits = const []}) => addedStop(
      DateTime(2026, 12, 18, h, m),
      [s],
      LearnData(
        places: places,
        visits: [
          Visit(placeId: 3, arrive: made.subtract(const Duration(days: 7))),
          ...visits,
        ],
        trips: const [],
        daysRecorded: 20,
        nearShops: const {
          5: [Category.cafe],
        },
      ),
    );
    Visit visit(int place, int h, int m) =>
        Visit(placeId: place, arrive: DateTime(2026, 12, 18, h, m));

    test('is ahead until the promised time', () {
      final a = at(15, 20, s())!;
      expect((a.at.lat, a.at.lng), pharmacy);
      expect(at(17, 0, s()), isNotNull);
      expect(at(17, 11, s()), isNull);
    });

    test('only if they said yes', () {
      for (final r in [null, SuggestionResponse.straight, SuggestionResponse.never]) {
        expect(at(15, 20, s(response: r)), isNull, reason: '$r');
      }
    });

    test('not once they have been there, or are home', () {
      expect(at(16, 30, s(), visits: [visit(3, 16, 5)]), isNull);
      expect(at(16, 30, s(), visits: [visit(1, 16, 20)]), isNull);
      expect(at(16, 30, s(), visits: [visit(4, 16, 5)]), isNotNull, reason: 'somewhere else');
    });

    test('a named shop: at the shop, or another of its kind', () {
      final cafe = s(stop: anyShop(Category.cafe), shop: stories);
      final a = at(15, 20, cafe)!;
      expect((a.at.lat, a.at.lng), (33.9, 35.57));
      expect(at(16, 30, cafe, visits: [visit(4, 16, 5)]), isNull, reason: '40 m from it');
      expect(at(16, 30, cafe, visits: [visit(5, 16, 5)]), isNull, reason: 'another café');
      expect(at(16, 30, cafe, visits: [visit(3, 16, 5)]), isNotNull);
    });

    test('a place that was removed since can’t be shown', () {
      expect(at(15, 20, s(stop: 99)), isNull);
    });
  });
}
