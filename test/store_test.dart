// The real recording path on an unencrypted desktop SQLite:
// fixes → segmenter → store → places → routines.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sawai/ask/redact.dart';
import 'package:sawai/ask/server.dart';
import 'package:sawai/drive/compare.dart';
import 'package:sawai/drive/estimator.dart';
import 'package:sawai/drive/google_routes.dart';
import 'package:sawai/drive/route_time.dart';
import 'package:sawai/home/now.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/learn/schedule.dart';
import 'package:sawai/learn/shop_habits.dart';
import 'package:sawai/privacy/sent.dart';
import 'package:sawai/stops/corridor.dart';
import 'package:sawai/study/battery.dart';
import 'package:sawai/study/records.dart';
import 'package:sawai/stops/poi.dart';
import 'package:sawai/stops/prefs.dart';
import 'package:sawai/suggest/context.dart';
import 'package:sawai/suggest/engine.dart';
import 'package:sawai/suggest/record.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/sim.dart';

late Directory tmp;

Future<Database> openCurrent(String path) => databaseFactoryFfiNoIsolate.openDatabase(
  path,
  options: OpenDatabaseOptions(
    // Thousands of single inserts; skip the disk sync the phone would do, and
    // the journal file it would create for each one.
    onConfigure: (db) async {
      await db.execute('PRAGMA synchronous = OFF');
      await db.rawQuery('PRAGMA journal_mode = MEMORY');
    },
    version: TripStore.schemaVersion,
    onCreate: TripStore.onCreate,
    onUpgrade: TripStore.onUpgrade,
  ),
);

/// One week of fixes: Sunday evening at home, then Monday to Friday
/// home → campus at 7:50 and campus → home at 16:05, then a quiet Saturday.
List<Fix> recordedWeek() {
  const every = 300;
  final fixes = <Fix>[];
  DateTime day(int d, int h, int m) => DateTime(2026, 11, 29 + d, h, m);
  fixes.addAll(stillUntil(home, day(0, 20, 0), day(1, 7, 50), every: every));
  for (var d = 1; d <= 5; d++) {
    fixes.addAll(drive(home, campus, after(fixes)));
    fixes.addAll(stillUntil(campus, after(fixes), day(d, 16, 5), every: every));
    fixes.addAll(drive(campus, home, after(fixes)));
    fixes.addAll(
      stillUntil(home, after(fixes), day(d + 1, d == 5 ? 20 : 7, d == 5 ? 0 : 50), every: every),
    );
  }
  return fixes;
}

