import 'package:flutter/services.dart';

/// Reads text aloud with the phone's own speech engine (MainActivity.kt).
/// Only voices installed on the phone are used, so the text never leaves it.
class Voice {
  const Voice();

  static const _channel = MethodChannel('sawai/voice');

  /// False when the phone has no on-device voice for the language.
  Future<bool> speak(String text, {required bool arabic}) async {
    try {
      final r = await _channel.invokeMethod<String>('speak', {
        'text': spoken(text, arabic: arabic),
        'lang': arabic ? 'ar' : 'en',
      });
      return r == 'ok';
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // No engine: nothing is playing.
    }
  }
}

final _isolates = RegExp('[\u2066-\u2069]');

/// Screen text as it should be heard: "46 min" → "46 minutes",
/// "5:14 م" → "5:14 مساءً", "300 م" → "300 متر".
String spoken(String text, {required bool arabic}) {
  var s = text.replaceAll(_isolates, '').replaceAll(' · ', ', ');
  if (arabic) {
    s = s
        .replaceAllMapped(RegExp(r'(\d{1,2}:\d{2}) م'), (m) => '${m[1]} مساءً')
        .replaceAllMapped(RegExp(r'(\d{1,2}:\d{2}) ص'), (m) => '${m[1]} صباحًا')
        .replaceAllMapped(RegExp('(\\d+)\u00A0د'), (m) => '${m[1]} دقيقة')
        .replaceAllMapped(RegExp('(\\d+)\u00A0س'), (m) => '${m[1]} ساعة')
        .replaceAllMapped(RegExp(r'(\d+) م(?![\p{L}])', unicode: true), (m) => '${m[1]} متر');
  } else {
    String unit(String n, String one) => n == '1' ? '1 $one' : '$n ${one}s';
    s = s
        .replaceAllMapped(RegExp('(\\d+)\u00A0min'), (m) => unit(m[1]!, 'minute'))
        .replaceAllMapped(RegExp('(\\d+)\u00A0h\\b'), (m) => unit(m[1]!, 'hour'))
        .replaceAllMapped(RegExp(r'(\d+) m\b'), (m) => '${m[1]} metres');
  }
  return s.replaceAll('\u00A0', ' ');
}
