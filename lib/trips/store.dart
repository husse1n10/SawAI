import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../drive/compare.dart';
import '../drive/route_time.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import 'geo.dart';
import 'segmenter.dart';

/// One row of the day's timeline: a stop or a movement between stops.
sealed class TimelineItem {
  DateTime get start;
}

class StopItem extends TimelineItem {
  StopItem({
    required this.start,
    required this.end,
    required this.lat,
    required this.lng,
    this.placeId,
  });

  @override
  final DateTime start;

  /// Null while the phone is still there.
  final DateTime? end;
  final double lat;
  final double lng;
  final int? placeId;
}

class MoveItem extends TimelineItem {
  MoveItem({required this.start, required this.end, required this.distanceM, required this.mode});

  @override
  final DateTime start;
  final DateTime end;
  final double distanceM;
  final TripMode mode;
}

class DaySummary {
  const DaySummary({this.fixes = 0, this.stops = 0, this.drives = 0, this.lastFix});

  final int fixes;
  final int stops;
  final int drives;
  final DateTime? lastFix;
}

/// Everything the place and routine finders read.
class LearnData {
  const LearnData({
    required this.places,
    required this.visits,
    required this.trips,
    required this.daysRecorded,
  });

  final List<Place> places;
  final List<Visit> visits;

  /// Drives only: SawAI is about the car.
  final List<TripRecord> trips;
  final int daysRecorded;
}

/// Encrypted on-device store for raw fixes, stays, trips, places and
/// drive-time estimates.
///
/// The SQLCipher key is random, created once, and kept in the Android
/// Keystore through flutter_secure_storage. The store sends nothing
/// anywhere: data leaves the phone only through [exportCsv], which the user
/// starts, and the online drive-time comparison, which the user turns on and
/// which sends two rounded points per request (see `lib/drive`).
///
/// The UI and the recording service run in two Flutter engines in the same
/// process. The plugin shares one native connection per path between them,
/// so the database is opened once per engine and never closed.
class TripStore {
  TripStore._(this._db);

  final Database _db;

  static const _keyName = 'trip_db_key';
  static const _fileName = 'sawai_trips.db';
  static Future<TripStore>? _opening;

  /// Opens (or creates) the store. Safe to call repeatedly.
  static Future<TripStore> open() => _opening ??= _open();

  static Future<TripStore> _open() async {
    final key = await _key();
    final path = p.join(await getDatabasesPath(), _fileName);
    final db = await openDatabase(
      path,
      password: key,
      version: schemaVersion,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
    );
    return TripStore._(db);
  }

  /// Wraps an already open database (tests use an unencrypted one).
  @visibleForTesting
  TripStore.forDatabase(this._db);

  // ── Schema ──────────────────────────────────────────────────────────

  /// 1: fixes, stays, trips. 2: places, and each stay's place.
  /// 3: online drive-time estimates.
  static const schemaVersion = 3;

