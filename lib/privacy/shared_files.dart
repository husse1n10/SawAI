import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'log.dart';

/// Where an export or a study report is written for the share sheet, in the
/// app's temporary folder. Unlike the database, these files aren't encrypted.
const exportFolder = 'sawai_export';

/// How long they stay: the app they were shared with may still be reading.
const keepShared = Duration(minutes: 15);

/// Deletes the files made for sharing once they are [keepShared] old, or [all]
/// of them now. The share sheet's plugin keeps a copy of its own, which it
/// would only replace at the next share.
Future<void> clearShared({Directory? temp, DateTime? now, bool all = false}) async {
  try {
    final dir = temp ?? await getTemporaryDirectory();
    final before = (now ?? DateTime.now()).subtract(keepShared);
    final files = [
      for (final folder in [exportFolder, 'share_plus'])
        if (Directory(p.join(dir.path, folder)) case final d when d.existsSync())
          ...d.listSync(recursive: true).whereType<File>(),
      // Up to version 0.9, reports were written beside the folder.
      if (dir.existsSync())
        ...dir.listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('sawai_')),
    ];
    for (final f in files) {
      if (all || f.lastModifiedSync().isBefore(before)) f.deleteSync();
    }
  } on Object catch (e) {
    // Another try the next time the app opens.
    logProblem('shared files', e);
  }
}
