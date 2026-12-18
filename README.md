# SawAI

A proactive, privacy-first road assistant for everyday trips in Lebanon.
Final-year project. The plan is in [docs/PLAN.md](docs/PLAN.md).

The current milestone is the trip logger. It records where you drive and stop, keeps
the data encrypted on the phone, and shows today's stops and drives.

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
- `lib/screens/logger_screen.dart`: status, today's timeline, export and delete.
- `lib/theme`, `lib/widgets`, `lib/l10n`: the design system, ported from the
  prototype.
