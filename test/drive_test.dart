// Drive times: the two online clients against canned responses, the
// estimate from past drives, and the accuracy comparison.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/google_routes.dart';
import 'package:sawai/drive/history.dart';
import 'package:sawai/drive/osrm.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/suggest/engine.dart';

const hadath = LatLng(33.83664, 35.54081);
const zahle = LatLng(33.84631, 35.90198);

TripRecord drive(int from, int to, DateTime start, int minutes) => TripRecord(
  fromPlace: from,
  toPlace: to,
  start: start,
  end: start.add(Duration(minutes: minutes)),
);

void main() {
  group('OSRM', () {
    test('sends rounded points, longitude first, and reads the route', () async {
      late http.Request sent;
      final client = MockClient((req) async {
        sent = req;
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {'duration': 2399.2, 'distance': 52831.8},
            ],
          }),
          200,
        );
      });
      final r = await OsrmProvider(client).route(hadath, zahle);
      expect(
        sent.url.toString(),
        'https://router.project-osrm.org/route/v1/driving/35.541,33.837;35.902,33.846?overview=false',
      );
      expect(sent.headers['User-Agent'], startsWith('SawAI/'));
      expect(r!.duration, const Duration(milliseconds: 2399200));
      expect(r.distanceM, 52831.8);
    });

    test('no route is null, a server error throws', () async {
      final none = MockClient((_) async => http.Response('{"code":"NoRoute"}', 400));
      expect(await OsrmProvider(none).route(hadath, zahle), isNull);
      final down = MockClient((_) async => http.Response('<html>busy</html>', 503));
      expect(OsrmProvider(down).route(hadath, zahle), throwsA(isA<RouteError>()));
    });
  });

  group('Google Routes', () {
    test('posts the field mask, key and traffic setting, and reads "123s"', () async {
      final sent = <http.Request>[];
      final client = MockClient((req) async {
        sent.add(req);
        return http.Response(
          jsonEncode({
            'routes': [
              {'duration': '3605s', 'distanceMeters': 52790},
            ],
          }),
          200,
        );
      });
      final plain = await GoogleRoutesProvider(client, 'k', traffic: false).route(hadath, zahle);
      final live = await GoogleRoutesProvider(client, 'k', traffic: true).route(hadath, zahle);

      expect(sent.first.method, 'POST');
      expect(
        sent.first.url.toString(),
        'https://routes.googleapis.com/directions/v2:computeRoutes',
      );
      expect(sent.first.headers['X-Goog-Api-Key'], 'k');
      expect(sent.first.headers['X-Goog-FieldMask'], 'routes.duration,routes.distanceMeters');
      final body = jsonDecode(sent.first.body) as Map;
      expect(body['travelMode'], 'DRIVE');
      expect(body['routingPreference'], 'TRAFFIC_UNAWARE');
      expect(body['origin'], {
        'location': {
          'latLng': {'latitude': 33.837, 'longitude': 35.541},
        },
      });
      expect(body.containsKey('departureTime'), isFalse);
      expect((jsonDecode(sent.last.body) as Map)['routingPreference'], 'TRAFFIC_AWARE');

      expect(plain!.duration, const Duration(hours: 1, seconds: 5));
      expect(plain.distanceM, 52790);
      expect(live!.duration, const Duration(hours: 1, seconds: 5));
      expect(parseGoogleDuration('3.5s'), const Duration(milliseconds: 3500));
    });

    test('an empty answer is no route; an error throws with its message', () async {
      final none = MockClient((_) async => http.Response('{}', 200));
      expect(await GoogleRoutesProvider(none, 'k', traffic: false).route(hadath, zahle), isNull);
      final denied = MockClient(
        (_) async => http.Response('{"error":{"code":403,"message":"API key not valid"}}', 403),
      );
      expect(
        GoogleRoutesProvider(denied, 'k', traffic: false).route(hadath, zahle),
        throwsA(
          isA<RouteError>().having((e) => e.message, 'message', contains('API key not valid')),
        ),
      );
    });

    test('no key, no Google', () {
      final client = MockClient((_) async => http.Response('', 500));
      expect(onlineProviders(client, key: '').map((p) => p.source), [DriveSource.osrm]);
      expect(onlineProviders(client, key: 'k').map((p) => p.source), [
        DriveSource.osrm,
        DriveSource.google,
        DriveSource.googleTraffic,
      ]);
    });
  });

  group('past drives', () {
    // Home (1) → campus (2): weekday mornings take longer than Saturday ones,
    // and the evening drive is shorter.
    final trips = [
      drive(1, 2, DateTime(2026, 12, 7, 7, 50), 72), // Mon
      drive(1, 2, DateTime(2026, 12, 8, 7, 55), 68), // Tue
      drive(1, 2, DateTime(2026, 12, 9, 7, 45), 75), // Wed
      drive(1, 2, DateTime(2026, 12, 12, 8, 10), 55), // Sat
      drive(1, 2, DateTime(2026, 12, 10, 20, 0), 50), // Thu evening
      drive(2, 1, DateTime(2026, 12, 7, 16, 5), 80),
      drive(1, 3, DateTime(2026, 12, 11, 8, 0), 20), // Fri, to the pharmacy
    ];

    test('prefers the same time on the same kind of day', () {
      final weekday = historyTime(trips, 1, 2, DateTime(2026, 12, 14, 7, 50))!;
      expect(weekday.duration, const Duration(minutes: 72));
      expect(weekday.samples, 3);
      expect(weekday.sameTime, isTrue);

      final saturday = historyTime(trips, 1, 2, DateTime(2026, 12, 19, 8, 0))!;
      expect(saturday.duration, const Duration(minutes: 55));
      expect(saturday.samples, 1);

      // Noon: nothing near that time, so every drive of the pair.
      final noon = historyTime(trips, 1, 2, DateTime(2026, 12, 14, 12, 0))!;
      expect(noon.sameTime, isFalse);
      expect(noon.samples, 5);
    });

    test('two matching drives when asked for: the closest match with that many', () {
      HistoryTime at(DateTime t) => historyTime(trips, 1, 2, t, minSamples: 2)!;
      expect(at(DateTime(2026, 12, 14, 7, 50)).samples, 3, reason: 'enough on weekdays');
      // One Saturday drive isn't: any day at that time, then.
      final saturday = at(DateTime(2026, 12, 19, 8, 0));
      expect(saturday.samples, greaterThanOrEqualTo(4));
      expect(saturday.sameTime, isTrue);
    });

    test('a first drive at a new hour doesn’t make the drive time unknown', () {
      final all = [...trips, drive(1, 2, DateTime(2026, 12, 14, 13, 0), 65)];
      Leg? leg(List<TripRecord> t) => legTime(
        1,
        2,
        DateTime(2026, 12, 15, 13, 0),
        trips: t,
        estimates: const [],
        comparison: DriveComparison.from(t, const []),
      );
      expect(leg(trips), isNotNull);
      expect(leg(all), isNotNull);
      expect(leg([trips.first]), isNull, reason: 'one drive in all is still not enough');
    });

    test('only drives that ended before', () {
      expect(historyTime(trips, 1, 2, DateTime(2026, 12, 7, 7, 50)), isNull);
      expect(historyTime(trips, 2, 3, DateTime(2026, 12, 20)), isNull);
    });

    test('likely destinations: this time of day first, then the most driven', () {
      expect(likelyDestinations(trips, 1, DateTime(2026, 12, 14, 7, 50)), [2, 3]);
      expect(likelyDestinations(trips, 1, DateTime(2026, 12, 14, 7, 50), max: 1), [2]);
      expect(likelyDestinations(trips, 2, DateTime(2026, 12, 14, 16, 0)), [1]);
      expect(likelyDestinations(trips, 9, DateTime(2026, 12, 14, 16, 0)), isEmpty);
    });
  });

  group('comparison', () {
    test('matches each drive with the estimates made for it', () {
      final trips = [
        drive(1, 2, DateTime(2026, 12, 7, 7, 50), 70),
        drive(1, 2, DateTime(2026, 12, 8, 7, 50), 76),
        drive(1, 2, DateTime(2026, 12, 9, 7, 50), 64),
        drive(1, 1, DateTime(2026, 12, 9, 12, 0), 10), // a loop: not compared
      ];
      Estimate est(DriveSource s, DateTime at, int minutes) => Estimate(
        source: s,
        fromPlace: 1,
        toPlace: 2,
        askedAt: at,
        duration: Duration(minutes: minutes),
      );
      final c = DriveComparison.from(trips, [
        est(DriveSource.osrm, DateTime(2026, 12, 1), 45), // replaced by the later one
        est(DriveSource.osrm, DateTime(2026, 12, 7, 9), 40),
        est(DriveSource.googleTraffic, DateTime(2026, 12, 8, 7, 51), 74),
        est(DriveSource.googleTraffic, DateTime(2026, 12, 9, 9, 0), 99), // too late
      ]);

      expect(c.drives, hasLength(3));
      expect(c.drives.first.trip.start.day, 9, reason: 'newest first');

      // History: none for the first drive, then the median of those before.
      final h = c.accuracy[DriveSource.history]!;
      expect(h.drives, 2);
      // Tue: 70 vs 76 → −6. Wed: median(70, 76) = 73 vs 64 → +9.
      expect(h.typicalError, const Duration(minutes: 7, seconds: 30));
      expect(h.bias, const Duration(minutes: 1, seconds: 30));

      final o = c.accuracy[DriveSource.osrm]!;
      expect(o.drives, 3);
      expect(o.typicalError, const Duration(minutes: 30)); // 30, 36, 24
      expect(o.bias, const Duration(minutes: -30));

      final live = c.accuracy[DriveSource.googleTraffic]!;
      expect(live.drives, 1);
      expect(live.bias, const Duration(minutes: -2));
      expect(c.accuracy.containsKey(DriveSource.google), isFalse);
    });
  });
}
