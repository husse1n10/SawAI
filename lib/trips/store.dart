import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// Only for the rollback in [TripStore._open].
// ignore: implementation_imports
import 'package:sqflite_common/src/open_options.dart' show SqfliteOpenDatabaseOptions;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../drive/compare.dart';
import '../drive/route_time.dart';
import '../home/driving.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/schedule.dart';
import '../learn/shop_habits.dart';
import '../privacy/sent.dart';
import '../privacy/shared_files.dart';
import '../stops/corridor.dart';
import '../stops/offers.dart';
import '../stops/pick.dart';
import '../stops/poi.dart';
import '../stops/prefs.dart';
import '../study/battery.dart';
import '../study/records.dart';
import '../suggest/engine.dart';
import '../suggest/record.dart';
import 'geo.dart';
import 'open_shared.dart';
import 'segmenter.dart';
import 'trust.dart';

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

/// When the phone set off, and from which place.
class Departure {
  const Departure(this.at, {this.from});

  final DateTime at;

  /// Null when it moved while recording was off, so the last stop isn't it.
  final int? from;
}

/// Everything the place and routine finders read.
/// A list downloaded from the SawAI server.
class Pack {
  const Pack(this.body, {required this.fetched, this.etag});

  final String body;
  final DateTime fetched;
  final String? etag;
}

class LearnData {
  const LearnData({
    required this.places,
    required this.visits,
    required this.trips,
    required this.daysRecorded,
    this.schedule = Schedule.none,
    this.nearShops = const {},
    this.kindsOff = const {},
  });

  final List<Place> places;
  final List<Visit> visits;

  /// Drives only: SawAI is about the car.
  final List<TripRecord> trips;
  final int daysRecorded;

  /// The classes the driver typed in, if any.
  final Schedule schedule;

  /// The kinds of shop at each place, the nearest first ([kindsNear]). Empty
  /// without the shop lists.
  final Map<int, List<Category>> nearShops;

  /// What kind of shop each place counts as, from all of [visits].
  Map<int, Category> get shops => shopKinds(nearShops, visits);

  /// Kinds of shop the user asked not to be told about, as `anyShop`.
  final Set<int> kindsOff;
}

