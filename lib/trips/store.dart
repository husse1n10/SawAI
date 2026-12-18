import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'geo.dart';
import 'segmenter.dart';

/// One row of the day's timeline: a stop or a movement between stops.
sealed class TimelineItem {
  DateTime get start;
}

class StopItem extends TimelineItem {
  StopItem({required this.start, required this.end, required this.lat, required this.lng});

  @override
  final DateTime start;

  /// Null while the phone is still there.
  final DateTime? end;
  final double lat;
  final double lng;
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

/// Encrypted on-device store for raw fixes, stays and trips.
///
/// The SQLCipher key is random, created once, and kept in the Android
/// Keystore through flutter_secure_storage. Nothing leaves the phone except
/// through [exportCsv], which the user starts.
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
      version: 1,
      onCreate: (db, _) async {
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
      },
    );
    return TripStore._(db);
  }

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
    });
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

  /// Writes one CSV per table to a temporary folder and returns the files.
  /// The caller shares them and the OS share sheet decides where they go.
  Future<List<File>> exportCsv() async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'sawai_export'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final files = <File>[];
    for (final table in const ['fixes', 'stays', 'trips']) {
      final rows = await _db.query(table);
      final cols = switch (table) {
        'fixes' => const ['t', 'lat', 'lng', 'acc', 'speed'],
        'stays' => const ['id', 'arrive', 'leave', 'lat', 'lng'],
        _ => const ['id', 'start_t', 'end_t', 'dist', 'max_speed', 'mode', 'from_stay', 'to_stay'],
      };
      final out = StringBuffer()..writeln(cols.join(','));
      for (final r in rows) {
        out.writeln(cols.map((c) => r[c]?.toString() ?? '').join(','));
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
  });
}