/// Parked at [at] from [from] until [until]; then the phone closes SawAI
/// without warning, so nothing gets to end the stop.
Future<void> parkedThenKilled(
  TripStore store,
  (double, double) at,
  DateTime from,
  DateTime until, {
  bool bySystem = false,
}) async {
  await store.startSession(from, bySystem: bySystem);
  final seg = Segmenter();
  for (final f in stillUntil(at, from, until, every: 300)) {
    await store.addFix(f);
    await store.apply(seg.add(f));
  }
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() => tmp = Directory.systemTemp.createTempSync('sawai_store_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('the phone closed SawAI during a stop', () {
    DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);
    late Database db;
    late TripStore store;
    setUp(() async {
      db = await openCurrent(p.join(tmp.path, 'killed.db'));
      store = TripStore.forDatabase(db);
    });
    tearDown(() => db.close());

    test('the stop ends at the last known location, not days later', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await parkedThenKilled(store, home, at(17, 18), at(17, 20));
      final visits = (await store.learnData()).visits;
      expect(visits, hasLength(2));
      expect(visits.first.leave, at(14, 11));
      expect(visits.last.leave, isNull, reason: 'still there');
    });

    test('the nights after it don’t make campus home', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await parkedThenKilled(store, home, at(21, 18), at(21, 20));
      final data = await store.learnData();
      expect(inferKinds(data.visits, at(21, 21)), isEmpty, reason: 'one short stop at each');
    });

    test('nor at a location that wasn’t believed', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      final fake = Fix(time: at(14, 15), lat: campus.$1, lng: campus.$2, accuracy: 5);
      await store.addFix(fake, suspect: true);
      await store.closeOpenStays();
      expect((await store.learnData()).visits.single.leave, at(14, 11));
    });

    test('back within half an hour at the same place: one stop', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await parkedThenKilled(store, campus, at(14, 11, 20), at(14, 12));
      final v = (await store.learnData()).visits.single;
      expect((v.arrive, v.leave), (at(14, 9), null));
    });

    test('Android restarted it after hours without a location: still one stop', () async {
      await parkedThenKilled(store, home, at(14, 20), at(14, 23));
      await parkedThenKilled(store, home, at(15, 4), at(15, 7), bySystem: true);
      final v = (await store.learnData()).visits.single;
      expect((v.arrive, v.leave), (at(14, 20), null));
    });

    test('Android restarted it on the road: the stop ends when last seen there', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await store.startSession(at(14, 11, 30), bySystem: true);
      final seg = Segmenter();
      final trip = drive(campus, home, at(14, 11, 30));
      for (final f in [...trip, ...stillUntil(home, after(trip), at(14, 13), every: 60)]) {
        await store.addFix(f);
        await store.apply(seg.add(f));
      }
      final visits = (await store.learnData()).visits;
      expect(visits, hasLength(2));
      expect(visits.first.leave, at(14, 11));
      expect(visits.last.leave, isNull);
    });

    test('a stop left open by an earlier version ends before the next one', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await parkedThenKilled(store, home, at(17, 18), at(17, 20));
      await db.update('stays', {'leave': null});
      await store.startSession(at(18, 8), bySystem: false);
      final visits = (await store.learnData()).visits;
      expect([for (final v in visits) v.leave], [at(14, 11), at(17, 20)]);
    });

    test('with no location kept from it, it ends when it began', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 11));
      await db.delete('fixes');
      await store.startSession(at(18, 8), bySystem: false);
      final v = (await store.learnData()).visits.single;
      expect(v.leave, v.arrive);
    });
  });

  test(
    'a recorded week becomes places, home, campus and commute routines',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final db = await openCurrent(p.join(tmp.path, 'week.db'));
      addTearDown(db.close);
      final store = TripStore.forDatabase(db);
      final seg = Segmenter();
      for (final f in recordedWeek()) {
        await store.addFix(f);
        await store.apply(seg.add(f));
      }

      final data = await store.learnData();
      expect(data.places, hasLength(2));
      expect(data.daysRecorded, 7);
      expect(data.trips, hasLength(10));

      final now = DateTime(2026, 12, 5, 20);
      final kinds = inferKinds(data.visits, now);
      final homeId = data.places
          .firstWhere((pl) => distanceM(pl.lat, pl.lng, home.$1, home.$2) < 50)
          .id;
      final campusId = data.places.firstWhere((pl) => pl.id != homeId).id;
      expect(kinds, {homeId: PlaceKind.home, campusId: PlaceKind.campus});

      final routines = findRoutines(trips: data.trips, visits: data.visits, kinds: kinds, now: now);
      expect(routines, hasLength(2));
      final morning = routines.firstWhere((r) => r.fromPlace == homeId);
      expect(morning.place, campusId);
      expect(morning.count, 5);
      expect(morning.weekdays, {1, 2, 3, 4, 5});
      // Departure is the last fix at home: up to 5 minutes before 7:50 here.
      expect(morning.minuteOfDay, inInclusiveRange(7 * 60 + 44, 7 * 60 + 51));

      // Today's timeline names the place of every stop.
      final today = await store.timeline(DateTime(2026, 12, 4));
      final stops = today.whereType<StopItem>().toList();
      expect(stops, isNotEmpty);
      expect(stops.every((s) => s.placeId == homeId || s.placeId == campusId), isTrue);
    },
  );

  test('upgrading a version 1 database gives old stops their places', () async {
    final path = p.join(tmp.path, 'old.db');
    final v1 = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 1, onCreate: (db, _) => TripStore.createV1(db)),
    );
    var t = DateTime(2026, 12, 1).millisecondsSinceEpoch;
    for (final at in [home, campus, home, campus, home]) {
      await v1.insert('stays', {'arrive': t, 'leave': t + 3600000, 'lat': at.$1, 'lng': at.$2});
      t += 7200000;
    }
    await v1.close();

    final db = await openCurrent(path);
    addTearDown(db.close);
    final places = await db.query('places', orderBy: 'id');
    expect(places.map((r) => r['visits']), [3, 2]);
    final stays = await db.query('stays', orderBy: 'arrive');
    expect(stays.map((r) => r['place_id']), [1, 2, 1, 2, 1]);
  });

  test('upgrading a version 2 database adds the estimates table', () async {
    final path = p.join(tmp.path, 'v2.db');
    final v2 = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 2, onCreate: TripStore.onCreate),
    );
    final before = await v2.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    expect(before.map((r) => r['name']), isNot(contains('estimates')));
    await v2.insert('places', {'lat': home.$1, 'lng': home.$2, 'visits': 4});
    await v2.close();

    final db = await openCurrent(path);
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    expect((await store.learnData()).places.single.visits, 4);
    await store.addEstimate(
      Estimate(
        source: DriveSource.osrm,
        fromPlace: 1,
        toPlace: 2,
        askedAt: DateTime(2026, 12, 1, 8),
        duration: const Duration(minutes: 41, seconds: 30),
        distanceM: 52000,
      ),
    );
    final e = (await store.estimates()).single;
    expect(e.source, DriveSource.osrm);
    expect(e.duration, const Duration(minutes: 41, seconds: 30));
    expect(e.askedAt, DateTime(2026, 12, 1, 8));
  });

  test(
    'online estimates: one request per pair, live traffic on leaving, then compared',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final db = await openCurrent(p.join(tmp.path, 'estimates.db'));
      addTearDown(db.close);
      final store = TripStore.forDatabase(db);
      final seg = Segmenter();
      for (final f in recordedWeek()) {
        await store.addFix(f);
        await store.apply(seg.add(f));
      }

      final hosts = <String>[];
      final client = MockClient((req) async {
        hosts.add(req.url.host);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        if (req.url.host == 'router.project-osrm.org') {
          return http.Response(
            jsonEncode({
              'code': 'Ok',
              'routes': [
                {'duration': 2400.0, 'distance': 52000.0},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'routes': [
              {'duration': '3900s', 'distanceMeters': 52000},
            ],
          }),
          200,
        );
      });
      final estimator = Estimator(
        store,
        onlineProviders(client, key: 'test-key'),
        osrmGap: Duration.zero,
      );

      // Two pairs (home → campus, campus → home), two fixed sources.
      expect(await estimator.fillTimeless(), 4);
      expect(hosts.where((h) => h.contains('osrm')), hasLength(2));
      expect(await estimator.fillTimeless(), 0, reason: 'already asked');

      final data = await store.learnData();
      final homeId = data.places
          .firstWhere((pl) => distanceM(pl.lat, pl.lng, home.$1, home.$2) < 50)
          .id;
      final campusId = data.places.firstWhere((pl) => pl.id != homeId).id;
      final homeStay =
          (await db.query(
                'stays',
                where: 'place_id = ?',
                whereArgs: [homeId],
                limit: 1,
              )).single['id']!
              as int;
      expect(await estimator.atDeparture(homeStay, DateTime(2026, 12, 7, 7, 46)), 1);
      final live = (await store.estimates()).where((e) => e.source == DriveSource.googleTraffic);
      expect(live.single.fromPlace, homeId);
      expect(live.single.toPlace, campusId);

      // Every request is logged with exactly what it carried.
      var sent = await store.sent();
      expect(sent, hasLength(5));
      expect(sent.first.service, 'googleTraffic');
      expect(
        sent.first.payload,
        matches(RegExp(r'^\d+\.\d{3},\d+\.\d{3} → \d+\.\d{3},\d+\.\d{3}$')),
      );
      expect(sent.every((r) => r.ok), isTrue);
      // A failed request still left the phone, so it is logged too.
      final down = MockClient((req) async => http.Response('unavailable', 503));
      final failing = Estimator(store, onlineProviders(down, key: 'test-key'));
      expect(await failing.atDeparture(homeStay, DateTime(2026, 12, 8, 7, 46)), 0);
      sent = await store.sent();
      expect(sent, hasLength(6));
      expect(sent.first.ok, isFalse);
      expect(await store.sentCount(since: DateTime(2100)), 0);
      expect(await store.sentCount(), 6);

      final c = DriveComparison.from(data.trips, await store.estimates());
      expect(c.drives, hasLength(10));
      expect(c.accuracy[DriveSource.osrm]!.drives, 10);
      expect(c.accuracy[DriveSource.google]!.drives, 10);
      // The first drive each way has nothing before it.
      expect(c.accuracy[DriveSource.history]!.drives, 8);
    },
  );

  test('suggestions: stored, answered once, and a place can be turned off and on', () async {
    final path = p.join(tmp.path, 'v3.db');
    final v3 = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 3, onCreate: TripStore.onCreate),
    );
    for (final at in [campus, pharmacy, home]) {
      await v3.insert('places', {'lat': at.$1, 'lng': at.$2, 'visits': 3});
    }
    await v3.close();

    final db = await openCurrent(path);
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    expect((await store.learnData()).places.map((pl) => pl.noSuggest), [false, false, false]);

    final made = DateTime(2026, 12, 25, 15, 10);
    final id = await store.addSuggestion(
      Suggestion(
        at: 1,
        stop: 2,
        dest: 3,
        departAt: DateTime(2026, 12, 25, 15, 35),
        arriveAt: DateTime(2026, 12, 25, 17, 1),
        promised: DateTime(2026, 12, 25, 17, 10),
        dwell: const Duration(minutes: 8),
        weekdays: const {DateTime.friday},
        extra: const Duration(minutes: 16),
      ),
      made,
    );
    var r = (await store.suggestions(since: DateTime(2026, 12, 25))).single;
    expect(r.id, id);
    expect(r.promised, DateTime(2026, 12, 25, 17, 10));
    expect(r.weekdays, {DateTime.friday});
    expect(r.extra, const Duration(minutes: 16));
    expect(r.activeAt(DateTime(2026, 12, 25, 15, 20)), isTrue);
    expect(r.activeAt(DateTime(2026, 12, 25, 16, 0)), isFalse, reason: 'past the departure');
    expect(r.askFeedbackAt(DateTime(2026, 12, 25, 17, 0)), isFalse, reason: 'not arrived yet');
    expect(r.askFeedbackAt(DateTime(2026, 12, 25, 18, 0)), isTrue);
    expect(await store.suggestions(since: DateTime(2026, 12, 26)), isEmpty);

    await store.respondSuggestion(id, SuggestionResponse.never);
    await store.rateSuggestion(id, useful: false);
    r = (await store.suggestions()).single;
    expect(r.response, SuggestionResponse.never);
    expect(r.useful, isFalse);
    expect(r.activeAt(DateTime(2026, 12, 25, 15, 20)), isFalse, reason: 'answered');
    var places = (await store.learnData()).places;
    expect(places.map((pl) => pl.noSuggest), [false, true, false]);

    await store.allowSuggestions(2);
    places = (await store.learnData()).places;
    expect(places.every((pl) => !pl.noSuggest), isTrue);

    await store.deleteAll();
    expect(await store.suggestions(), isEmpty);
  });

  test('version 7 suggestions survive the upgrade; deferred ones are marked', () async {
    final path = p.join(tmp.path, 'v7.db');
    final v7 = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 7, onCreate: TripStore.onCreate),
    );
    final t = DateTime(2026, 12, 18, 15, 10).millisecondsSinceEpoch;
    await v7.insert('suggestions', {
      'made_at': t,
      'at_place': 1,
      'stop_place': 2,
      'dest_place': 3,
      'depart_at': t,
      'arrive_at': t,
      'promised_at': t,
      'dwell_s': 480,
      'weekdays': '5',
      'response': 'straight',
    });
    await v7.close();

    final db = await openCurrent(path);
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final old = (await store.suggestions()).single;
    expect((old.held, old.need, old.dismissed), (false, null, true));

    final friday = DateTime(2026, 12, 25, 15, 10);
    await store.addSuggestion(
      Suggestion(
        at: 1,
        stop: 2,
        dest: 3,
        departAt: friday,
        arriveAt: friday,
        promised: friday,
        dwell: const Duration(minutes: 8),
        weekdays: const {DateTime.friday},
        need: 0.52,
      ),
      friday,
      held: true,
    );
    final r = (await store.suggestions()).first;
    expect((r.held, r.need, r.dismissed), (true, 0.52, false));
    expect(r.activeAt(friday), isTrue, reason: 'it waits on Home');
  });

  test('version 8 logs survive the upgrade; old ones have no response time', () async {
    final path = p.join(tmp.path, 'v8.db');
    final v8 = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 8, onCreate: TripStore.onCreate),
    );
    final t = DateTime(2026, 12, 18, 15, 10);
    final ms = t.millisecondsSinceEpoch;
    await v8.insert('sent', {'at': ms, 'service': 'osrm', 'payload': 'x', 'ok': 1});
    await v8.insert('asks', {'at': ms, 'redacted': 'hi', 'ask': 'help', 'source': 'local'});
    await v8.close();

    final db = await openCurrent(path);
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    expect((await store.sent()).single.took, isNull);
    expect((await store.asks()).single.took, isNull);

    const took = Duration(milliseconds: 420);
    final later = t.add(const Duration(days: 1));
    await store.logSent(SentRecord(at: later, service: 'osrm', payload: 'x', ok: true, took: took));
    await store.logAsk(
      AskRecord(at: later, redacted: 'hi', ask: 'help', source: AskSource.local, took: took),
    );
    expect((await store.sent()).first.took, took);
    expect((await store.asks()).last.took, took);
  });

  test('battery samples: stored in order, gone with delete all', () async {
    final db = await openCurrent(p.join(tmp.path, 'battery.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final t = DateTime(2026, 12, 1, 8);
    await store.addBattery(BatterySample(at: t, percent: 81, plugged: true, still: true));
    final next = BatterySample(
      at: t.add(const Duration(minutes: 5)),
      percent: 80,
      plugged: false,
      still: false,
    );
    await store.addBattery(next);
    // Started moving in the same moment as a regular sample.
    await store.addBattery(next);
    expect(
      [for (final s in await store.battery()) (s.at, s.percent, s.plugged, s.still)],
      [(t, 81, true, true), (next.at, 80, false, false)],
    );
    await store.deleteAll();
    expect(await store.battery(), isEmpty);
  });

  test('renaming, export quoting and delete all', () async {
    final db = await openCurrent(p.join(tmp.path, 'names.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final seg = Segmenter();
    for (final f in still(home, DateTime(2026, 12, 1, 9), const Duration(minutes: 10))) {
      await store.apply(seg.add(f));
    }
    final id = (await store.learnData()).places.single.id;

    await store.renamePlace(id, '  Nour, "the" pharmacy ');
    expect((await store.learnData()).places.single.name, 'Nour, "the" pharmacy');
    expect(csvField('Nour, "the" pharmacy'), '"Nour, ""the"" pharmacy"');
    await store.renamePlace(id, '   ');
    expect((await store.learnData()).places.single.name, isNull);

    await store.deleteAll();
    expect((await store.learnData()).places, isEmpty);
  });

  test('classes: added, changed, removed, and deleted with everything else', () async {
    final db = await openCurrent(p.join(tmp.path, 'classes.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final t = DateTime(2027, 2, 1, 9), later = DateTime(2027, 2, 8, 9);
    ClassTime cls(int weekday, int start, int end, DateTime since, {int? id}) =>
        ClassTime(id: id, weekday: weekday, start: start, end: end, since: since);
    Future<List<(int, int, int, DateTime)>> stored() async => [
      for (final c in (await store.learnData()).schedule.classes)
        (c.weekday, c.start, c.end, c.since),
    ];

    expect((await store.schedule()).isEmpty, isTrue);
    await store.saveClass(cls(1, 510, 600, t));
    await store.saveClass(cls(3, 510, 600, t));
    await store.saveClass(cls(3, 510, 600, later));
    expect(await stored(), [(1, 510, 600, t), (3, 510, 600, t)], reason: 'the same class once');

    final [a, b] = (await store.schedule()).classes;
    await store.saveClass(cls(1, 510, 600, later, id: a.id));
    expect((await stored()).first, (1, 510, 600, t), reason: 'saved without a change');
    await store.saveClass(cls(1, 540, 630, later, id: a.id));
    expect((await stored()).first, (1, 540, 630, later));
    await store.saveClass(cls(3, 510, 600, later, id: a.id));
    expect(await stored(), [(3, 510, 600, t)], reason: 'changed into one that exists');

    await store.removeClass(b.id!);
    expect(await stored(), isEmpty);
    await store.saveClass(cls(5, 510, 600, t));
    await store.saveClass(cls(4, 510, 600, t));
    await store.removeClasses();
    expect(await stored(), isEmpty);
    await store.saveClass(cls(5, 510, 600, t));
    await store.deleteAll();
    expect(await stored(), isEmpty);
  });

  test('a drive\'s recorded path finds the shops on it', () async {
    final db = await openCurrent(p.join(tmp.path, 'path.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final seg = Segmenter();
    final fixes = [...stillUntil(campus, DateTime(2026, 12, 1, 15), DateTime(2026, 12, 1, 16))];
    fixes.addAll(drive(campus, home, after(fixes)));
    fixes.addAll(stillUntil(home, after(fixes), after(fixes).add(const Duration(minutes: 20))));
    for (final f in fixes) {
      await store.addFix(f);
      await store.apply(seg.add(f));
    }
    final last = await store.lastPosition();
    expect((last!.lat, last.lng), (fixes.last.lat, fixes.last.lng));
    final data = await store.learnData();
    final trip = data.trips.single;
    final path = thinPath(await store.fixesBetween(trip.start, trip.end));
    expect(path.length, greaterThan(50), reason: 'a point every 50 m or so on a 33 km drive');
    // Halfway along, 100 m off the road.
    final halfway = path[path.length ~/ 2];
    final found = onTheWay(path, [
      Poi(id: 1, category: Category.fuel, lat: halfway.lat + 0.0009, lng: halfway.lng),
      Poi(id: 2, category: Category.fuel, lat: campus.$1, lng: campus.$2), // at the start
    ]);
    expect([for (final w in found) w.poi.id], [1]);
    expect(latestTrip(data.trips, trip.fromPlace!, trip.toPlace), same(trip));
  });

  group('a kind of shop', () {
    /// Three cafés on the straight road from home to campus, 20 m off it.
    (double, double) cafe(int i) {
      final k = 0.3 + 0.2 * i;
      return (home.$1 + (campus.$1 - home.$1) * k, home.$2 + (campus.$2 - home.$2) * k);
    }

    final list = jsonEncode({
      'pois': [
        for (var i = 0; i < 3; i++)
          {'id': i + 1, 'lat': cafe(i).$1 + 0.0002, 'lng': cafe(i).$2, 'name': 'Café $i'},
      ],
    });
    DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);

    test('from recorded drives to a named café, and turned off again', () async {
      final db = await openCurrent(p.join(tmp.path, 'kinds.db'));
      addTearDown(db.close);
      final store = TripStore.forDatabase(db);
      final seg = Segmenter();
      Future<void> record(List<Fix> fixes) async {
        for (final f in fixes) {
          await store.addFix(f);
          await store.apply(seg.add(f));
        }
      }

      const every = 300;
      // Two weeks: a different café each morning, straight home at four.
      await record(stillUntil(home, at(6, 20), at(7, 7, 40), every: every));
      for (var i = 0; i < 10; i++) {
        final d = 7 + i + (i > 4 ? 2 : 0), stop = cafe(i % 3);
        final there = drive(home, stop, at(d, 7, 40));
        final waited = stillUntil(stop, after(there), after(there).add(const Duration(minutes: 9)));
        final on = drive(stop, campus, after(waited));
        final parked = stillUntil(campus, after(on), at(d, 16), every: every);
        final back = drive(campus, home, at(d, 16));
        final next = i == 4 ? d + 3 : d + 1;
        await record([
          ...there,
          ...waited,
          ...on,
          ...parked,
          ...back,
          ...stillUntil(home, after(back), at(next, 7, 20), every: every),
        ]);
      }

      final now = at(19, 7, 20).add(const Duration(days: 2)); // Monday
      Future<Decision> said() async {
        final data = await store.learnData();
        return decideNow(
          at: 1,
          now: now,
          data: data,
          learned: Learned.from(data, now),
          estimates: const [],
          homeBy: null,
          past: await store.suggestions(),
        );
      }

      Future<Suggestion?> named(Suggestion s) async {
        final data = await store.learnData();
        return store.nameShop(
          s,
          data: data,
          learned: Learned.from(data, now),
          estimates: const [],
          now: now,
          homeBy: null,
          prefs: StopPrefs.none,
        );
      }

      expect((await store.learnData()).shops, isEmpty, reason: 'no list yet');
      expect(await said(), isNot(isA<Speak>()), reason: 'no café is a habit by itself');

      await store.savePack(TripStore.shopPack(Category.cafe), list, at: at(8, 9));
      final data = await store.learnData();
      expect(data.shops.values, everyElement(Category.cafe));
      expect(data.shops, hasLength(3));
      final s = (await said() as Speak).suggestion;
      expect(s.stop, anyShop(Category.cafe));

      // They never drove straight there, so the road is one with a stop.
      expect(latestTrip(data.trips, s.at, s.dest), isNull);
      final withShop = (await named(s))!;
      expect(withShop.shop!.poi.name, startsWith('Café '));
      expect(withShop.shop!.alongM, greaterThan(5000));

      // No name to look for: nothing to say, and Home says so.
      await store.savePack(
        TripStore.shopPack(Category.cafe),
        list.replaceAll('name', 'noname'),
        at: at(8, 10),
      );
      expect(await named(s), isNull);
      await store.savePack(TripStore.shopPack(Category.cafe), list, at: at(8, 11));
      final screen = homeNow(
        now: now,
        running: true,
        data: data,
        learned: Learned.from(data, now),
        estimates: const [],
        homeBy: null,
        past: const [],
        departure: null,
      );
      expect((screen.hush, screen.toName?.stop), (null, anyShop(Category.cafe)));
      expect((screen.noShop().hush, screen.noShop().next?.to), (Hush.noShop, screen.next?.to));

      final id = await store.addSuggestion(withShop, now);
      final r = (await store.suggestions()).single;
      expect(r.stop, anyShop(Category.cafe));
      expect(
        (r.shop!.poi.id, r.shop!.poi.name, r.shop!.poi.category, r.shop!.alongM),
        (withShop.shop!.poi.id, withShop.shop!.poi.name, Category.cafe, withShop.shop!.alongM),
      );

      await store.respondSuggestion(id, SuggestionResponse.never);
      expect((await store.learnData()).kindsOff, {anyShop(Category.cafe)});
      expect((await store.learnData()).places.any((p) => p.noSuggest), isFalse);
      await db.delete('suggestions');
      expect((await said() as Quiet).reason, QuietReason.turnedOff);

      await store.allowSuggestions(anyShop(Category.cafe));
      expect(await said(), isA<Speak>());

      await store.respondSuggestion(
        await store.addSuggestion(withShop, now),
        SuggestionResponse.never,
      );
      await store.deleteAll();
      expect((await store.learnData()).kindsOff, isEmpty);
    });

    test('a new list is noticed, a broken one is left out', () async {
      final db = await openCurrent(p.join(tmp.path, 'lists.db'));
      addTearDown(db.close);
      final store = TripStore.forDatabase(db);
      expect(await store.shops(), isEmpty);
      await store.savePack('pois/cafe', list, at: at(8, 9));
      expect((await store.shops())[Category.cafe], hasLength(3));
      expect(await store.shops(), same(await store.shops()), reason: 'read once');
      // Saved by the app while the recording service has its own store.
      final service = TripStore.forDatabase(db);
      expect((await service.shops())[Category.cafe], hasLength(3));
      await store.savePack('pois/cafe', '{"pois":[]}', at: at(9, 9));
      await store.savePack('pois/fuel', 'not a list', at: at(9, 9));
      expect((await service.shops())[Category.cafe], isEmpty);
      expect((await service.shops()).containsKey(Category.fuel), isFalse);
    });

    test('version 11 suggestions survive the upgrade', () async {
      final path = p.join(tmp.path, 'v11.db');
      final v11 = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 11, onCreate: TripStore.onCreate),
      );
      final t = at(18, 15).millisecondsSinceEpoch;
      await v11.insert('places', {'lat': home.$1, 'lng': home.$2, 'visits': 4, 'no_suggest': 1});
      await v11.insert('suggestions', {
        'made_at': t,
        'at_place': 1,
        'stop_place': 2,
        'dest_place': 3,
        'depart_at': t,
        'arrive_at': t,
        'promised_at': t,
        'dwell_s': 480,
        'weekdays': '5',
        'need': 0.7,
      });
      await v11.close();
      final db = await openCurrent(path);
      addTearDown(db.close);
      final store = TripStore.forDatabase(db);
      final s = (await store.suggestions()).single;
      expect((s.stop, s.need, s.shop), (2, 0.7, null));
      final data = await store.learnData();
      expect(data.places.single.noSuggest, isTrue);
      expect(data.kindsOff, isEmpty);
      expect(data.shops, isEmpty);
    });
  });

  test('the SawAI server: what is sent is logged, and lists are cached', () async {
    final db = await openCurrent(p.join(tmp.path, 'server.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final requests = <http.Request>[];
    final client = MockClient((req) async {
      requests.add(req);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return switch (req.url.path) {
        '/v1/parse' => http.Response(
          jsonEncode({'ask': 'canStop', 'place': 'P1', 'to': 'home', 'by': 'T1'}),
          200,
        ),
        '/v1/offers' when req.headers['if-none-match'] == '"v1"' => http.Response('', 304),
        '/v1/offers' => http.Response('{"offers":[]}', 200, headers: {'etag': '"v1"'}),
        _ => http.Response('', 503),
      };
    });
    final server = SawaiServer('https://sawai.test', log: store.logSent, client: client);

    final learned = Learned.empty;
    final r = redact(
      'Can I stop at P1 and still be home by 6?',
      learned,
      DateTime(2026, 12, 4, 15),
    );
    final parsed = await server.parse(r, lang: 'en');
    expect(parsed!['ask'], 'canStop');
    expect(jsonDecode(requests.single.body), {'q': r.text, 'lang': 'en'});

    final first = await server.download('offers');
    await store.savePack('offers', first!.body!, etag: first.etag, at: DateTime(2026, 12, 4));
    final again = await server.download('offers', etag: (await store.pack('offers'))!.etag);
    expect(again!.body, isNull, reason: 'unchanged');
    expect(await server.download('pois/fuel'), isNull);

    final log = await store.sent();
    expect(
      [for (final s in log) (s.service, s.payload, s.ok)],
      [
        ('list', 'pois/fuel', false),
        ('list', 'offers', true),
        ('list', 'offers', true),
        ('ask', r.text, true),
      ],
    );
    expect((await store.pack('offers'))!.body, '{"offers":[]}');
    expect([for (final s in log) s.took!.inMilliseconds], everyElement(inInclusiveRange(25, 5000)));
  });

  test('study: recording sessions and the question log, gone with delete all', () async {
    final db = await openCurrent(p.join(tmp.path, 'study.db'));
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    await store.startSession(DateTime(2026, 12, 1, 8), bySystem: false);
    await store.stopSession(DateTime(2026, 12, 1, 12));
    await store.startSession(DateTime(2026, 12, 1, 13), bySystem: true);
    final sessions = await store.sessions();
    expect(
      [for (final s in sessions) (s.start.hour, s.stop?.hour, s.bySystem)],
      [(8, 12, false), (13, null, true)],
    );
    await store.stopSession(DateTime(2026, 12, 1, 14));
    expect((await store.sessions()).last.stop?.hour, 14);

    final id = await store.logAsk(
      AskRecord(
        at: DateTime(2026, 12, 1, 15),
        redacted: 'When should I leave for P1?',
        ask: 'whenLeave',
        source: AskSource.fallback,
      ),
    );
    expect((await store.asks()).single.helped, isNull);
    await store.rateAsk(id, helped: true);
    final a = (await store.asks()).single;
    expect(
      (a.redacted, a.ask, a.source, a.helped),
      ('When should I leave for P1?', 'whenLeave', AskSource.fallback, true),
    );

    await store.deleteAll();
    expect(await store.sessions(), isEmpty);
    expect(await store.asks(), isEmpty);
  });

  group('setting off', () {
    DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);
    const min = Duration(minutes: 1);
    late Database db;
    late TripStore store;
    setUp(() async {
      db = await openCurrent(p.join(tmp.path, 'departure.db'));
      store = TripStore.forDatabase(db);
    });
    tearDown(() => db.close());

    /// What the service does when recording starts.
    Future<Segmenter> start(DateTime t, {bool bySystem = false}) async {
      final seg = bySystem ? await store.goOn(t) : Segmenter();
      await store.startSession(t, bySystem: bySystem);
      return seg;
    }

    Future<void> record(Segmenter seg, List<Fix> fixes) async {
      for (final f in fixes) {
        await store.record(seg, f);
      }
    }

    /// What the service does when the driver stops the recording.
    Future<void> stop(Segmenter seg, DateTime t) async {
      if (seg.currentStay case final stay?) await store.closeStay(stay, t);
      await store.stopSession(t);
    }

    /// Parked on campus from 9:00 to 9:37, then recording is stopped.
    Future<void> campusThenStopped() async {
      final seg = await start(at(14, 9));
      await record(seg, still(campus, at(14, 9), min * 37));
      await stop(seg, at(14, 9, 37));
    }

    Future<(DateTime, int?)?> departure() async {
      final d = await store.departure();
      return d == null ? null : (d.at, d.from);
    }

    test('parked: it hasn’t', () async {
      expect(await departure(), isNull, reason: 'nothing recorded yet');
      final seg = await start(at(14, 9));
      await record(seg, still(campus, at(14, 9), min * 37));
      expect(await departure(), isNull);
    });

    test('a drive from the last stop: when it was last seen there', () async {
      final seg = await start(at(14, 9));
      final stay = still(campus, at(14, 9), min * 37);
      final trip = drive(campus, home, stay.last.time);
      await record(seg, [...stay, ...trip.take(12)]);
      expect(await departure(), (at(14, 9, 37), 1));
      await record(seg, [...trip.skip(12), ...still(home, after(trip), min * 10)]);
      expect(await departure(), isNull, reason: 'parked at home');
    });

    test('recording stopped and started again without moving: it hasn’t', () async {
      await campusThenStopped();
      final seg = await start(at(14, 9, 38));
      expect(await departure(), isNull, reason: 'no location yet');
      await record(seg, still(campus, at(14, 9, 38), min * 3));
      expect(await departure(), isNull);
    });

    test('nor when the phone closed SawAI and the driver started it again', () async {
      await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
      final seg = await start(at(14, 9, 38));
      await record(seg, still(campus, at(14, 9, 38), min * 3));
      expect(await departure(), isNull);
    });

    test('nor when Android stopped it properly and started it again', () async {
      await campusThenStopped();
      final seg = await start(at(14, 9, 38), bySystem: true);
      await record(seg, still(campus, at(14, 9, 38), min * 3));
      expect(await departure(), isNull);
    });

    test('nor when location was switched off and on', () async {
      final seg = await start(at(14, 9));
      await record(seg, still(campus, at(14, 9), min * 37));
      await store.closeStay(seg.currentStay!, at(14, 9, 37));
      await record(Segmenter(), still(campus, at(14, 9, 40), min * 3));
      expect(await departure(), isNull);
    });

    test('driving off before the stop is confirmed again: from there, at that time', () async {
      await campusThenStopped();
      final seg = await start(at(14, 10));
      final stay = still(campus, at(14, 10), min * 2);
      await record(seg, [...stay, ...drive(campus, home, stay.last.time).take(12)]);
      expect(await departure(), (at(14, 10, 2), 1), reason: 'not when recording stopped');
    });

    test('a drive under way when Android restarted the service goes on', () async {
      final before = await start(at(14, 9));
      final stay = still(campus, at(14, 9), min * 37);
      final trip = drive(campus, home, stay.last.time);
      await record(before, [...stay, ...trip.take(30)]);
      final seg = await start(trip[36].time, bySystem: true);
      expect(await departure(), (at(14, 9, 37), 1), reason: 'before its first location');
      await record(seg, trip.sublist(36, 60));
      expect(await departure(), (at(14, 9, 37), 1));
    });

    test('moved while recording was off: only a drive seen since counts', () async {
      await campusThenStopped();
      final seg = await start(at(14, 11));
      final stay = still(home, at(14, 11), min * 2);
      await record(seg, stay);
      expect(await departure(), isNull, reason: 'parked at home, not confirmed yet');
      await record(seg, drive(home, pharmacy, stay.last.time).take(12).toList());
      expect(await departure(), (at(14, 11, 2), null), reason: 'it didn’t leave campus then');
    });

    test('somebody is driving: from setting off until they have parked', () async {
      Future<DateTime?> since(DateTime t) => store.drivingSince(t);
      expect(await since(at(14, 9)), isNull, reason: 'nothing recorded yet');
      final seg = await start(at(14, 9));
      final stay = still(campus, at(14, 9), min * 37);
      final trip = drive(campus, home, stay.last.time);
      await record(seg, stay);
      expect(await since(stay.last.time), isNull);
      await record(seg, trip.take(60).toList());
      expect(await since(trip[59].time), at(14, 9, 37));
      final parked = still(home, after(trip), min * 3);
      await record(seg, [...trip.skip(60), ...parked]);
      expect(await since(parked.last.time), isNull, reason: 'before the stop is confirmed');
    });

    test('recording started on the road, before any stop was known', () async {
      final seg = await start(at(14, 9));
      final trip = drive(campus, home, at(14, 9)).take(30).toList();
      await record(seg, trip);
      expect(await store.drivingSince(trip.last.time), at(14, 9));
    });

    /// Campus (1) and home (2) are known from the day before; recording is off
    /// since 20:00, at home.
    Future<void> dayBefore() async {
      final seg = await start(at(13, 9));
      final day = still(campus, at(13, 9), min * 30);
      final trip = drive(campus, home, day.last.time);
      await record(seg, [...day, ...trip, ...stillUntil(home, after(trip), at(13, 20))]);
      await stop(seg, at(13, 20));
    }

    /// From [stay] to [to], and parked there.
    Future<void> driveOff(Segmenter seg, List<Fix> stay, (double, double) to) async {
      final trip = drive((stay.last.lat, stay.last.lng), to, stay.last.time);
      await record(seg, [...stay, ...trip, ...still(to, after(trip), min * 10)]);
    }

    Future<(int?, int, DateTime)> lastDrive() async {
      final t = (await store.learnData()).trips.last;
      return (t.fromPlace, t.toPlace, t.start);
    }

    group('driving off before the first stop is confirmed', () {
      test('from a place SawAI knows: the drive starts there', () async {
        await dayBefore();
        final seg = await start(at(14, 8));
        await driveOff(seg, still(home, at(14, 8), min * 2, every: 10), campus);
        expect(await lastDrive(), (2, 1, at(14, 8, 2)));
        final data = await store.learnData();
        expect(data.places, hasLength(2));
        final began = data.visits[data.visits.length - 2];
        expect((began.placeId, began.arrive, began.leave), (2, at(14, 8), at(14, 8, 2)));
        expect(began.byCar, isFalse, reason: 'not a stop on the way');
        expect([for (final p in data.places) p.visits], [2, 2]);
      });

      test('soon after recording was stopped there: one stop, not two', () async {
        await campusThenStopped();
        final seg = await start(at(14, 9, 50));
        await driveOff(seg, still(campus, at(14, 9, 50), min * 2, every: 10), home);
        expect(await lastDrive(), (1, 2, at(14, 9, 52)));
        final visits = (await store.learnData()).visits;
        expect(visits, hasLength(2));
        expect((visits.first.arrive, visits.first.leave), (at(14, 9), at(14, 9, 52)));
      });

      test('already rolling at the first location: where it was last', () async {
        await dayBefore();
        final seg = await start(at(14, 8));
        final trip = drive(home, campus, at(14, 8), speed: 8);
        await record(seg, [...trip, ...still(campus, after(trip), min * 10)]);
        final (from, to, _) = await lastDrive();
        expect((from, to), (2, 1));
      });

      test('driving past a place at the start is not being there', () async {
        await dayBefore(); // Last seen at home.
        final seg = await start(at(14, 8));
        final trip = drive(campus, pharmacy, at(14, 8));
        await record(seg, [...trip, ...still(pharmacy, after(trip), min * 10)]);
        final (from, to, _) = await lastDrive();
        expect((from, to), (null, 3));
        final data = await store.learnData();
        expect(data.places.first.visits, 1);
      });

      test('from somewhere new: nothing is made up', () async {
        await dayBefore();
        final seg = await start(at(14, 8));
        await driveOff(seg, still(pharmacy, at(14, 8), min * 2, every: 10), campus);
        final (from, to, _) = await lastDrive();
        expect((from, to), (null, 1));
        final data = await store.learnData();
        expect((data.places.length, data.visits.length), (2, 3));
      });

      test('after location was switched off and on', () async {
        final seg = await start(at(14, 9));
        await record(seg, still(campus, at(14, 9), min * 37));
        await store.closeStay(seg.currentStay!, at(14, 9, 37));
        final again = Segmenter(lastSeen: seg.lastSeen);
        await driveOff(again, still(campus, at(14, 9, 40), min * 2, every: 10), home);
        expect(await lastDrive(), (1, 2, at(14, 9, 42)));
      });
    });

    group('Android closed SawAI and started it again', () {
      test('parked, then driving off at once: it left, from there', () async {
        await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
        final seg = await start(at(14, 9, 36), bySystem: true);
        expect(await departure(), isNull);
        final stay = still(campus, at(14, 9, 36), min, every: 10);
        final trip = drive(campus, home, stay.last.time);
        await record(seg, [...stay, ...trip.take(12)]);
        expect(await departure(), (at(14, 9, 37), 1));
        expect((await store.learnData()).visits.single.leave, at(14, 9, 37));

        await record(seg, [...trip.skip(12), ...still(home, after(trip), min * 10)]);
        expect(await lastDrive(), (1, 2, at(14, 9, 37)));
      });

      test('it had left already: gone since it was last seen there', () async {
        await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
        final trip = drive(campus, home, at(14, 9, 38));
        final seg = await start(at(14, 9, 43), bySystem: true);
        await record(seg, trip.skip(30).take(3).toList());
        expect(await departure(), (at(14, 9, 35), 1));
        await record(seg, [...trip.skip(33), ...still(home, after(trip), min * 10)]);
        expect(await lastDrive(), (1, 2, at(14, 9, 35)));
      });

      test('still parked: the same stop goes on, without waiting', () async {
        await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
        final seg = await start(at(14, 9, 38), bySystem: true);
        expect(seg.isStill, isTrue);
        await record(seg, still(campus, at(14, 9, 38), min * 20));
        final visits = (await store.learnData()).visits;
        expect((visits.single.arrive, visits.single.leave), (at(14, 9), null));
        expect(seg.currentStay!.id, isNotNull);
      });

      test('hours later, somewhere else: no drive hours long', () async {
        await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
        final seg = await start(at(14, 18), bySystem: true);
        await record(seg, still(home, at(14, 18), min * 20));
        final data = await store.learnData();
        expect([for (final v in data.visits) v.leave], [at(14, 9, 35), null]);
        expect(data.trips, isEmpty);
      });

      test('during a drive: still one drive, from where it began', () async {
        final stay = still(campus, at(14, 9), min * 37);
        final trip = drive(campus, home, stay.last.time);
        final rest = [...trip.skip(36), ...still(home, after(trip), min * 10)];

        final other = await openCurrent(p.join(tmp.path, 'whole.db'));
        final whole = TripStore.forDatabase(other);
        final one = Segmenter();
        for (final f in [...stay, ...trip.take(30), ...rest]) {
          await whole.record(one, f);
        }
        final expected = (await whole.learnData()).trips.single;
        await other.close();

        await record(await start(at(14, 9)), [...stay, ...trip.take(30)]);
        final seg = await start(trip[35].time, bySystem: true);
        expect(await departure(), (at(14, 9, 37), 1));
        await record(seg, rest);
        final data = await store.learnData();
        final t = data.trips.single;
        expect((t.fromPlace, t.toPlace), (1, 2));
        expect((t.start, t.end), (expected.start, expected.end));
        final dist = (await db.query('trips')).single['dist']! as double;
        expect(dist, closeTo(distanceM(campus.$1, campus.$2, home.$1, home.$2), 400));
        expect(data.visits, hasLength(2));
      });

      test('twice in one drive', () async {
        final stay = still(campus, at(14, 9), min * 37);
        final trip = drive(campus, home, stay.last.time);
        await record(await start(at(14, 9)), [...stay, ...trip.take(30)]);
        await record(await start(trip[33].time, bySystem: true), trip.sublist(34, 60));
        final seg = await start(trip[63].time, bySystem: true);
        await record(seg, [...trip.skip(64), ...still(home, after(trip), min * 10)]);
        expect(await lastDrive(), (1, 2, at(14, 9, 37)));
        expect((await store.learnData()).visits, hasLength(2));
      });

      test('the time it was closed doesn’t count as standing still', () async {
        final stay = still(campus, at(14, 9), min * 37);
        final trip = drive(campus, home, stay.last.time);
        // A red light for a minute, and then nothing.
        final light = still((trip[29].lat, trip[29].lng), after(trip.take(30).toList()), min);
        await record(await start(at(14, 9)), [...stay, ...trip.take(30), ...light]);
        final seg = await start(light.last.time.add(min * 13), bySystem: true);
        expect(seg.tick(light.last.time.add(min * 14)), isEmpty);
        expect(seg.isStill, isFalse);
      });

      test('moved while recording was off, then restarted: not from the old stop', () async {
        await campusThenStopped();
        final first = await start(at(14, 9, 45));
        await record(first, still(pharmacy, at(14, 9, 45), min * 2));
        final seg = await start(at(14, 9, 48), bySystem: true);
        final trip = drive(pharmacy, home, at(14, 9, 48));
        await record(seg, [...trip, ...still(home, after(trip), min * 10)]);
        final (from, _, _) = await lastDrive();
        expect(from, isNull);
        expect((await store.learnData()).visits.first.leave, at(14, 9, 37));
      });

      test('closed properly at a stop: the same stop after four minutes', () async {
        await campusThenStopped();
        final seg = await start(at(14, 9, 40), bySystem: true);
        await record(seg, still(campus, at(14, 9, 40), min * 10));
        final v = (await store.learnData()).visits.single;
        expect((v.arrive, v.leave), (at(14, 9), null));
      });

      test('just after arriving: the stop counts from the arrival', () async {
        final trip = drive(campus, home, at(14, 9, 37));
        await record(await start(at(14, 9)), [
          ...still(campus, at(14, 9), min * 37),
          ...trip,
          ...still(home, after(trip), min * 3),
        ]);
        final seg = await start(after(trip).add(min * 4), bySystem: true);
        await record(seg, still(home, after(trip).add(min * 5), min * 2));
        final data = await store.learnData();
        // The last location of the drive is at home already.
        final there = trip.last.time;
        expect((data.visits.last.arrive, data.trips.single.end), (there, there));
      });

      test('with the clock set back: recording doesn’t wait for the old time', () async {
        await parkedThenKilled(store, campus, at(14, 9), at(14, 9, 35));
        final seg = await start(at(14, 8), bySystem: true);
        await driveOff(seg, still(campus, at(14, 8), min * 10), home);
        expect(seg.isStill, isTrue);
        expect(await lastDrive(), (1, 2, at(14, 8, 10)));
      });

      test('with nothing recorded yet', () async {
        final seg = await start(at(14, 9), bySystem: true);
        await record(seg, still(campus, at(14, 9), min * 10));
        expect((await store.learnData()).visits.single.arrive, at(14, 9));
      });
    });

    test('a location that is wrong or too rough is not a drive', () async {
      await campusThenStopped();
      await start(at(14, 9, 38));
      await store.addFix(wrong(at(14, 9, 39), Duration.zero).single, suspect: true);
      await store.addFix(still(home, at(14, 9, 40), Duration.zero, acc: 900).single);
      expect(await departure(), isNull);
    });
  });

  group('wrong locations', () {
    DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);
    const min = Duration(minutes: 1);
    late Database db;
    late TripStore store;
    setUp(() async {
      db = await openCurrent(p.join(tmp.path, 'wrong.db'));
      store = TripStore.forDatabase(db);
    });
    tearDown(() => db.close());

    Future<void> record(Segmenter seg, List<Fix> fixes) async {
      for (final f in fixes) {
        await store.record(seg, f);
      }
    }

    Future<int> marked() async =>
        (await db.rawQuery('SELECT COUNT(*) AS n FROM fixes WHERE suspect = 1')).single['n']!
            as int;

    test('two hours at the airport while parked: nothing learned from it', () async {
      final seg = Segmenter();
      await record(seg, still(campus, at(14, 9), min * 60));
      expect(await store.locationUnsure(), isFalse);

      final lie = wrong(at(14, 10, 1), min * 120);
      await record(seg, lie.take(3).toList());
      expect(await store.locationUnsure(), isFalse, reason: 'a minute is not worth a word');
      await record(seg, lie.skip(3).toList());
      expect(await store.locationUnsure(), isTrue);
      final last = (await store.lastPosition())!;
      expect(distanceM(last.lat, last.lng, campus.$1, campus.$2), lessThan(40));
      expect((await store.lastSeen())!.time, at(14, 10));
      final day = await store.summary(at(14, 0));
      expect((day.fixes, day.stops, day.drives, day.lastFix), (121, 1, 0, at(14, 10)));

      await record(seg, still(campus, after(lie), min * 30));
      expect(await store.locationUnsure(), isFalse);
      final data = await store.learnData();
      expect(data.places, hasLength(1));
      expect(data.visits.single.leave, isNull);
      expect(data.trips, isEmpty);
      // Kept, but marked, so the raw data still shows what happened.
      expect(await marked(), lie.length);
      final path = await store.fixesBetween(at(14, 9), at(14, 13));
      expect(path.every((f) => distanceM(f.lat, f.lng, campus.$1, campus.$2) < 40), isTrue);
    });

    test('nights at the airport don’t make it home', () async {
      final seg = Segmenter();
      var real = stillUntil(home, at(14, 18), at(18, 12), every: 300);
      for (var d = 14; d < 18; d++) {
        real = replaced(real, wrong(at(d, 23), min * 420, every: 300));
      }
      await record(seg, real);
      final data = await store.learnData();
      expect(data.places, hasLength(1));
      expect(inferKinds(data.visits, at(18, 12)), {1: PlaceKind.home});
    });

    test('the place turns out real: its locations count after all', () async {
      final seg = Segmenter();
      await record(seg, wrong(at(14, 8), min * 10)); // Started at the wrong place.
      final day = still(campus, at(14, 8, 11), min * 60);
      await record(seg, day);
      expect(await marked(), day.length);
      final trip = drive(campus, home, after(day));
      await record(seg, [...trip, ...still(home, after(trip), min * 10)]);
      expect(await marked(), 0);
      final data = await store.learnData();
      expect(data.visits, hasLength(3));
      expect(data.visits[1].arrive, at(14, 8, 11));
      final t = data.trips.single;
      expect((t.fromPlace, t.toPlace), (data.visits[1].placeId, data.visits[2].placeId));
    });

    test('it never left campus: the airport and the drive there are gone', () async {
      final seg = Segmenter();
      final day = still(home, at(14, 7), min * 10);
      day.addAll(drive(home, campus, after(day)));
      day.addAll(still(campus, after(day), min * 60));
      final before = day.length;
      await record(seg, day);
      final lie = wrong(day.last.time.add(min * 5), min * 30);
      await record(seg, lie);
      var data = await store.learnData();
      Future<int> moves() async => (await db.query('trips')).length;
      expect((data.places.length, data.visits.length, await moves()), (3, 3, 2));

      await record(seg, still(campus, after(lie), min * 10));
      data = await store.learnData();
      expect((data.places.length, data.visits.length, await moves()), (2, 2, 1));
      expect(data.visits.last.leave, isNull, reason: 'still on campus');
      expect(data.places.last.visits, 1);
      expect(await marked(), lie.length);
      expect((await store.summary(at(14, 0))).fixes, before + 21);
    });

    test('undoing keeps a place that was there before, and its name', () async {
      final seg = Segmenter();
      final day = still(airport, at(14, 6), min * 10); // A real visit.
      day.addAll(drive(airport, campus, after(day)));
      day.addAll(still(campus, after(day), min * 60));
      await record(seg, day);
      await store.renamePlace(1, 'Airport');
      final lie = wrong(day.last.time.add(min * 5), min * 30);
      await record(seg, [...lie, ...still(campus, after(lie), min * 10)]);
      final data = await store.learnData();
      expect([for (final p in data.places) (p.name, p.visits)], [('Airport', 1), (null, 1)]);
      expect(data.visits, hasLength(2));
    });

    test('an old first location is marked, not learned from', () async {
      const california = (37.4220, -122.0841);
      final seg = Segmenter();
      final old = wrong(at(13, 23, 59), Duration.zero, at: california).single;
      await record(seg, [old, ...still(campus, at(14, 0), min * 20)]);
      expect(await marked(), 1);
      final data = await store.learnData();
      expect(data.places, hasLength(1));
      expect(data.daysRecorded, 1);
    });

    test('locations recorded before this version are believed', () async {
      final path = p.join(tmp.path, 'v10.db');
      final v10 = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 10, onCreate: TripStore.onCreate),
      );
      await v10.insert('fixes', still(campus, at(14, 9), Duration.zero).single.toRow());
      await v10.close();
      final upgraded = await openCurrent(path);
      addTearDown(upgraded.close);
      final old = TripStore.forDatabase(upgraded);
      expect(await old.lastPosition(), isNotNull);
      expect(await old.locationUnsure(), isFalse);
      expect((await old.summary(at(14, 0))).fixes, 1);
      expect((await upgraded.query('fixes')).single['suspect'], 0);
    });
  });
}
