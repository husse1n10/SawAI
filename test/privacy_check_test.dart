import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/ask/server.dart';
import 'package:sawai/drive/estimator.dart';
import 'package:sawai/drive/google_routes.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/privacy/gate.dart';
import 'package:sawai/privacy/log.dart';
import 'package:sawai/trips/geo.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/canary.dart';

/// Objective O4 on the computer: made-up personal records go into the real
/// store, every online function is used, and what comes out (requests, Android's
/// log) is searched for them. tool/privacy_check.py does the same on a phone.
void main() {
  late Database db;
  late TripStore store;
  late Learned learned;
  final now = DateTime(2026, 12, 18, 16);

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: TripStore.schemaVersion, onCreate: TripStore.onCreate),
    );
    store = TripStore.forDatabase(db);
    await addCanaries(store, now);
    learned = Learned.from(await store.learnData(), now);
  });
  tearDown(() => db.close());

  /// Every line the app wrote to Android's log while [body] ran.
  Future<List<String>> logged(Future<void> Function() body) async {
    final lines = <String>[];
    final before = debugPrint;
    debugPrint = (m, {wrapWidth}) => lines.add(m ?? '');
    try {
      await runZoned(
        body,
        zoneSpecification: ZoneSpecification(print: (_, _, _, line) => lines.add(line)),
      );
    } finally {
      debugPrint = before;
    }
    return lines;
  }

  test('the records are there to be found', () async {
    final all = [
      for (final t in ['fixes', 'places']) ...await db.query(t),
    ].join('\n');
    expect(canariesIn(all), canaries);
  });

  test('with everything on, no request carries a name or an exact location', () async {
    final requests = <http.Request>[];
    final gate = PrivacyGate(
      isPrivate: () async => false,
      inner: MockClient((r) async {
        requests.add(r);
        return http.Response('{}', 500);
      }),
    );
    final estimator = Estimator(
      store,
      onlineProviders(gate, key: 'test-key'),
      osrmGap: Duration.zero,
    );
    final server = SawaiServer('https://server.test', log: store.logSent, client: gate);
    final stay = (await db.query('stays', orderBy: 'id')).first['id']! as int;
    await logged(() async {
      await estimator.fillTimeless();
      await estimator.atDeparture(stay, now);
      for (final q in canaryQuestions) {
        await server.parse(redact(q, learned, now), lang: 'en');
      }
      await server.download('offers');
      await server.download('pois/pharmacy', etag: '"1"');
    });

    expect(requests.map((r) => r.url.host).toSet(), {
      'router.project-osrm.org',
      'routes.googleapis.com',
      'server.test',
    });
    for (final r in requests) {
      final whole = '${r.method} ${Uri.decodeFull('${r.url}')}\n${r.headers}\n${r.body}';
      expect(r.url.scheme, 'https');
      expect(canariesIn(whole), isEmpty, reason: whole);
      // Three decimals at most: about 100 m.
      expect(RegExp(r'\d\.\d{4,}').hasMatch('${r.url} ${r.body}'), isFalse, reason: whole);
    }
    // And the driver can see each one, failed or not.
    final listed = await store.sent(limit: null);
    expect(listed, hasLength(requests.length));
    expect(listed.every((r) => !r.ok), isTrue);
  });

  group('Android’s log gets no personal data when', () {
    test('a drive-time request fails', () async {
      final gate = PrivacyGate(
        isPrivate: () async => false,
        // What the phone throws without a connection: the address is in it.
        inner: MockClient((r) async => throw http.ClientException('Failed host lookup', r.url)),
      );
      final lines = await logged(
        () => Estimator(
          store,
          onlineProviders(gate, key: 'test-key'),
          osrmGap: Duration.zero,
        ).fillTimeless(),
      );
      expect(lines, isNotEmpty, reason: 'the failure itself is worth a line');
      expect(lines.join('\n'), isNot(matches(RegExp(r'\d\d\.\d{2,}'))));
    });

    test('the database refuses a location', () async {
      Object? error;
      await db.execute('DROP TABLE fixes');
      final fix = Fix(time: now, lat: canaryAt.$1, lng: canaryAt.$2, accuracy: 9, speed: 0);
      try {
        await store.addFix(fix);
      } on Object catch (e) {
        error = e;
      }
      expect(error, isNotNull);
      final lines = await logged(() async => logProblem('logger', error!));
      expect(lines.single, startsWith('SawAI logger: '));
      expect(canariesIn(lines.single), isEmpty);
    });

    test('any other error carries a record', () async {
      final lines = await logged(() async {
        logProblem('ask', StateError('no way to $canaryPlace'), StackTrace.current);
        logProblem('lists', FormatException('bad', '$canaryAt'));
      });
      expect(canariesIn(lines.join('\n')), isEmpty);
      expect(lines.first, contains('StateError'));
    });
  });

  test('nothing else in the app writes to Android’s log', () {
    final direct = RegExp(
      r'\b(debugPrint|print|debugPrintStack|dumpErrorToConsole)\(|\bLog\.[a-z]+\(|println\(',
    );
    final found = [
      for (final dir in ['lib', 'android/app/src/main/kotlin'])
        for (final f in Directory(dir).listSync(recursive: true).whereType<File>())
          if (!f.path.replaceAll(r'\', '/').endsWith('privacy/log.dart') &&
              (f.path.endsWith('.dart') || f.path.endsWith('.kt')))
            for (final (i, line) in f.readAsLinesSync().indexed)
              if (direct.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
    ];
    expect(found, isEmpty);
  });

  test('Android’s backups leave everything out', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml').readAsStringSync();
    for (final way in ['cloud-backup', 'device-transfer']) {
      final part = rules.split('<$way>').last.split('</$way>').first;
      expect(part, isNot(contains('<include')));
      for (final d in ['root', 'file', 'database', 'sharedpref', 'external']) {
        expect(part, contains('<exclude domain="$d" path="." />'), reason: '$way $d');
      }
    }
  });
}
