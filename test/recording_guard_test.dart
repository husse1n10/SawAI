// The reminder that recording stopped is shown by Android while no Flutter
// code runs, so its texts live in res/values and not in strings.dart.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawai/trips/logger_service.dart';

void main() {
  const main = 'android/app/src/main';

  Map<String, String> texts(String folder) => {
    for (final m in RegExp(
      r'<string name="(\w+)">([^<]*)</string>',
    ).allMatches(File('$main/res/$folder/strings.xml').readAsStringSync()))
      m.group(1)!: m.group(2)!,
  };

  test('every text Android shows by itself exists in English and Arabic', () {
    final en = texts('values');
    final ar = texts('values-ar');
    final used = {
      for (final file in ['RecordingGuard', 'SuggestionNotice'])
        for (final m in RegExp(
          r'R\.string\.(\w+)',
        ).allMatches(File('$main/kotlin/app/sawai/sawai/$file.kt').readAsStringSync()))
          m.group(1)!,
    };
    expect(used, isNotEmpty);
    expect(en.keys, unorderedEquals(used));
    expect(ar.keys, unorderedEquals(used));
    for (final MapEntry(:key, :value) in ar.entries) {
      expect(value, matches(RegExp(r'[\u0600-\u06FF]')), reason: key);
    }
  });

  test('the recording notification has the SawAI icon', () {
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:name="${LoggerControl.notificationIcon}"'));
    expect(File('$main/res/drawable/ic_stat_sawai.xml').existsSync(), isTrue);
  });

  test('SawAI does not ask for location all the time', () {
    // The reason there is a reminder instead of an automatic restart.
    expect(
      File('$main/AndroidManifest.xml').readAsStringSync(),
      isNot(contains('ACCESS_BACKGROUND_LOCATION')),
    );
  });
}