/// Encrypted on-device store for raw fixes, stays, trips, places and
/// drive-time estimates.
///
/// The SQLCipher key is random, created once, and kept in the Android
/// Keystore through flutter_secure_storage. The store sends nothing
/// anywhere: data leaves the phone only through [exportCsv], which the user
/// starts, and the online drive-time comparison, which the user turns on and
/// which sends two rounded points per request (see `lib/drive`). Each of
/// those requests is logged in the `sent` table.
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

  /// Opens (or creates) the store. Safe to call repeatedly: after a failure
  /// the next call tries again.
  static Future<TripStore> open() => _opening ??= _open().onError((Object e, StackTrace s) {
    _opening = null;
    Error.throwWithStackTrace(e, s);
  });

  static Future<TripStore> _open() async {
    final key = await _key();
    final path = p.join(await getDatabasesPath(), _fileName);
    final db = await openShared(
      open: () => openDatabase(
        path,
        password: key,
        version: schemaVersion,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      ),
      // The plugin's own options can't ask for the rollback, and the ones
      // that can have no password field, so it goes in as an extra argument.
      undoAndOpen: () => databaseFactory.openDatabase(
        path,
        options: SqfliteOpenDatabaseOptions(
          version: schemaVersion,
          onCreate: onCreate,
          onUpgrade: onUpgrade,
          rollbackActiveTransactionOnOpen: true,
          extraOpenArguments: {'password': key},
        ),
      ),
    );
    return TripStore._(db);
  }

  /// Wraps an already open database (tests use an unencrypted one).
  @visibleForTesting
  TripStore.forDatabase(this._db);

  // ── Schema ──────────────────────────────────────────────────────────

  /// 1: fixes, stays, trips. 2: places, and each stay's place.
  /// 3: online drive-time estimates. 4: suggestions, and places the user
  /// turned suggestions off for. 5: a log of every request sent.
  /// 6: downloaded lists. 7: study sessions and questions. 8: deferred
  /// suggestions, and the need score behind each one. 9: battery samples,
  /// and how long requests and answers took. 10: the class schedule.
  /// 11: which fixes can't be right. 12: suggestions for a kind of shop.
  static const schemaVersion = 12;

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
    if (from < 4 && to >= 4) {
      await db.execute(
        'CREATE TABLE suggestions(id INTEGER PRIMARY KEY AUTOINCREMENT, made_at INTEGER NOT NULL, '
        'at_place INTEGER NOT NULL, stop_place INTEGER NOT NULL, dest_place INTEGER NOT NULL, '
        'depart_at INTEGER NOT NULL, arrive_at INTEGER NOT NULL, promised_at INTEGER NOT NULL, '
        'dwell_s INTEGER NOT NULL, extra_s INTEGER, weekdays TEXT NOT NULL, response TEXT, '
        'useful INTEGER)',
      );
      await db.execute('CREATE INDEX suggestions_made ON suggestions(made_at)');
      await db.execute('ALTER TABLE places ADD COLUMN no_suggest INTEGER NOT NULL DEFAULT 0');
    }
    if (from < 5 && to >= 5) {
      await db.execute(
        'CREATE TABLE sent(id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, '
        'service TEXT NOT NULL, payload TEXT NOT NULL, ok INTEGER NOT NULL, '
        'from_place INTEGER, to_place INTEGER)',
      );
      await db.execute('CREATE INDEX sent_at ON sent(at)');
    }
    if (from < 6 && to >= 6) {
      // Lists downloaded from the SawAI server: the same for everyone.
      await db.execute(
        'CREATE TABLE packs(name TEXT PRIMARY KEY, fetched INTEGER NOT NULL, etag TEXT, '
        'body TEXT NOT NULL)',
      );
    }
    if (from < 7 && to >= 7) {
      // For the study: each run of the recording service, and questions
      // asked in study mode (redacted text only).
      await db.execute(
        'CREATE TABLE sessions(id INTEGER PRIMARY KEY AUTOINCREMENT, start INTEGER NOT NULL, '
        'stop INTEGER, by_system INTEGER NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE asks(id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, '
        'redacted TEXT NOT NULL, ask TEXT NOT NULL, source TEXT NOT NULL, helped INTEGER)',
      );
    }
    if (from < 8 && to >= 8) {
      await db.execute('ALTER TABLE suggestions ADD COLUMN held INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE suggestions ADD COLUMN need REAL');
    }
    if (from < 9 && to >= 9) {
      // For the study: the battery every few minutes while recording.
      await db.execute(
        'CREATE TABLE battery(t INTEGER PRIMARY KEY, percent INTEGER NOT NULL, '
        'plugged INTEGER NOT NULL, still INTEGER NOT NULL)',
      );
      await db.execute('ALTER TABLE sent ADD COLUMN took_ms INTEGER');
      await db.execute('ALTER TABLE asks ADD COLUMN took_ms INTEGER');
    }
    if (from < 10 && to >= 10) {
      // Weekly classes, typed in by the driver. Times are minutes after
      // midnight; since is when the row was entered or last changed.
      await db.execute(
        'CREATE TABLE classes(id INTEGER PRIMARY KEY AUTOINCREMENT, weekday INTEGER NOT NULL, '
        'start_min INTEGER NOT NULL, end_min INTEGER NOT NULL, since INTEGER NOT NULL)',
      );
    }
    if (from < 11 && to >= 11) {
      // Locations the phone can't have been at: kept, but never learned from.
      await db.execute('ALTER TABLE fixes ADD COLUMN suspect INTEGER NOT NULL DEFAULT 0');
    }
    if (from < 12 && to >= 12) {
      // For a kind of shop, stop_place holds its [anyShop], and these the shop
      // that was named. kinds_off: the kinds the user doesn't want suggested.
      for (final column in const [
        'shop_id INTEGER',
        'shop_name TEXT',
        'shop_name_ar TEXT',
        'shop_lat REAL',
        'shop_lng REAL',
        'shop_along_m REAL',
      ]) {
        await db.execute('ALTER TABLE suggestions ADD COLUMN $column');
      }
      await db.execute('CREATE TABLE kinds_off(kind INTEGER PRIMARY KEY)');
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
    // Absent while upgrading from before version 4.
    noSuggest: (r['no_suggest'] as int? ?? 0) == 1,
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

  /// [suspect]: the phone can't really have been there.
  Future<void> addFix(Fix f, {bool suspect = false}) => _db.insert('fixes', {
    ...f.toRow(),
    'suspect': suspect ? 1 : 0,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  /// For after Android closed SawAI and started it again: goes on with the
  /// stop or drive the phone was in, from what was recorded.
  Future<Segmenter> goOn(DateTime now) async {
    final last = await lastSeen();
    // The clock was set back: nothing would come after what was recorded.
    if (last != null && !last.time.isBefore(now)) return Segmenter();
    final began = await _began();
    final rows = await _db.query('stays', orderBy: 'arrive DESC', limit: 1);
    final row = rows.firstOrNull;
    final arrive = row?['arrive'] as int?, leave = row?['leave'] as int?;
    // One from an earlier recording: nobody saw how the phone got from there
    // to where this one began.
    final stay = row == null || (leave != null && leave < began)
        ? null
        : (Stay(
            arrive: DateTime.fromMillisecondsSinceEpoch(arrive!),
            lat: row['lat']! as double,
            lng: row['lng']! as double,
          )..id = row['id']! as int);
    final seg = Segmenter(lastSeen: last);
    final events = seg.goOn(
      stay,
      await _believed(stay == null ? began : math.max(began, leave ?? arrive!)),
    );
    // The recording was ended properly while parked there. That stop goes on
    // once the phone turns out to be there still.
    if (leave != null && stay != null && seg.currentStay == stay) return Segmenter(lastSeen: last);
    await apply(events);
    return seg;
  }

  /// When the driver started recording. Android starting it again goes on with
  /// the same recording.
  Future<int> _began() async {
    final r = await _db.rawQuery('SELECT MAX(start) AS began FROM sessions WHERE by_system = 0');
    return r.single['began'] as int? ?? 0;
  }

  /// The usable locations since [ms], oldest first.
  Future<List<Fix>> _believed(int ms) async => [
    for (final r in await _db.query(
      'fixes',
      where: 't >= ? AND suspect = 0 AND acc <= ?',
      whereArgs: [ms, Segmenter.usableM],
      orderBy: 't',
    ))
      Fix.fromRow(r),
  ];

  /// Checks a fix, stores it, and saves what [seg] made of it.
  Future<List<SegmentEvent>> record(Segmenter seg, Fix f) async {
    final events = seg.add(f);
    await addFix(f, suspect: seg.unsureSince != null);
    await apply(events);
    return events;
  }

  /// Stores a newly confirmed stay and returns its id.
  ///
  /// When [mergeIfClose] is set and the last stay is the same place, left
  /// less than 30 minutes ago (or never closed), that stay is reopened
  /// instead. This covers the service restarting and short GPS gaps without
  /// splitting one visit in two. Otherwise nothing before it stays open.
  Future<int> openStay(Stay s, {required bool mergeIfClose}) async {
    if (mergeIfClose) {
      final last = await _lastStay();
      if (last != null && _continues(last, s)) {
        final id = last['id']! as int;
        await _db.update('stays', {'leave': null}, where: 'id = ?', whereArgs: [id]);
        return id;
      }
    }
    await closeOpenStays(before: s.arrive);
    return _addStay(s, await _assignPlace(_db, s.lat, s.lng));
  }

  /// Stores where the phone was when recording began, if that is a place SawAI
  /// knows, and returns its id. The phone left before it could be confirmed as
  /// a stay, so nothing new is learned from it, but the drive starts there.
  ///
  /// Already on the road at the first location ([still] is false), it may just
  /// be passing by. Then only the place it was last at counts.
  Future<int?> leaveStart(Stay s, {required bool still}) async {
    final last = await _lastStay();
    if (last != null && _continues(last, s)) {
      final id = last['id']! as int;
      await closeStay(s..id = id, s.leave!);
      return id;
    }
    final places = [for (final r in await _db.query('places')) _placeFrom(r)];
    final place = nearestPlace(places, s.lat, s.lng)?.id;
    if (place == null || !still && last?['place_id'] != place) return null;
    await closeOpenStays(before: s.arrive);
    await _db.rawUpdate('UPDATE places SET visits = visits + 1 WHERE id = ?', [place]);
    return _addStay(s, place);
  }

  Future<Map<String, Object?>?> _lastStay() async =>
      (await _db.query('stays', orderBy: 'id DESC', limit: 1)).firstOrNull;

  /// Whether [s] is the same visit as the stored stay [last].
  static bool _continues(Map<String, Object?> last, Stay s) {
    final leave = last['leave'] as int?;
    return _near(last['lat']! as double, last['lng']! as double, s.lat, s.lng) &&
        (leave == null ||
            s.arrive.millisecondsSinceEpoch - leave <= const Duration(minutes: 30).inMilliseconds);
  }

  Future<int> _addStay(Stay s, int place) => _db.insert('stays', {
    'arrive': s.arrive.millisecondsSinceEpoch,
    'leave': s.leave?.millisecondsSinceEpoch,
    'lat': s.lat,
    'lng': s.lng,
    'place_id': place,
  });

  /// Close enough to be the same place.
  static bool _near(double lat1, double lng1, double lat2, double lng2) =>
      distanceM(lat1, lng1, lat2, lng2) <= 150;

  /// Ends every stay left open, when the phone was last seen there.
  ///
  /// A stay is left open when the phone closes SawAI without warning: a dead
  /// battery, a restart, an update. Open, it would count until today, and a
  /// single stop at campus could become "home".
  Future<void> closeOpenStays({DateTime? before}) => _db.rawUpdate(
    'UPDATE stays SET leave = COALESCE((SELECT MAX(f.t) FROM fixes f '
    'WHERE f.suspect = 0 AND f.t >= stays.arrive AND f.t < ? '
    'AND f.t < COALESCE((SELECT MIN(n.arrive) FROM stays n WHERE n.arrive > stays.arrive), ?) '
    // Within about 165 m: the next drive's points are not there.
    'AND ABS(f.lat - stays.lat) < 0.0015 AND ABS(f.lng - stays.lng) < 0.0018), arrive) '
    'WHERE leave IS NULL',
    [before?.millisecondsSinceEpoch ?? _farFuture, _farFuture],
  );

  static const _farFuture = 1 << 52;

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
        case StartLeft(:final stay, :final still):
          stay.id = await leaveStart(stay, still: still);
        case TripEnded(:final trip):
          await addTrip(trip);
        case NeverLeft():
          await _undo(e);
        case TrustChanged(:final from, :final to, :final believed):
          await _db.update(
            'fixes',
            {'suspect': believed ? 0 : 1},
            where: 't >= ? AND t <= ?',
            whereArgs: [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
          );
      }
    }
  }

  /// Removes the stops and trips of a move that never happened, and goes on
  /// with the stop before it.
  Future<void> _undo(NeverLeft e) => _db.transaction((tx) async {
    final from = e.from.millisecondsSinceEpoch;
    await tx.delete('trips', where: 'end_t >= ?', whereArgs: [from]);
    final places = {
      for (final r in await tx.query('stays', where: 'arrive >= ?', whereArgs: [from]))
        r['place_id'],
    };
    await tx.delete('stays', where: 'arrive >= ?', whereArgs: [from]);
    await tx.update('stays', {'leave': from}, where: 'leave IS NULL');
    await tx.update('stays', {'leave': null}, where: 'id = ?', whereArgs: [e.stay?.id]);
    for (final id in places) {
      await tx.rawUpdate(
        'UPDATE places SET visits = (SELECT COUNT(*) FROM stays WHERE place_id = places.id) '
        'WHERE id = ?',
        [id],
      );
      await tx.delete('places', where: 'id = ? AND visits = 0 AND name IS NULL', whereArgs: [id]);
    }
    await tx.update(
      'fixes',
      {'suspect': 1},
      where: 't >= ? AND t <= ?',
      whereArgs: [from, e.to.millisecondsSinceEpoch],
    );
  });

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

  Future<void> logSent(SentRecord r) => _db.insert('sent', {
    'at': r.at.millisecondsSinceEpoch,
    'service': r.service,
    'payload': r.payload,
    'ok': r.ok ? 1 : 0,
    'from_place': r.fromPlace,
    'to_place': r.toPlace,
    'took_ms': r.took?.inMilliseconds,
  });

  /// [held]: deferred, so it only waits on Home.
  Future<int> addSuggestion(Suggestion s, DateTime madeAt, {bool held = false}) {
    int ms(DateTime t) => t.millisecondsSinceEpoch;
    return _db.insert('suggestions', {
      'made_at': ms(madeAt),
      'at_place': s.at,
      'stop_place': s.stop,
      'dest_place': s.dest,
      'depart_at': ms(s.departAt),
      'arrive_at': ms(s.arriveAt),
      'promised_at': ms(s.promised),
      'dwell_s': s.dwell.inSeconds,
      'extra_s': s.extra?.inSeconds,
      'weekdays': (s.weekdays.toList()..sort()).join(' '),
      'held': held ? 1 : 0,
      'need': s.need,
      if (s.shop case final shop?) ...{
        'shop_id': shop.poi.id,
        'shop_name': shop.poi.name,
        'shop_name_ar': shop.poi.nameAr,
        'shop_lat': shop.poi.lat,
        'shop_lng': shop.poi.lng,
        'shop_along_m': shop.alongM,
      },
    });
  }

  /// "Don't suggest this place" also turns the place off for suggestions, and
  /// "Don't suggest cafés" the kind.
  Future<void> respondSuggestion(int id, SuggestionResponse response) => _db.transaction((
    tx,
  ) async {
    await tx.update('suggestions', {'response': response.name}, where: 'id = ?', whereArgs: [id]);
    if (response == SuggestionResponse.never) {
      await tx.rawUpdate(
        'UPDATE places SET no_suggest = 1 WHERE id = '
        '(SELECT stop_place FROM suggestions WHERE id = ?)',
        [id],
      );
      await tx.rawInsert(
        'INSERT OR IGNORE INTO kinds_off(kind) '
        'SELECT stop_place FROM suggestions WHERE id = ? AND stop_place < 0',
        [id],
      );
    }
  });

  Future<void> rateSuggestion(int id, {required bool useful}) =>
      _db.update('suggestions', {'useful': useful ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  /// [stop]: a place, or a kind of shop ([anyShop]).
  Future<void> allowSuggestions(int stop) => kindOfShop(stop) == null
      ? _db.update('places', {'no_suggest': 0}, where: 'id = ?', whereArgs: [stop])
      : _db.delete('kinds_off', where: 'kind = ?', whereArgs: [stop]);

  // ── Reads (UI) ──────────────────────────────────────────────────────

  Future<DaySummary> summary(DateTime since) async {
    final ms = since.millisecondsSinceEpoch;
    int count(List<Map<String, Object?>> r) => (r.single.values.first as int?) ?? 0;
    final fixes = count(
      await _db.rawQuery('SELECT COUNT(*) FROM fixes WHERE t >= ? AND suspect = 0', [ms]),
    );
    final stops = count(
      await _db.rawQuery(
        'SELECT COUNT(*) FROM stays WHERE arrive >= ? OR leave IS NULL OR leave >= ?',
        [ms, ms],
      ),
    );
    final drives = count(
      await _db.rawQuery("SELECT COUNT(*) FROM trips WHERE start_t >= ? AND mode = 'drive'", [ms]),
    );
    final last = await lastSeen();
    return DaySummary(fixes: fixes, stops: stops, drives: drives, lastFix: last?.time);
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
      "SELECT COUNT(DISTINCT date(t / 1000, 'unixepoch', 'localtime')) AS n FROM fixes "
      'WHERE suspect = 0',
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
      schedule: await schedule(),
      nearShops: kindsNear(places, (await shops()).values.expand((l) => l)),
      kindsOff: {for (final r in await _db.query('kinds_off')) r['kind']! as int},
    );
  }

  Future<Schedule> schedule() async => Schedule([
    for (final r in await _db.query('classes', orderBy: 'id'))
      ClassTime(
        id: r['id']! as int,
        weekday: r['weekday']! as int,
        start: r['start_min']! as int,
        end: r['end_min']! as int,
        since: DateTime.fromMillisecondsSinceEpoch(r['since']! as int),
      ),
  ]);

  /// Adds [c], or changes the class with its id. The same class twice stays
  /// one, and saving it unchanged keeps what was learned since it was entered.
  Future<void> saveClass(ClassTime c) => _db.transaction((tx) async {
    final id = c.id;
    final same = await tx.query(
      'classes',
      columns: ['id'],
      where: 'weekday = ? AND start_min = ? AND end_min = ?',
      whereArgs: [c.weekday, c.start, c.end],
    );
    if (same.isNotEmpty) {
      if (id != null && same.every((r) => r['id'] != id)) {
        await tx.delete('classes', where: 'id = ?', whereArgs: [id]);
      }
      return;
    }
    final row = {
      'weekday': c.weekday,
      'start_min': c.start,
      'end_min': c.end,
      'since': c.since.millisecondsSinceEpoch,
    };
    if (id == null) {
      await tx.insert('classes', row);
    } else {
      await tx.update('classes', row, where: 'id = ?', whereArgs: [id]);
    }
  });

  Future<void> removeClass(int id) => _db.delete('classes', where: 'id = ?', whereArgs: [id]);

  Future<void> removeClasses() => _db.delete('classes');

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

  /// Requests that left the phone, newest first. [limit] null for all.
  Future<List<SentRecord>> sent({int? limit = 50}) async => [
    for (final r in await _db.query('sent', orderBy: 'at DESC, id DESC', limit: limit))
      SentRecord(
        id: r['id']! as int,
        at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
        service: r['service']! as String,
        payload: r['payload']! as String,
        ok: r['ok'] == 1,
        fromPlace: r['from_place'] as int?,
        toPlace: r['to_place'] as int?,
        took: _took(r),
      ),
  ];

  /// Keeps a list downloaded from the SawAI server, as it came.
  Future<void> savePack(String name, String body, {String? etag, required DateTime at}) =>
      _db.insert('packs', {
        'name': name,
        'fetched': at.millisecondsSinceEpoch,
        'etag': etag,
        'body': body,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// The server said the list hasn't changed.
  Future<void> touchPack(String name, DateTime at) => _db.update(
    'packs',
    {'fetched': at.millisecondsSinceEpoch},
    where: 'name = ?',
    whereArgs: [name],
  );

  Future<Pack?> pack(String name) async {
    final rows = await _db.query('packs', where: 'name = ?', whereArgs: [name]);
    if (rows.isEmpty) return null;
    final r = rows.single;
    return Pack(
      r['body']! as String,
      fetched: DateTime.fromMillisecondsSinceEpoch(r['fetched']! as int),
      etag: r['etag'] as String?,
    );
  }

  static const offersPack = 'offers';
  static String shopPack(Category c) => 'pois/${c.name}';

  /// The downloaded shop lists. A kind that isn't there is left out.
  ///
  /// Read for every decision, so they are kept until a list changes. The
  /// recording service has its own copy of this store: it asks the database.
  Future<Map<Category, List<Poi>>> shops() async {
    final rows = await _db.query('packs', columns: ['name', 'fetched'], orderBy: 'name');
    final stamp = [for (final r in rows) '${r['name']} ${r['fetched']}'].join(',');
    if (stamp == _shopsStamp) return _shops;
    final out = <Category, List<Poi>>{};
    for (final c in Category.values) {
      final p = await pack(shopPack(c));
      if (p == null) continue;
      try {
        final list = (jsonDecode(p.body) as Map<String, Object?>)['pois']! as List<Object?>;
        out[c] = [for (final j in list) Poi.fromJson(c, j! as Map<String, Object?>)];
      } catch (_) {}
    }
    _shopsStamp = stamp;
    return _shops = out;
  }

  String? _shopsStamp;
  Map<Category, List<Poi>> _shops = const {};

  /// The downloaded offers.
  Future<List<Offer>> offers() async {
    final p = await pack(offersPack);
    if (p == null) return const [];
    try {
      final list = (jsonDecode(p.body) as Map<String, Object?>)['offers']! as List<Object?>;
      return [for (final o in list) Offer.fromJson(o! as Map<String, Object?>)];
    } catch (_) {
      return const [];
    }
  }

  /// Names the shop when [s] is about a kind of shop ([pickShop]). Null when
  /// there is none to name.
  Future<Suggestion?> nameShop(
    Suggestion s, {
    required LearnData data,
    required Learned learned,
    required List<Estimate> estimates,
    required DateTime now,
    required int? homeBy,
    required StopPrefs prefs,
  }) async {
    final kind = kindOfShop(s.stop);
    if (kind == null) return s;
    return pickShop(
      s,
      path: await roadBetween(data.trips, s.at, s.dest),
      pois: (await shops())[kind] ?? const [],
      offers: await offers(),
      places: data.places,
      kinds: learned.kinds,
      visits: data.visits,
      now: now,
      prefs: prefs,
      direct: driveLeg(
        s.at,
        s.dest,
        s.departAt,
        trips: data.trips,
        estimates: estimates,
        comparison: DriveComparison.from(data.trips, estimates),
      ),
      goal: goalFor(
        s.dest,
        s.departAt,
        kinds: learned.kinds,
        homeBy: homeBy,
        schedule: data.schedule,
      ),
    );
  }

  /// The road of the drive that [latestWay] finds. Empty without one.
  Future<List<LatLng>> roadBetween(List<TripRecord> trips, int from, int to) async {
    final way = latestWay(trips, from, to);
    return way == null ? const [] : thinPath(await fixesBetween(way.start, way.end));
  }

  /// The fixes recorded between [start] and [end]: one drive's path, without
  /// the ones that can't be right.
  Future<List<Fix>> fixesBetween(DateTime start, DateTime end) async => [
    for (final r in await _db.query(
      'fixes',
      where: 't >= ? AND t <= ? AND suspect = 0',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      orderBy: 't',
    ))
      Fix.fromRow(r),
  ];

  /// The last fix that can be right.
  Future<Fix?> lastSeen() async {
    final rows = await _db.query('fixes', where: 'suspect = 0', orderBy: 't DESC', limit: 1);
    return rows.isEmpty ? null : Fix.fromRow(rows.single);
  }

  /// Where the phone was last.
  Future<LatLng?> lastPosition() async {
    final f = await lastSeen();
    return f == null ? null : LatLng(f.lat, f.lng);
  }

  /// The phone's location can't have been right for a while now, so where it
  /// is isn't known.
  Future<bool> locationUnsure() async {
    final rows = await _db.query('fixes', orderBy: 't DESC', limit: 1);
    if (rows.isEmpty || rows.single['suspect'] == 0) return false;
    final good = await lastSeen();
    return good == null || Fix.fromRow(rows.single).time.difference(good.time) >= unsureAfter;
  }

  /// How many requests left the phone since [since] (ever, if null).
  Future<int> sentCount({DateTime? since}) async {
    final r = await _db.rawQuery(
      since == null ? 'SELECT COUNT(*) FROM sent' : 'SELECT COUNT(*) FROM sent WHERE at >= ?',
      [if (since != null) since.millisecondsSinceEpoch],
    );
    return (r.single.values.first as int?) ?? 0;
  }

  /// Newest first.
  Future<List<SuggestionRecord>> suggestions({DateTime? since}) async {
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    final rows = await _db.query(
      'suggestions',
      where: since == null ? null : 'made_at >= ?',
      whereArgs: since == null ? null : [since.millisecondsSinceEpoch],
      orderBy: 'made_at DESC',
    );
    return [
      for (final r in rows)
        SuggestionRecord(
          id: r['id']! as int,
          madeAt: at(r['made_at']),
          at: r['at_place']! as int,
          stop: r['stop_place']! as int,
          dest: r['dest_place']! as int,
          departAt: at(r['depart_at']),
          arriveAt: at(r['arrive_at']),
          promised: at(r['promised_at']),
          dwell: Duration(seconds: r['dwell_s']! as int),
          extra: r['extra_s'] == null ? null : Duration(seconds: r['extra_s']! as int),
          weekdays: {for (final d in (r['weekdays']! as String).split(' ')) int.parse(d)},
          response: r['response'] == null
              ? null
              : SuggestionResponse.values.byName(r['response']! as String),
          useful: r['useful'] == null ? null : r['useful'] == 1,
          held: r['held'] == 1,
          need: (r['need'] as num?)?.toDouble(),
          shop: _shopFrom(r),
        ),
    ];
  }

  static ShopStop? _shopFrom(Map<String, Object?> r) {
    final id = r['shop_id'] as int?, kind = kindOfShop(r['stop_place']! as int);
    if (id == null || kind == null) return null;
    return ShopStop(
      Poi(
        id: id,
        category: kind,
        lat: r['shop_lat']! as double,
        lng: r['shop_lng']! as double,
        name: r['shop_name'] as String?,
        nameAr: r['shop_name_ar'] as String?,
      ),
      alongM: r['shop_along_m']! as double,
    );
  }

  /// The departure since the last stop. Null while the phone is there, or
  /// hasn't been seen moving since.
  ///
  /// A stop also ends when recording is stopped, when the phone closes SawAI
  /// and when location is switched off, so its end doesn't mean it was left.
  Future<Departure?> departure() async {
    final stays = await _db.query('stays', orderBy: 'arrive DESC', limit: 1);
    if (stays.isEmpty || stays.single['leave'] == null) return null;
    final stay = stays.single;
    final ended = stay['leave']! as int;
    final began = await _began();
    final fixes = await _believed(math.max(ended, began));
    if (fixes.isEmpty) return null;

    var lat = stay['lat']! as double, lng = stay['lng']! as double;
    var from = stay['place_id'] as int?;
    // Moved while recording was off: it may be parked where it is now.
    if (ended < began && !_near(lat, lng, fixes.first.lat, fixes.first.lng)) {
      lat = fixes.first.lat;
      lng = fixes.first.lng;
      from = null;
    }
    var at = DateTime.fromMillisecondsSinceEpoch(ended);
    for (final f in fixes) {
      if (!_near(lat, lng, f.lat, f.lng)) return Departure(at, from: from);
      at = f.time;
    }
    return null;
  }

  /// Since when somebody has been driving ([isDriving]). Null when nobody is.
  Future<DateTime?> drivingSince(DateTime now) async {
    var since = (await departure())?.at;
    // Recording began on the road, before any stop was known.
    if (since == null) {
      if ((await _db.query('stays', limit: 1)).isNotEmpty) return null;
      since = DateTime.fromMillisecondsSinceEpoch(await _began());
    }
    final fixes = await _believed(since.millisecondsSinceEpoch);
    return isDriving(fixes, now) ? since : null;
  }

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
    final dir = Directory(p.join((await getTemporaryDirectory()).path, exportFolder));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final files = <File>[];
    for (final table in const [
      'fixes',
      'stays',
      'trips',
      'places',
      'estimates',
      'suggestions',
      'sent',
      'classes',
    ]) {
      final rows = await _db.query(table);
      final cols = switch (table) {
        'fixes' => const ['t', 'lat', 'lng', 'acc', 'speed', 'suspect'],
        'stays' => const ['id', 'arrive', 'leave', 'lat', 'lng', 'place_id'],
        'places' => const ['id', 'lat', 'lng', 'visits', 'name', 'no_suggest'],
        'classes' => const ['id', 'weekday', 'start_min', 'end_min', 'since'],
        'sent' => const [
          'id',
          'at',
          'service',
          'payload',
          'ok',
          'from_place',
          'to_place',
          'took_ms',
        ],
        'suggestions' => const [
          'id',
          'made_at',
          'at_place',
          'stop_place',
          'dest_place',
          'depart_at',
          'arrive_at',
          'promised_at',
          'dwell_s',
          'extra_s',
          'weekdays',
          'response',
          'useful',
          'held',
          'need',
          'shop_id',
          'shop_name',
        ],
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

  // ── Study ─────────────────────────────────────────────────────────

  /// The recording service started. If Android restarted it by itself, a stay
  /// left open may still be going on: [openStay] finds out.
  Future<void> startSession(DateTime at, {required bool bySystem}) async {
    if (!bySystem) await closeOpenStays();
    await _db.insert('sessions', {
      'start': at.millisecondsSinceEpoch,
      'by_system': bySystem ? 1 : 0,
    });
  }

  /// The recording service stopped normally.
  Future<void> stopSession(DateTime at) => _db.rawUpdate(
    'UPDATE sessions SET stop = ? WHERE id = (SELECT max(id) FROM sessions) AND stop IS NULL',
    [at.millisecondsSinceEpoch],
  );

  Future<List<Session>> sessions() async => [
    for (final r in await _db.query('sessions', orderBy: 'start'))
      Session(
        start: DateTime.fromMillisecondsSinceEpoch(r['start']! as int),
        stop: switch (r['stop']) {
          final int t => DateTime.fromMillisecondsSinceEpoch(t),
          _ => null,
        },
        bySystem: r['by_system'] == 1,
      ),
  ];

  /// When every fix was taken, oldest first.
  Future<List<DateTime>> fixTimes() async => [
    for (final r in await _db.query('fixes', columns: ['t'], orderBy: 't'))
      DateTime.fromMillisecondsSinceEpoch(r['t']! as int),
  ];

  Future<int> logAsk(AskRecord a) => _db.insert('asks', {
    'at': a.at.millisecondsSinceEpoch,
    'redacted': a.redacted,
    'ask': a.ask,
    'source': a.source.name,
    'took_ms': a.took?.inMilliseconds,
  });

  Future<void> rateAsk(int id, {required bool helped}) =>
      _db.update('asks', {'helped': helped ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<List<AskRecord>> asks() async => [
    for (final r in await _db.query('asks', orderBy: 'at, id'))
      AskRecord(
        id: r['id']! as int,
        at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
        redacted: r['redacted']! as String,
        ask: r['ask']! as String,
        source: AskSource.values.byName(r['source']! as String),
        helped: switch (r['helped']) {
          1 => true,
          0 => false,
          _ => null,
        },
        took: _took(r),
      ),
  ];

  static Duration? _took(Map<String, Object?> r) => switch (r['took_ms']) {
    final int ms => Duration(milliseconds: ms),
    _ => null,
  };

  /// One sample per moment: a second one for the same moment is dropped.
  Future<void> addBattery(BatterySample s) => _db.insert('battery', {
    't': s.at.millisecondsSinceEpoch,
    'percent': s.percent,
    'plugged': s.plugged ? 1 : 0,
    'still': s.still ? 1 : 0,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  /// Oldest first.
  Future<List<BatterySample>> battery() async => [
    for (final r in await _db.query('battery', orderBy: 't'))
      BatterySample(
        at: DateTime.fromMillisecondsSinceEpoch(r['t']! as int),
        percent: r['percent']! as int,
        plugged: r['plugged'] == 1,
        still: r['still'] == 1,
      ),
  ];

  Future<void> deleteAll() => _db.transaction((tx) async {
    await tx.delete('fixes');
    await tx.delete('stays');
    await tx.delete('trips');
    await tx.delete('places');
    await tx.delete('estimates');
    await tx.delete('suggestions');
    await tx.delete('sent');
    await tx.delete('sessions');
    await tx.delete('asks');
    await tx.delete('battery');
    await tx.delete('classes');
    await tx.delete('kinds_off');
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
