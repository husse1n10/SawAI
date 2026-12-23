# O5: battery use and response times

What the app measures by itself, in study mode, for the last part of objective
O5. Code: `lib/study/battery.dart` (the sums), `lib/trips/battery_reader.dart`
and `SawaiApp.kt` (the reading), `lib/trips/logger_service.dart` (the
sampling).

**Use a release build** (`flutter build apk --release`) on every phone whose
numbers go in the report. A debug build is slower and uses more battery.

## Battery

While recording in study mode, the battery level is kept every 5 minutes, and
each time the driver parks or drives off. The report adds up the percentage
points used off the charger, parked and moving apart, because locations are
taken three times as often while moving.

A stop is only confirmed after 4 minutes in one place. Until then the phone
keeps the faster rate, so the first minutes of every stop count as moving, and
so do the first minutes after recording starts.

Left out: time on a charger, time with recording off, silences over 30
minutes, and stretches where the level rose (charged in between).

**This is the whole phone, not SawAI alone.** Android doesn't tell an app its
own share. Two other numbers go with it:

- **SawAI's share**, read off Android's battery screen at wrap-up
  ([questionnaire.md](study/questionnaire.md), part E).
- **The bench test** below, which compares the same phone with and without
  recording.

"On a charger" is read from the charger, not from whether the phone is
charging: a phone set to stop at 80% stays plugged in without charging.

### Bench test (one phone, about a day)

1. Charge to 100%. Same place, same Wi-Fi, screen off, no other use.
2. Note the level, leave the phone unplugged 8 hours with recording **off**,
   note it again.
3. Charge back to 100% and repeat with recording **on**.
4. The difference is what recording costs while parked. Repeat both once: one
   run each can't show how much the phone varies by itself.

Moving can't be benched on a desk. It comes from real drives.

## Response times

| Measured | From | To |
|---|---|---|
| Answer | Sending a question to Ask SawAI | Its answer is ready, any request included |
| Request | Calling OSRM, Google or the SawAI server | The reply. Only if it worked; failures are counted apart |

Answers are kept per way of understanding the question: on the phone, online,
or online with the phone taking over. The analysis gives the median, the 90th
percentile and the longest, per platform.

## Not measured here

- **Speech:** accuracy and speed of voice input, once it exists.
- **Model size:** the language model runs on a server, so nothing is stored on
  the phone. A speech model would count.
- **iPhone:** the report says which platform it came from, but there is no
  battery reading for iOS yet, so its battery part stays empty.

## Checked on an emulator

Android 14, battery level set by hand. Recording started at 80%, the app was
killed at 77%, Android restarted the recorder without opening the app, and
recording was stopped at 76%: the report said 4 points. Time on the charger
was kept apart, and 2 points used after the stop was confirmed counted as
parked. This checks the counting, not how much a real phone uses.
