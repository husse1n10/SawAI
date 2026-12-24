import 'package:flutter/services.dart';

/// Set up by `SawaiApp.kt` for the recording service and by `MainActivity.kt`
/// for the app; the reading itself is in `PhoneUse.kt`.
const _channel = MethodChannel('sawai/usage');

/// Android's own permission to see which apps are used.
enum PhoneUseAccess {
  /// Phones that can't say (iPhones).
  none,
  denied,
  allowed,
}

Future<PhoneUseAccess> phoneUseAccess() async => switch (await _call<bool>('allowed')) {
  null => PhoneUseAccess.none,
  false => PhoneUseAccess.denied,
  true => PhoneUseAccess.allowed,
};

/// Opens Android's settings, the only place where it can be allowed.
Future<void> openPhoneUseSettings() => _call<void>('settings');

/// When the driver last opened Google Maps or Waze from somewhere else. Null
/// if they didn't lately, or if Android doesn't say.
Future<DateTime?> lastMapOpened() async {
  final ms = await _call<int>('lastMap');
  return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

Future<T?> _call<T>(String method) async {
  try {
    return await _channel.invokeMethod<T>(method);
  } on MissingPluginException {
    return null; // Not on Android.
  } on PlatformException {
    return null;
  }
}
