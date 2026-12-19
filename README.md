# SawAI

A proactive, privacy-first road assistant for everyday trips in Lebanon.
Final-year project. The plan is in [docs/PLAN.md](docs/PLAN.md).

Built so far: the trip logger records where you drive and stop and keeps the data
encrypted on the phone. From that, SawAI finds your places (home, campus) and your
routines, such as a stop at the pharmacy on Friday afternoons on the way home.
It also checks how close drive-time estimates come to your real drives: your
own past drives, OpenStreetMap, and Google with and without traffic.
When you're parked and about to leave, it can suggest a usual stop, such as
"You can stop at the pharmacy and still be home by 5:55", and stays quiet when
it isn't sure of the time.

The app has three tabs: Home (today, the next drive and any suggestion),
Learned (routines and places) and Privacy (recording, every request that left
the phone, export and delete), in English and Arabic.

## Run

Needs Flutter 3.47+ and an Android phone with USB debugging turned on.

```
flutter pub get
flutter run
```

Go through the first-run screens, tap **Start recording**, allow location, then
go about your day. A notification shows while recording is on.

Google drive times need a Google Routes API key at build time:

```
flutter run --release --dart-define=GOOGLE_ROUTES_KEY=your-key
```

Restrict the key to the Routes API and set a daily quota in the Google Cloud
console. Without a key, drive times are compared with your past drives and
OpenStreetMap only. Online estimates stay off until you turn them on in
**Privacy** or **Drive times**.

## Test

```
flutter test
```

## Layout

- `lib/trips/segmenter.dart`: turns location fixes into stops and trips. Pure Dart,
  unit-tested.
- `lib/trips/store.dart`: the encrypted SQLite store.
- `lib/trips/logger_service.dart`: the foreground service that records in the
  background.
- `lib/learn/`: places (home and campus from where nights and weekdays are
  spent) and routines (the same drive or a short stop at about the same time on
  3+ days). Pure Dart, unit-tested.
- `lib/drive/`: drive-time estimates (past drives, OSRM, Google Routes) and
  the comparison with real drives. Pure Dart apart from the HTTP calls,
  unit-tested with canned responses.
- `lib/suggest/`: the suggestion rules, and a replay of them over the recorded
  days. Pure Dart, unit-tested on a simulated month of drives.
- `lib/home/now.dart`: what Home shows right now (parked, driving, just
  arrived, the next drive, why SawAI is quiet). Pure Dart, unit-tested.
- `lib/privacy/sent.dart`: the log of every request that left the phone.
- `lib/screens/app_shell.dart`: the three tabs and the recording state they
  share.
- `lib/screens/home_screen.dart`, `privacy_screen.dart`,
  `settings_screen.dart`, `onboarding_screen.dart`: the tabs, Settings and
  the first-run guide.
- `lib/screens/suggestions_screen.dart`: the "be home by" goal, the rules, the
  replay results, recent suggestions and places turned off.
- `lib/screens/learned_screen.dart`: routines and places, with renaming.
- `lib/screens/drive_times_screen.dart`: accuracy per source, recent drives,
  and the switch for online estimates.
- `lib/theme`, `lib/widgets`, `lib/l10n`: the design system, ported from the
  prototype.