  @visibleForTesting
  static Future<void> createV1(Database db) async {
    await db.execute(
      'CREATE TABLE fixes(t INTEGER PRIMARY KEY, lat REAL NOT NULL, '
      'lng REAL NOT NULL, acc REAL NOT NULL, speed REAL NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE stays(id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'arrive INTEGER NOT NULL, leave INTEGER, lat REAL NOT NULL, lng REAL NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE trips(id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'start_t INTEGER NOT NULL, end_t INTEGER NOT NULL, dist REAL NOT NULL, '
      'max_speed REAL NOT NULL, mode TEXT NOT NULL, from_stay INTEGER, to_stay INTEGER)',
    );
    await db.execute('CREATE INDEX stays_arrive ON stays(arrive)');
    await db.execute('CREATE INDEX trips_start ON trips(start_t)');
  }

  /// A new install builds version 1 and upgrades it, so the upgrade path
  /// runs on every install, not only on phones that had version 1.
  static Future<void> onCreate(Database db, int version) async {
    await createV1(db);
    await onUpgrade(db, 1, version);
  }

  static Future<void> onUpgrade(Database db, int from, int to) async {
    if (from < 2 && to >= 2) {
      await db.execute(
        'CREATE TABLE places(id INTEGER PRIMARY KEY AUTOINCREMENT, lat REAL NOT NULL, '
        'lng REAL NOT NULL, visits INTEGER NOT NULL, name TEXT)',
      );
      await db.execute('ALTER TABLE stays ADD COLUMN place_id INTEGER');
      await db.execute('CREATE INDEX stays_place ON stays(place_id)');
      // Stays recorded before places existed get one, oldest first.
      final stays = await db.query('stays', columns: ['id', 'lat', 'lng'], orderBy: 'arrive');
      for (final r in stays) {
        final place = await _assignPlace(db, r['lat']! as double, r['lng']! as double);
        await db.update('stays', {'place_id': place}, where: 'id = ?', whereArgs: [r['id']]);
      }
    }
    if (from < 3 && to >= 3) {
      await db.execute(
        'CREATE TABLE estimates(id INTEGER PRIMARY KEY AUTOINCREMENT, source TEXT NOT NULL, '
        'from_place INTEGER NOT NULL, to_place INTEGER NOT NULL, asked_at INTEGER NOT NULL, '
        'duration_s REAL NOT NULL, distance_m REAL)',
      );
      await db.execute('CREATE INDEX estimates_pair ON estimates(from_place, to_place)');
    }
  }

  /// The place a new stay belongs to: the nearest one, moved slightly
  /// toward this visit, or a new place.
  static Future<int> _assignPlace(DatabaseExecutor db, double lat, double lng) async {
    final places = [for (final r in await db.query('places')) _placeFrom(r)];
    final match = nearestPlace(places, lat, lng);
    if (match == null) {
      return db.insert('places', {'lat': lat, 'lng': lng, 'visits': 1});
    }
    absorbVisit(match, lat, lng);
    await db.update(
      'places',
      {'lat': match.lat, 'lng': match.lng, 'visits': match.visits},
      where: 'id = ?',
      whereArgs: [match.id],
    );
    return match.id;
  }

  static Place _placeFrom(Map<String, Object?> r) => Place(
    id: r['id']! as int,
    lat: r['lat']! as double,
    lng: r['lng']! as double,
    visits: r['visits']! as int,
    name: r['name'] as String?,
  );

  static Future<String> _key() async {
    const storage = FlutterSecureStorage();
    final existing = await storage.read(key: _keyName);
    if (existing != null) return existing;
    final rnd = math.Random.secure();
    final key = base64Url.encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
    await storage.write(key: _keyName, value: key);
    return key;
  }

  // ── Writes (recording service) ──────────────────────────────────────

  Future<void> addFix(Fix f) =>
      _db.insert('fixes', f.toRow(), conflictAlgorithm: ConflictAlgorithm.ignore);

  /// Stores a newly confirmed stay and returns its id.
  ///
  /// When [mergeIfClose] is set and the last stay is the same place, left
  /// less than 30 minutes ago (or never closed), that stay is reopened
  /// instead. This covers the service restarting and short GPS gaps without
  /// splitting one visit in two.
  Future<int> openStay(Stay s, {required bool mergeIfClose}) async {
    if (mergeIfClose) {
      final last = await _db.query('stays', orderBy: 'id DESC', limit: 1);
      if (last.isNotEmpty) {
        final r = last.single;
        final leave = r['leave'] as int?;
        final near = distanceM(r['lat']! as double, r['lng']! as double, s.lat, s.lng) <= 150;
        final recent =
            leave == null ||
            s.arrive.millisecondsSinceEpoch - leave <= const Duration(minutes: 30).inMilliseconds;
        if (near && recent) {
          final id = r['id']! as int;
          await _db.update('stays', {'leave': null}, where: 'id = ?', whereArgs: [id]);
          return id;
        }
      }
    }
    return _db.insert('stays', {
      'arrive': s.arrive.millisecondsSinceEpoch,
      'leave': s.leave?.millisecondsSinceEpoch,
      'lat': s.lat,
      'lng': s.lng,
      'place_id': await _assignPlace(_db, s.lat, s.lng),
    });
  }

  /// Saves what the segmenter reported, in order.
  Future<void> apply(List<SegmentEvent> events) async {
    if (events.isEmpty) return;
    // A stay that ends a real trip is a new visit, never a continuation.
    final hasTrip = events.any((e) => e is TripEnded);
    for (final e in events) {
      switch (e) {
        case StayStarted(:final stay):
          stay.id = await openStay(stay, mergeIfClose: !hasTrip);
        case StayEnded(:final stay):
          await closeStay(stay, stay.leave ?? DateTime.now());
        case TripEnded(:final trip):
          await addTrip(trip);
      }
    }
  }

  Future<void> closeStay(Stay s, DateTime leave) async {
    if (s.id == null) return;
    await _db.update(
      'stays',
      {'leave': leave.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [s.id],
    );
  }

  Future<void> addTrip(Trip t) => _db.insert('trips', {
    'start_t': t.start.millisecondsSinceEpoch,
    'end_t': t.end.millisecondsSinceEpoch,
    'dist': t.distanceM,
    'max_speed': t.maxSpeed,
    'mode': t.mode.name,
    'from_stay': t.from?.id,
    'to_stay': t.to.id,
  });

  Future<void> addEstimate(Estimate e) => _db.insert('estimates', {
    'source': e.source.name,
    'from_place': e.fromPlace,
    'to_place': e.toPlace,
    'asked_at': e.askedAt.millisecondsSinceEpoch,
    'duration_s': e.duration.inMilliseconds / 1000,
    'distance_m': e.distanceM,
  });

  // ── Reads (UI) ──────────────────────────────────────────────────────

  Future<DaySummary> summary(DateTime since) async {
    final ms = since.millisecondsSinceEpoch;
    int count(List<Map<String, Object?>> r) => (r.single.values.first as int?) ?? 0;
    final fixes = count(await _db.rawQuery('SELECT COUNT(*) FROM fixes WHERE t >= ?', [ms]));
    final stops = count(
      await _db.rawQuery(
        'SELECT COUNT(*) FROM stays WHERE arrive >= ? OR leave IS NULL OR leave >= ?',
        [ms, ms],
      ),
    );
    final drives = count(
      await _db.rawQuery("SELECT COUNT(*) FROM trips WHERE start_t >= ? AND mode = 'drive'", [ms]),
    );
    final last = await _db.rawQuery('SELECT MAX(t) FROM fixes');
    final lastMs = last.single.values.first as int?;
    return DaySummary(
      fixes: fixes,
      stops: stops,
      drives: drives,
      lastFix: lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs),
    );
  }

  /// Stops and moves that overlap the period from [since], newest first.
  Future<List<TimelineItem>> timeline(DateTime since) async {
    final ms = since.millisecondsSinceEpoch;
    final stays = await _db.query(
      'stays',
      where: 'arrive >= ? OR leave IS NULL OR leave >= ?',
      whereArgs: [ms, ms],
    );
    final trips = await _db.query('trips', where: 'end_t >= ?', whereArgs: [ms]);
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    final items = <TimelineItem>[
      for (final r in stays)
        StopItem(
          start: at(r['arrive']),
          end: r['leave'] == null ? null : at(r['leave']),
          lat: r['lat']! as double,
          lng: r['lng']! as double,
          placeId: r['place_id'] as int?,
        ),
      for (final r in trips)
        MoveItem(
          start: at(r['start_t']),
          end: at(r['end_t']),
          distanceM: r['dist']! as double,
          mode: TripMode.values.byName(r['mode']! as String),
        ),
    ]..sort((a, b) => b.start.compareTo(a.start));
    return items;
  }

  Future<LearnData> learnData() async {
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    final places = [for (final r in await _db.query('places', orderBy: 'id')) _placeFrom(r)];
    final drives = await _db.rawQuery(
      'SELECT t.start_t, t.end_t, t.to_stay, f.place_id AS from_place, d.place_id AS to_place '
      'FROM trips t JOIN stays d ON d.id = t.to_stay LEFT JOIN stays f ON f.id = t.from_stay '
      "WHERE t.mode = 'drive' AND d.place_id IS NOT NULL",
    );
    final reachedByCar = {for (final r in drives) r['to_stay']};
    final stays = await _db.query('stays', where: 'place_id IS NOT NULL', orderBy: 'arrive');
    final days = await _db.rawQuery(
      "SELECT COUNT(DISTINCT date(t / 1000, 'unixepoch', 'localtime')) AS n FROM fixes",
    );
    return LearnData(
      places: places,
      visits: [
        for (final r in stays)
          Visit(
            placeId: r['place_id']! as int,
            arrive: at(r['arrive']),
            leave: r['leave'] == null ? null : at(r['leave']),
            byCar: reachedByCar.contains(r['id']),
          ),
      ],
      trips: [
        for (final r in drives)
          TripRecord(
            fromPlace: r['from_place'] as int?,
            toPlace: r['to_place']! as int,
            start: at(r['start_t']),
            end: at(r['end_t']),
          ),
      ],
      daysRecorded: (days.single['n'] as int?) ?? 0,
    );
  }

  Future<List<Estimate>> estimates() async => [
    for (final r in await _db.query('estimates', orderBy: 'asked_at'))
      Estimate(
        source: DriveSource.values.byName(r['source']! as String),
        fromPlace: r['from_place']! as int,
        toPlace: r['to_place']! as int,
        askedAt: DateTime.fromMillisecondsSinceEpoch(r['asked_at']! as int),
        duration: Duration(milliseconds: ((r['duration_s']! as num) * 1000).round()),
        distanceM: (r['distance_m'] as num?)?.toDouble(),
      ),
  ];

  /// The place a stored stay belongs to.
  Future<int?> placeOfStay(int stayId) async {
    final r = await _db.query('stays', columns: ['place_id'], where: 'id = ?', whereArgs: [stayId]);
    return r.isEmpty ? null : r.single['place_id'] as int?;
  }

  /// Empty or null [name] goes back to SawAI's own name for the place.
  Future<void> renamePlace(int id, String? name) => _db.update(
    'places',
    {'name': (name == null || name.trim().isEmpty) ? null : name.trim()},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Writes one CSV per table to a temporary folder and returns the files.
  /// The caller shares them and the OS share sheet decides where they go.
  Future<List<File>> exportCsv() async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'sawai_export'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final files = <File>[];
    for (final table in const ['fixes', 'stays', 'trips', 'places', 'estimates']) {
      final rows = await _db.query(table);
      final cols = switch (table) {
        'fixes' => const ['t', 'lat', 'lng', 'acc', 'speed'],
        'stays' => const ['id', 'arrive', 'leave', 'lat', 'lng', 'place_id'],
        'places' => const ['id', 'lat', 'lng', 'visits', 'name'],
        'estimates' => const [
          'id',
          'source',
          'from_place',
          'to_place',
          'asked_at',
          'duration_s',
          'distance_m',
        ],
        _ => const ['id', 'start_t', 'end_t', 'dist', 'max_speed', 'mode', 'from_stay', 'to_stay'],
      };
      final out = StringBuffer()..writeln(cols.join(','));
      for (final r in rows) {
        out.writeln(cols.map((c) => csvField(r[c])).join(','));
      }
      final f = File(p.join(dir.path, 'sawai_$table.csv'));
      await f.writeAsString(out.toString());
      files.add(f);
    }
    return files;
  }

  Future<void> deleteAll() => _db.transaction((tx) async {
    await tx.delete('fixes');
    await tx.delete('stays');
    await tx.delete('trips');
    await tx.delete('places');
    await tx.delete('estimates');
  });
}

/// One CSV field. Place names are typed by the user, so quote when needed.
@visibleForTesting
String csvField(Object? v) {
  if (v == null) return '';
  final s = v.toString();
  if (!s.contains(RegExp('[",\n\r]'))) return s;
  return '"${s.replaceAll('"', '""')}"';
}
