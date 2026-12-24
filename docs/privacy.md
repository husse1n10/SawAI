# Privacy checks (O4)

Code: `test/privacy_check_test.dart` (on the computer, part of `flutter test`),
`tool/privacy_check.py` with `tool/privacy_seed.dart` (on an Android), `test/gate_test.dart` and
`test/shared_files_test.dart`. Results of the last run on Android:
[evaluation/privacy/results.md](../evaluation/privacy/results.md).

The proposal asks to "verify encryption, permitted network requests, logs and backup exclusions
using synthetic personal records and mobile security checks". The records are canaries: two places
with made-up names, one in English and one in Arabic, at positions with digits that appear nowhere
else, and three days of drives between them. They go through the app's own code into its real
database. Then everything that comes out is searched for them.

On Android this runs in a profile build: the same compiled code as a release, but one whose files the
computer may read. What the release itself may do is read from its APK. To run both:

```
flutter build apk --profile --target-platform android-x64 -t tool/privacy_seed.dart \
    --dart-define=SAWAI_SERVER=http://10.0.2.2:8799
cp build/app/outputs/flutter-apk/app-profile.apk build/canary.apk
flutter build apk --release
python tool/privacy_check.py --canary build/canary.apk \
    --release build/app/outputs/flutter-apk/app-release.apk
```

## What is promised, and how it is checked

| Promise | Check |
|---|---|
| Everything recorded is encrypted on the phone. | Every file the app has is read and searched for the names (three text encodings) and positions (as text, and as the 8 bytes a database stores a number in). The database has no SQLite header and looks random. Deleted rows are overwritten, not only forgotten. |
| Private mode sends nothing. | Every online function turned on and used in private mode, with a server on the PC listening, and Android's own count of the bytes the app sent. |
| A request never carries a place's name, or a position finer than about 100 m. | The listening server reads whole requests: address, headers and body. Questions name the places in several spellings. |
| Privacy lists every request. | The app's list against what arrived. |
| Android's log has nothing personal. | A request without a connection, a row the database refuses and an error nobody catches, then the log of the whole phone. |
| An export is deleted after it was shared; deleting takes it at once. | The files again after each step. |
| Android's backups leave SawAI out. | Asking Android for a backup, and the rules in the release's manifest. |
| The release asks only for permissions it needs, and other apps can only open its screen. | Read from the finished APK, along with whether it can be debugged and whether a key is in it. |

A search that finds nothing proves nothing by itself. So the same search also runs on an unencrypted
database with the same records, and on an export, which is plain text on purpose. It has to find them
there.

Two tests keep it that way: one fails if anything but `lib/privacy/gate.dart` opens a connection,
the other if anything but `lib/privacy/log.dart` writes to Android's log.

## What the first checks found

All five were fixed on 24 December 2026, before any participant used the app.

1. **Android's log had positions in it.** A drive-time request without a connection logged its
   address, with both ends of the drive to about 100 m. An error from the database logged the row it
   was writing, which can be an exact position. Other apps can't read that log, but anybody with the
   phone on a cable can, and it goes along in a bug report. Now only the kind of error is logged.
2. **Exports stayed.** "Export as CSV" writes plain files for the share sheet. They stayed in the
   app's temporary folder, together with a copy the sharing plugin makes, even after "Delete all trip
   data". Now they go after about 15 minutes, or the next time SawAI runs if it was closed before
   that, or at once with the data.
3. **A name could slip through in a question.** Only the exact name was replaced: "دكان" for "دكّان",
   or "Nour" for "Nour Pharmacy", would have been sent. Now any spelling and any distinctive word of
   a name is replaced.
4. **A server without encryption was accepted.** A release build now treats an address that isn't
   https as no server at all.
5. **Any app could call a part of SawAI.** The recording plugin adds a receiver that starts recording
   again after a restart, open to every app on the phone. SawAI never turned it on, so a call did
   nothing, but it had no reason to be there. It is taken out of the app; SawAI's own receiver is
   closed to others.

## What this doesn't show

- An emulator with Android 14 is not every phone. On a real one the script would need a server
  address the phone can reach, and a phone without SawAI: it deletes the app's data.
- Somebody who can unlock the phone can open the app and see everything. There is no separate lock.
- The key is protected by the Android Keystore. On a rooted phone, a program with full rights can
  use it while the app runs.
- A question may say something personal in words that aren't a place's name, a time or a number.
  Those words are sent when online questions are on. The driver sees the exact text under the
  question.
- Drive-time services see two points about 100 m from the real ones, and the phone's internet
  address, like any website.
- The driver's map app gets the exact position of a stop when they tap "Directions", and handles it
  under its own rules.
- Google's requests were only checked on the computer: this build has no Google key.
