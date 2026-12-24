import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sawai/ask/redact.dart';
import 'package:sawai/ask/server.dart';
import 'package:sawai/drive/estimator.dart';
import 'package:sawai/drive/google_routes.dart';
import 'package:sawai/learn/learned.dart';
import 'package:sawai/privacy/gate.dart';
import 'package:sawai/privacy/sent.dart';
import 'package:sawai/trips/segmenter.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/sim.dart';

/// Private mode: one gate that every request passes through.
void main() {
  late int reached;
  late http.Client phone;
  setUp(() {
    reached = 0;
    phone = MockClient((_) async {
      reached++;
      return http.Response('{}', 200);
    });
  });

  PrivacyGate gate({required bool private}) =>
      PrivacyGate(inner: phone, isPrivate: () async => private);
  final url = Uri.parse('https://example.test/');

  test('with private mode on, no request gets out', () async {
    final g = gate(private: true);
    await expectLater(g.get(url), throwsA(isA<PrivateModeOn>()));
    await expectLater(g.post(url, body: 'x'), throwsA(isA<PrivateModeOn>()));
    expect(reached, 0);
  });

  test('with private mode off, requests pass', () async {
    expect((await gate(private: false).get(url)).statusCode, 200);
    expect(reached, 1);
  });

  test('turning it on stops the next request of the same client', () async {
    var private = false;
    final g = PrivacyGate(inner: phone, isPrivate: () async => private);
    await g.get(url);
    private = true;
    await expectLater(g.get(url), throwsA(isA<PrivateModeOn>()));
    expect(reached, 1);
  });

  test('if the setting can’t be read, nothing gets out', () async {
    final g = PrivacyGate(inner: phone, isPrivate: () async => throw StateError('no settings'));
    await expectLater(g.get(url), throwsA(isA<PrivateModeOn>()));
    expect(reached, 0);
  });

  test('a question or a download that was stopped isn’t logged as sent', () async {
    final log = <SentRecord>[];
    final server = SawaiServer(
      'https://example.test',
      log: (r) async => log.add(r),
      client: gate(private: true),
    );
    final q = redact('Fuel on the way?', Learned.empty, DateTime(2026, 12, 18, 16));
    expect(await server.parse(q, lang: 'en'), isNull);
    expect(await server.download('offers'), isNull);
    expect(reached, 0);
    expect(log, isEmpty);
  });

  test('drive-time requests that were stopped aren’t logged or stored', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: TripStore.schemaVersion, onCreate: TripStore.onCreate),
    );
    addTearDown(db.close);
    final store = TripStore.forDatabase(db);
    final seg = Segmenter();
    final trip = drive(home, campus, DateTime(2026, 12, 18, 7, 50));
    for (final f in [
      ...stillUntil(home, DateTime(2026, 12, 18, 6), DateTime(2026, 12, 18, 7, 50), every: 60),
      ...trip,
      ...stillUntil(campus, after(trip), DateTime(2026, 12, 18, 12), every: 60),
    ]) {
      await store.apply(seg.add(f));
    }
    expect((await store.learnData()).trips, isNotEmpty, reason: 'a drive to ask about');
    final estimator = Estimator(
      store,
      onlineProviders(gate(private: true), key: 'test-key'),
      osrmGap: Duration.zero,
    );
    expect(await estimator.fillTimeless(), 0);
    expect(reached, 0);
    expect(await store.sentCount(), 0);
    expect(await store.estimates(), isEmpty);
  });

  test('a release build has no server without encryption', () {
    expect(usableServer('https://sawai.test', release: true), isTrue);
    expect(usableServer('http://sawai.test', release: true), isFalse);
    expect(usableServer('', release: false), isFalse);
    expect(usableServer('http://10.0.2.2:8787', release: false), isTrue);
  });

  test('nothing in the app can reach the network around the gate', () {
    final direct = RegExp(
      r'http\.Client\(|IOClient\(|HttpClient\(|\bhttp\.(get|post|put|patch|delete|head|read|readBytes)\(|'
      r'Socket\.connect|WebSocket|NetworkImage|Image\.network|NetworkAssetBundle|launchUrl',
    );
    final found = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && !f.path.replaceAll(r'\', '/').endsWith('privacy/gate.dart'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (direct.hasMatch(line)) '${f.path}:${i + 1}',
    ];
    expect(found, isEmpty);
  });
}
