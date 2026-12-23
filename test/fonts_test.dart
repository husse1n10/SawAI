// The fonts come with the app. Downloading them would contact Google on the
// first start, before the driver turned anything on.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/theme/app_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every weight the app uses is bundled, in both languages', () async {
    final used = {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart'))
          for (final m in RegExp(r'FontWeight\.w(\d00)').allMatches(f.readAsStringSync()))
            int.parse(m.group(1)!),
    };
    expect(used, isNotEmpty);

    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<Object?>;
    final bundled = {
      for (final family in manifest.cast<Map<String, Object?>>())
        family['family']! as String: {
          for (final font in (family['fonts']! as List<Object?>).cast<Map<String, Object?>>())
            font['weight'] as int? ?? 400: font['asset']! as String,
        },
    };
    for (final arabic in [false, true]) {
      final style = AppText.font(arabic, 16);
      for (final family in [style.fontFamily!, ...style.fontFamilyFallback!]) {
        expect(bundled[family]?.keys, containsAll(used), reason: family);
        for (final asset in bundled[family]!.values) {
          expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(100000), reason: asset);
        }
      }
    }
  });

  test('nothing in the app can download fonts', () {
    expect(File('pubspec.lock').readAsStringSync(), isNot(contains('google_fonts')));
  });
}
