import 'package:flutter/services.dart';

/// The phone's battery level, from Android ("sawai/battery", set up by
/// `SawaiApp.kt` in the recording service's own engine). Null where there is
/// no such thing.
Future<({int percent, bool plugged})?> readBattery() async {
  try {
    final r = await const MethodChannel('sawai/battery').invokeMapMethod<String, Object?>('read');
    return switch (r) {
      {'percent': final int percent, 'plugged': final bool plugged} => (
        percent: percent,
        plugged: plugged,
      ),
      _ => null,
    };
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}
