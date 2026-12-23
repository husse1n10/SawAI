import 'package:sqflite_sqlcipher/sqflite.dart';

/// Opens the database that the app's screen and the recording service share.
///
/// The plugin keeps one connection per file for the whole process, and it
/// doesn't end a transaction when the screen that began it is closed. Every
/// later [open] in that process then fails: the plugin sees the unfinished
/// transaction and throws a [TypeError] (sqflite_sqlcipher 3.4.1 with
/// sqflite_common 2.5), so the app would show nothing until Android ended
/// the process.
///
/// The transaction may also belong to the service, which is still working
/// on it, so this waits first. Only after [wait] does it call [undoAndOpen],
/// which rolls the transaction back: none of the app's takes that long.
Future<Database> openShared({
  required Future<Database> Function() open,
  required Future<Database> Function() undoAndOpen,
  Duration wait = const Duration(seconds: 5),
  Duration every = const Duration(milliseconds: 250),
}) async {
  final waited = Stopwatch()..start();
  while (true) {
    try {
      return await open();
    } on TypeError {
      if (waited.elapsed >= wait) return undoAndOpen();
      await Future<void>.delayed(every);
    }
  }
}
