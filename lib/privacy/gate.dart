import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:http/http.dart' as http;

/// Saved setting: true while private mode is on.
const privateModeKey = 'private_mode';

/// Whether private mode is on. The app and the recording service read the
/// same setting, each time.
Future<bool> privateModeOn() async =>
    await FlutterForegroundTask.getData<bool>(key: privateModeKey) ?? false;

/// A request that private mode stopped. It never left the phone, so it must
/// not be logged as sent.
class PrivateModeOn implements Exception {
  const PrivateModeOn();

  @override
  String toString() => 'private mode is on';
}

/// The only way out of the phone: every request SawAI makes goes through
/// here, and in private mode none gets past. A test checks that nothing else
/// in the app opens a connection.
///
/// The other switches choose what may be sent; this one overrides them all.
/// If the setting can't be read, it counts as on.
class PrivacyGate extends http.BaseClient {
  PrivacyGate({http.Client? inner, this._isPrivate = privateModeOn})
    : _inner = inner ?? http.Client();

  final http.Client _inner;
  final Future<bool> Function() _isPrivate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    bool private;
    try {
      private = await _isPrivate();
    } on Object {
      private = true;
    }
    if (private) throw const PrivateModeOn();
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
