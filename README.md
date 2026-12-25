# SawAI

A proactive, privacy-first road assistant for everyday trips in Lebanon.
Final-year project, Antonine University, 2026–27, by Roni Abou Ezzi, Hussein
Hamdan and Georges Abdelsater, supervised by Dr. Anthony Tannoury. The plan is
in [docs/PLAN.md](docs/PLAN.md).

**Status:** the foundation is built: milestones 1–6, and the study set up for
milestone 7. All of it is tested on simulated drives; none of it has run on
real drives yet. See [Next](#next) for what each of us builds on top.

Built so far: the trip logger records where you drive and stop and keeps the data
encrypted on the phone. From that, SawAI finds your places (home, campus) and your
routines, such as a stop at the pharmacy on Friday afternoons on the way home.
It also checks how close drive-time estimates come to your real drives: your
own past drives, OpenStreetMap, and Google with and without traffic.
When you're parked and about to leave, it can suggest a usual stop, such as
"You can stop at the pharmacy and still be home by 5:55", and stays quiet when
it isn't sure of the time. Recent weeks count more: a habit you're dropping gets a
card on Home without a notification, then nothing. The usual stop can also be a
kind of shop, such as a café before class, whichever café it is: SawAI then names
one on that day's road.

If you type in your class schedule (optional, in Settings), SawAI stays quiet in
class, expects you to leave when the last one ends, and tells you when to leave
to be on time.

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

An app that fakes the phone's location is ignored. To show a simulated drive that
way, add `--dart-define=SAWAI_ALLOW_MOCK=true`.

Go through the first-run screens, tap **Start recording**, allow location, then
go about your day. A silent notification shows while recording is on. A
suggestion comes as its own notification, with a sound.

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

Without it, those switches stay off and say why. A release build ignores an
address that isn't https.

## Test

```
flutter test
cd server && npm test
python -m unittest discover evaluation
python tool/privacy_check.py --canary … --release …   # on an emulator, see docs/privacy.md
```

The evaluation (milestone 7, see [docs/study/](docs/study/PROTOCOL.md)):

```
flutter test test/ask_eval_test.dart --dart-define=WRITE_EVAL=true   # phone parser on the question set
node server/scripts/eval-parse.mjs                                    # the LLM, through a running server
flutter test tool/study_sim_test.dart                                 # simulated drivers -> evaluation/sim
python evaluation/analyze.py evaluation/sim                           # -> evaluation/results-sim
python evaluation/analyze.py                                          # real reports -> evaluation/results
```

## Next

Following the task allocation in the proposal. Hussein tests on a Samsung,
Roni on an iPhone.

| Who | Area | Next |
|---|---|---|
| Roni | iOS, maps, security, server model | Send Google requests through the server so the key isn't in the app; run the model with llama.cpp; check every request with a network inspector; iOS, or agree with the supervisor to drop it. |
| Georges | Interface, voice, offers, usability | Voice input on the phone (sherpa-onnx); a signed offer catalog; real offers with their prices; the user trials. |
| Hussein | Android, routines, need estimation | Tune the need score ([docs/need-score.md](docs/need-score.md)) on real drives. Map-only, fixed rule and SawAI are compared on simulated journeys ([docs/baselines.md](docs/baselines.md)); satisfaction needs the user trials. Battery use and response times are measured in study mode ([docs/performance.md](docs/performance.md)) and need real drives (O5). |

Before any of that: a week or two of real drives on the Samsung, to catch
logger and stop-detection problems early. Samsung is one of the brands that
stop background apps to save battery, so it is a good first test.

## Working on it

- One branch per feature, merged into `main` through a pull request. Run
  every test before opening it.
- Format only the files you changed (`dart format <files>`, line width 100).
- Every string the user sees goes in `lib/l10n/strings.dart`, in English and
  Arabic. The only exceptions are the reminders Android shows while the app is
  closed, in `android/.../res/values` and `values-ar`. Check Arabic screens for mixed-direction text (codes, numbers).
- Database changes go in a new schema version in `lib/trips/store.dart`, with
  its own migration. Never edit an old one: phones already have that data.
- Every request goes through `PrivacyGate` (`lib/privacy/gate.dart`), so that
  private mode stops it; a test fails if anything else opens a connection.
  Anything new that leaves the phone is also logged in the privacy log
  (`lib/privacy/sent.dart`) with exactly what it carried, and stays off until
  the user turns it on.
- Errors go to Android's log only through `logProblem` (`lib/privacy/log.dart`),
  which leaves out their text: it can hold a location. A test checks this too.
- No keys in the code or in commits: the app gets them through
  `--dart-define`, the server through environment variables.

## Layout

- `lib/trips/segmenter.dart`: turns location fixes into stops and trips. Pure Dart,
  unit-tested.
- `lib/trips/trust.dart`: leaves out locations the phone can't be at, such as
  Beirut airport when GPS is disturbed
  ([docs/wrong-locations.md](docs/wrong-locations.md)). Pure Dart, unit-tested.
- `lib/trips/store.dart`: the encrypted SQLite store. `open_shared.dart` opens it
  even when the last screen was closed in the middle of a write.
- `lib/trips/logger_service.dart`: the foreground service that records in the
  background.
- `lib/learn/`: places (home and campus from where nights and weekdays are
  spent) and routines (the same drive or a short stop at about the same time on
  3+ days), and the optional class schedule
  ([docs/schedule.md](docs/schedule.md)). Pure Dart, unit-tested.
- `lib/learn/shop_habits.dart`, `lib/suggest/kinds.dart` and
  `lib/stops/pick.dart`: habits of stopping at a kind of shop, whichever shop it
  is, and which one to name today ([docs/kind-needs.md](docs/kind-needs.md)).
  Pure Dart, unit-tested.
- `lib/drive/`: drive-time estimates (past drives, OSRM, Google Routes) and
  the comparison with real drives. Pure Dart apart from the HTTP calls,
  unit-tested with canned responses.
- `lib/suggest/`: the drives expected today (`plan.dart`), the suggestion rules, the need score behind speak, defer or
  quiet ([docs/need-score.md](docs/need-score.md)), and a replay over the recorded
  days. Pure Dart, unit-tested on a simulated month of drives.
- `lib/home/now.dart`: what Home shows right now (parked, driving, just
  arrived, the next drive, why SawAI is quiet). Pure Dart, unit-tested.
- `lib/home/other_stop.dart`: another shop of the same kind, when there is no
  time for the usual stop or one on the way has an offer.
- `lib/home/driving.dart`, `lib/screens/driving_screen.dart`: when somebody is
  driving, and the one screen the app shows then.
- `lib/suggest/added.dart`, `lib/screens/directions.dart`,
  `lib/trips/directions.dart` and `android/.../Directions.kt`: the stop they said
  yes to, and the way there in their own map app.
- `lib/privacy/`: `gate.dart` is the only way out of the phone, closed in private
  mode; `sent.dart` is the log of every request that left; `log.dart` is the only
  way into Android's log, without personal data; `shared_files.dart` deletes
  exports once they are shared. Checked in [docs/privacy.md](docs/privacy.md).
- `lib/ask/`: Ask SawAI. `redact.dart` swaps place names, times and amounts for
  tokens (P1, T1, M1), `local_parser.dart` reads English, Arabic and Arabizi questions
  offline, `question.dart` checks what came back, `answer.dart` works out the
  answer from the driver's own data, and `server.dart` talks to the SawAI
  server. Pure Dart apart from the HTTP calls, unit-tested.
- `android/.../RecordingGuard.kt` and `lib/trips/recording_guard.dart`: tell the
  driver when recording stopped by itself (the phone restarted, the app was
  updated, Android closed it) or the phone's location is off, and start again
  on a tap.
- `lib/suggest/leaving.dart`, `lib/trips/phone_use.dart` and
  `android/.../PhoneUse.kt`: optional, a map opened while parked counts as
  leaving now ([docs/phone-use.md](docs/phone-use.md)).
- `android/.../SuggestionNotice.kt` and `lib/trips/suggestion_notice.dart`: a
  suggestion's own notification, with its two answers.
- `lib/trips/battery_reader.dart` and `android/.../SawaiApp.kt`: the battery
  level, for the recording service. Study mode only.
- `lib/voice/voice.dart` and `android/.../MainActivity.kt`: reading aloud with
  the phone's own speech engine, on-device voices only.
- `lib/study/`: study mode. `recording.dart` counts recording gaps and
  unexpected stops from the logged sessions, `battery.dart` adds up the battery
  used while recording, `report.dart` builds the study
  report (counts and minutes only) that the driver checks and shares.
  Unit-tested.
- `lib/stops/`: shops and offers on the way. `corridor.dart` finds shops within
  300 m of a recorded drive, `offers.dart` matches offers to places and drives,
  `rank.dart` puts the best shop first ([docs/ranking.md](docs/ranking.md)).
  Pure Dart, unit-tested.
- `lib/screens/app_shell.dart`: the five tabs and the recording state they
  share.
- `lib/screens/home_screen.dart`, `ask_screen.dart`, `offers_screen.dart`,
  `privacy_screen.dart`, `settings_screen.dart`, `onboarding_screen.dart`:
  the tabs, Settings and the first-run guide.
- `lib/screens/suggestions_screen.dart`: the "be home by" goal, the rules, the
  replay results, recent suggestions, and places and kinds of shop turned off.
- `lib/screens/schedule_screen.dart`: adding and changing weekly classes.
- `lib/screens/learned_screen.dart`: routines and places, with renaming.
- `lib/screens/drive_times_screen.dart`: accuracy per source, recent drives,
  and the switch for online estimates.
- `lib/screens/study_screen.dart`: study mode and the report screen (check
  routines, see the file, share it).
- `lib/screens/splash_screen.dart` and `lib/widgets/logo_morph.dart`: the
  opening animation, the wordmark folding into the app icon while the database
  opens. A tap skips it. `android/.../values-v31/` keeps Android 12's own
  splash plain white so this animation is the first thing seen.
- `assets/fonts`: Inter and IBM Plex Sans Arabic, bundled so the app never
  downloads them (`test/fonts_test.dart` checks this). Both under the SIL Open
  Font License.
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
- `tool/baselines_test.dart` and `evaluation/baselines.py`: the O5 comparison on
  simulated journeys ([docs/baselines.md](docs/baselines.md)), output in
  `evaluation/baselines/`. Not part of `flutter test` either (two minutes).
- `tool/ranking_test.dart`: whether the best shop on the way comes first, on
  simulated drivers and the real shop lists ([docs/ranking.md](docs/ranking.md)).
- `tool/kind_needs_test.dart`: what learning a kind of stop adds, and what it
  costs, on simulated drivers and the real shop lists
  ([docs/kind-needs.md](docs/kind-needs.md)), output in
  `evaluation/kind-needs/` (two minutes).
- `tool/food_needs_test.dart`: the same drivers with every restaurant on the map,
  and drivers who stop to eat (a minute).
- `tool/schedule_test.dart`: how often the expected departure is right with and
  without a class schedule, on simulated students
  ([docs/schedule.md](docs/schedule.md)), output in `evaluation/schedule/`.
- `tool/privacy_check.py` and `tool/privacy_seed.dart`: made-up personal records
  in the real app on an emulator, and a search of its files, Android's log, its
  requests and backups for them ([docs/privacy.md](docs/privacy.md)), output in
  `evaluation/privacy/`.
- `tool/phone_use_test.dart`: suggestions for the right departure, with and
  without noticing that a map was opened
  ([docs/phone-use.md](docs/phone-use.md)), output in `evaluation/phone-use/`.
- `tool/wrong_locations_test.dart`: stops and drives made up or lost when GPS is
  disturbed, with and without the check
  ([docs/wrong-locations.md](docs/wrong-locations.md)), output in
  `evaluation/wrong-locations/`.
