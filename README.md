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

You can also ask it about your drives ("Will I be home by 6?", "Fuel on the
way?", "When do I usually leave on Fridays?"). The answer is worked out on the
phone from your own data. Offers and shops on the way come from lists downloaded
for all of Lebanon and matched on the phone against the roads you drove.

The app has five tabs: Home (today, the next drive and any suggestion),
Learned (routines and places), Ask, Offers, and Privacy (recording, every
request that left the phone, export and delete), in English and Arabic.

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

Ask works offline with a built-in question parser. Online question parsing,
offers and shop lists need the SawAI server ([server/](server/README.md)):

```
flutter run --release --dart-define=SAWAI_SERVER=https://your-server
```

Without it, those switches stay off and say why.

## Test

```
flutter test
cd server && npm test
python -m unittest discover evaluation
```

The evaluation (milestone 7, see [docs/study/](docs/study/PROTOCOL.md)):

```
flutter test test/ask_eval_test.dart --dart-define=WRITE_EVAL=true   # phone parser on the question set
node server/scripts/eval-parse.mjs                                    # the LLM, through a running server
flutter test tool/study_sim_test.dart                                 # simulated drivers -> evaluation/sim
python evaluation/analyze.py evaluation/sim                           # -> evaluation/results-sim
python evaluation/analyze.py                                          # real reports -> evaluation/results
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
- `lib/ask/`: Ask SawAI. `redact.dart` swaps place names and times for tokens
  (P1, T1), `local_parser.dart` reads English, Arabic and Arabizi questions
  offline, `question.dart` checks what came back, `answer.dart` works out the
  answer from the driver's own data, and `server.dart` talks to the SawAI
  server. Pure Dart apart from the HTTP calls, unit-tested.
- `lib/voice/voice.dart` and `android/.../MainActivity.kt`: reading aloud with
  the phone's own speech engine, on-device voices only.
- `lib/study/`: study mode. `recording.dart` counts recording gaps and
  unexpected stops from the logged sessions, `report.dart` builds the study
  report (counts and minutes only) that the driver checks and shares.
  Unit-tested.
- `lib/stops/`: shops and offers on the way. `corridor.dart` finds shops within
  300 m of a recorded drive, `offers.dart` matches offers to places and drives.
  Pure Dart, unit-tested.
- `lib/screens/app_shell.dart`: the five tabs and the recording state they
  share.
- `lib/screens/home_screen.dart`, `ask_screen.dart`, `offers_screen.dart`,
  `privacy_screen.dart`, `settings_screen.dart`, `onboarding_screen.dart`:
  the tabs, Settings and the first-run guide.
- `lib/screens/suggestions_screen.dart`: the "be home by" goal, the rules, the
  replay results, recent suggestions and places turned off.
- `lib/screens/learned_screen.dart`: routines and places, with renaming.
- `lib/screens/drive_times_screen.dart`: accuracy per source, recent drives,
  and the switch for online estimates.
- `lib/screens/study_screen.dart`: study mode and the report screen (check
  routines, see the file, share it).
- `lib/screens/splash_screen.dart` and `lib/widgets/logo_morph.dart`: the
  opening animation, the wordmark folding into the app icon while the database
  opens. A tap skips it. `android/.../values-v31/` keeps Android 12's own
  splash plain white so this animation is the first thing seen.
- `lib/theme`, `lib/widgets`, `lib/l10n`: the design system, ported from the
  prototype.
- `server/`: the SawAI server. Node, no dependencies. It names the type of a
  redacted question (Groq/Llama) and serves the offer and shop lists. It
  stores nothing.
- `docs/study/`: the field study's protocol, consent form, participant guide,
  questionnaire and interview guide.
- `evaluation/`: the frozen question set and its results (`ask/`), the
  analysis script, and the simulated dry run's reports and output (`sim/`,
  `results-sim/`). Participants' reports go in `evaluation/reports/`, which git
  ignores.
- `tool/study_sim_test.dart`: the simulated dry run, six drivers over five
  weeks through the real report code. Not part of `flutter test`.
