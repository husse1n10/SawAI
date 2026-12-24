import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sawai/privacy/shared_files.dart';

/// Files made for the share sheet are plain text: they must not stay.
void main() {
  late Directory temp;
  final now = DateTime(2026, 12, 24, 15);
  setUp(() => temp = Directory.systemTemp.createTempSync('sawai_shared'));
  tearDown(() => temp.deleteSync(recursive: true));

  File put(String path, {required Duration ago}) => File(p.join(temp.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync('33.81234,35.54321')
    ..setLastModifiedSync(now.subtract(ago));

  test('an export and the share sheet’s own copy go after a while', () async {
    final old = [
      put('sawai_export/sawai_fixes.csv', ago: const Duration(minutes: 16)),
      put('share_plus/sawai_fixes.csv', ago: const Duration(minutes: 16)),
      put('sawai_study_P01.json', ago: const Duration(days: 9)),
    ];
    final other = put('something_else.bin', ago: const Duration(days: 9));
    await clearShared(temp: temp, now: now);
    expect(old.where((f) => f.existsSync()), isEmpty);
    expect(other.existsSync(), isTrue, reason: 'not ours');
  });

  test('one that is just being shared stays: the other app may still read it', () async {
    final f = put('share_plus/sawai_fixes.csv', ago: const Duration(minutes: 2));
    await clearShared(temp: temp, now: now);
    expect(f.existsSync(), isTrue);
  });

  test('“Delete everything” takes it at once', () async {
    final f = put('share_plus/sawai_fixes.csv', ago: Duration.zero);
    final g = put('sawai_export/sawai_places.csv', ago: Duration.zero);
    await clearShared(temp: temp, now: now, all: true);
    expect(f.existsSync() || g.existsSync(), isFalse);
  });

  test('nothing there: nothing happens', () => clearShared(temp: temp, now: now, all: true));
}
