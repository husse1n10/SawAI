import 'package:flutter/services.dart';

import '../drive/route_time.dart';

/// Set up by `Directions.kt`.
const _channel = MethodChannel('sawai/directions');

/// Opens the driver's own map app with the way to [at], which is all it gets.
/// False when no app on the phone can show it.
Future<bool> openMapApp(LatLng at) async =>
    await _call('open', {'lat': at.lat, 'lng': at.lng}) ?? false;

/// Whether the app was opened from "Directions" on the notification that
/// says a stop was added. True once.
Future<bool> takeDirectionsRequest() async => await _call('take') ?? false;

Future<bool?> _call(String method, [Object? arguments]) async {
  try {
    return await _channel.invokeMethod<bool>(method, arguments);
  } on MissingPluginException {
    return null; // Not on Android.
  } on PlatformException {
    return null;
  }
}
