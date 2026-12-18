# SawAI

A proactive, privacy-first road assistant for everyday trips in Lebanon.
Final-year project. The plan is in [docs/PLAN.md](docs/PLAN.md).

Built so far: the trip logger records where you drive and stop and keeps the data
encrypted on the phone. From that, SawAI finds your places (home, campus) and your
routines, such as a stop at the pharmacy on Friday afternoons on the way home.

## Run

Needs Flutter 3.47+ and an Android phone with USB debugging turned on.

```
flutter pub get
flutter run
```

Tap **Start recording**, allow location, then go about your day. A notification
shows while recording is on.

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
- `lib/screens/learned_screen.dart`: routines and places, with renaming.
- `lib/screens/logger_screen.dart`: status, today's timeline, export and delete.
- `lib/theme`, `lib/widgets`, `lib/l10n`: the design system, ported from the
  prototype.
