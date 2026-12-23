import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/trips/open_shared.dart';
import 'package:sawai/trips/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opening the database that the app's screen and the recording service
/// share, when the last screen was closed in the middle of a write.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  setUp(() async => db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath));
  tearDown(() => db.close());

  const wait = Duration(milliseconds: 60);
  const every = Duration(milliseconds: 10);

  test('waits for a write that is still going on, and leaves it alone', () async {
    var tries = 0;
    final opened = await openShared(
      open: () async => ++tries < 3 ? throw TypeError() : db,
      undoAndOpen: () async => fail('undid a write that was about to finish'),
      wait: wait,
      every: every,
    );
    expect(opened, db);
    expect(tries, 3);
  });

  test('undoes a write nobody will finish', () async {
    var undone = 0;
    final opened = await openShared(
      open: () async => throw TypeError(),
      undoAndOpen: () async {
        undone++;
        return db;
      },
      wait: wait,
      every: every,
    );
    expect(opened, db);
    expect(undone, 1);
  });

  test('any other error is passed on at once, and nothing is undone', () async {
    var tries = 0;
    await expectLater(
      openShared(
        open: () async {
          tries++;
          throw StateError('disk full');
        },
        undoAndOpen: () async => fail('undid something after another error'),
        wait: wait,
        every: every,
      ),
      throwsStateError,
    );
    expect(tries, 1);
  });

  test('a failed open is tried again the next time', () async {
    var reads = 0;
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      reads++;
      throw PlatformException(code: 'locked');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await expectLater(TripStore.open(), throwsA(isA<PlatformException>()));
    await expectLater(TripStore.open(), throwsA(isA<PlatformException>()));
    expect(reads, 2);
  });
}
