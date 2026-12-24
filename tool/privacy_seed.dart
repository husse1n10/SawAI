// SawAI with made-up personal records, for tool/privacy_check.py. Never on a
// phone that has real ones: it writes over the same database.
//
// It uses the app's own code for everything that could let a record out, tells
// the script on the PC when to look, and then opens the app as usual.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sawai/ask/server.dart';
import 'package:sawai/drive/estimator.dart';
import 'package:sawai/drive/osrm.dart';
import 'package:sawai/main.dart' as app;
import 'package:sawai/privacy/gate.dart';
import 'package:sawai/privacy/log.dart';
import 'package:sawai/privacy/shared_files.dart';
import 'package:sawai/trips/logger_repo.dart';
import 'package:sawai/trips/logger_service.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../test/support/canary.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  guardLog();
  final files = await getApplicationSupportDirectory();

  /// Tells the script how far this is, and waits until it has looked.
  Future<void> step(String name) async {
    debugPrint('privacy check: $name');
    final go = File('${files.path}/go_$name');
    while (!go.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  final repo = LoggerRepo();
  final store = await TripStore.open();
  final db = await openDatabase('${await getDatabasesPath()}/sawai_trips.db');
  if ((await store.learnData()).places.isEmpty) {
    await db.execute('PRAGMA synchronous = OFF');
    await addCanaries(store, DateTime.now());
  }
  debugPrint('privacy check: secure_delete ${await db.rawQuery('PRAGMA secure_delete')}');
  debugPrint('privacy check: cipher ${await db.rawQuery('PRAGMA cipher_version')}');

  /// Everything that goes online. The drive-time service is the PC's as well.
  Future<void> everything(String server) async {
    for (final q in canaryQuestions) {
      await repo.ask(q, arabic: false);
    }
    await repo.downloadLists();
    final gate = PrivacyGate();
    await Estimator(store, [
      OsrmProvider(gate, baseUrl: server),
    ], osrmGap: Duration.zero).fillTimeless();
    gate.close();
  }

  await repo.setAskOnline(true);
  await repo.setDownloadsOn(true);
  await repo.setOnlineEstimates(true);
  await repo.setPrivateMode(true);
  await step('ready');
  await everything(serverUrl);
  debugPrint('privacy check: logged ${await store.sentCount()}');
  await step('private');

  await repo.setPrivateMode(false);
  await everything(serverUrl);
  debugPrint('privacy check: logged ${await store.sentCount()}');
  await step('online');

  // Every kind of failure: no connection, a refused row, one nobody caught.
  await store.estimates();
  await db.delete('estimates');
  final gate = PrivacyGate();
  await Estimator(store, [
    OsrmProvider(gate, baseUrl: 'http://127.0.0.1:9'),
  ], osrmGap: Duration.zero).fillTimeless();
  try {
    await db.insert('no_such_table', {'lat': canaryAt.$1, 'lng': canaryAt.$2, 'name': canaryPlace});
  } on Object catch (e, st) {
    logProblem('logger', e, st);
  }
  unawaited(Future<void>.error(StateError('no way to $canaryPlace at $canaryAt')));
  await Future<void>.delayed(const Duration(seconds: 1));
  await step('failures');

  await store.exportCsv();
  await step('exported');
  await clearShared(all: true);
  await step('cleared');

  await repo.deleteAll();
  await step('deleted');
  await FlutterForegroundTask.saveData(key: LoggerMsg.onboardedKey, value: true);
  app.main();
}
