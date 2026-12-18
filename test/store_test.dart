// The real recording path on an unencrypted desktop SQLite:
// fixes → segmenter → store → places → routines.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sawai/learn/places.dart';
import 'package:sawai/learn/routines.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/sim.dart';

late Directory tmp;

Future<Database> openV2(String path) => databaseFactoryFfiNoIsolate.openDatabase(
  path,
  options: OpenDatabaseOptions(
    // Thousands of single inserts; skip the disk sync the phone would do.
    onConfigure: (db) => db.execute('PRAGMA synchronous = OFF'),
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

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() => tmp = Directory.systemTemp.createTempSync('sawai_store_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test(
    'a recorded week becomes places, home, campus and commute routines',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final db = await openV2(p.join(tmp.path, 'week.db'));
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

    final db = await openV2(path);
    addTearDown(db.close);
    final places = await db.query('places', orderBy: 'id');
    expect(places.map((r) => r['visits']), [3, 2]);
    final stays = await db.query('stays', orderBy: 'arrive');
    expect(stays.map((r) => r['place_id']), [1, 2, 1, 2, 1]);
  });

  test('renaming, export quoting and delete all', () async {
    final db = await openV2(p.join(tmp.path, 'names.db'));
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
}
