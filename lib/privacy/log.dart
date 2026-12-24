import 'package:flutter/foundation.dart';
import 'package:sqflite_common/sqlite_api.dart' show DatabaseException;

import '../drive/route_time.dart' show RouteError;

/// The only way SawAI writes to Android's log, which anyone with the phone on a
/// cable can read and which goes along in a bug report.
///
/// Never the error's own text: a failed request has its address in it, with
/// both ends of the drive, and a database error the row it was writing. Only
/// what kind of error it was, and where in the code.
void logProblem(String where, Object error, [StackTrace? stack]) {
  final kind = switch (error) {
    // Our own words, and Google's: it may quote what was asked.
    RouteError(:final message) => message.replaceAll(RegExp(r'-?\d+\.\d+'), '#'),
    DatabaseException() => 'database error ${error.getResultCode() ?? ''}'.trim(),
    _ => '${error.runtimeType}',
  };
  debugPrint('SawAI $where: $kind${stack == null ? '' : '\n$stack'}');
}

/// Errors nobody caught would be printed in full: these go the same way. While
/// developing, the usual long report is more useful, and the data is made up.
void guardLog() {
  if (kDebugMode) return;
  FlutterError.onError = (d) => logProblem('screen', d.exception, d.stack);
  PlatformDispatcher.instance.onError = (e, st) {
    logProblem('uncaught', e, st);
    return true;
  };
}
