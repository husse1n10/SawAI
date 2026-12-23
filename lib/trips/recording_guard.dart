import 'package:flutter/services.dart';

const _channel = MethodChannel('sawai/recording');

/// Whether the app was opened from the "SawAI isn't recording" reminder
/// (`RecordingGuard.kt`), so recording should start again. True once.
Future<bool> takeStartRequest() async => await _call<bool>('takeStart') ?? false;

/// Tells the driver, outside the app, that the phone's location was switched
/// off while recording, or takes that back. From the recording service.
Future<void> tellLocationOff(bool off) => _call<void>('locationOff', off);

Future<T?> _call<T>(String method, [Object? argument]) async {
  try {
    return await _channel.invokeMethod<T>(method, argument);
  } on MissingPluginException {
    return null; // Not on Android.
  } on PlatformException {
    return null;
  }
}
