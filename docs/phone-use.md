# Phone use: a map opened while parked

Code: `lib/suggest/leaving.dart` (when it counts), `lib/suggest/engine.dart` (what it changes),
`lib/trips/phone_use.dart` and `android/.../PhoneUse.kt` (reading it from Android).

The proposal lists phone use as an optional input on Android. SawAI uses one thing from it: a driver
who opens Google Maps or Waze while parked is probably about to leave. Without it, SawAI only knows
the usual departure times, so it says nothing on a day the driver leaves two hours early.

It is off until the driver turns it on in **Privacy**, and Android asks for its own permission on top.
iPhones don't let apps read this, so the switch isn't there.

## What is read

- Only when Google Maps or Waze last came to the front. Not what was looked up, and no other app.
- Android can't give access to two apps only: the permission covers the use of every app. The switch
  says so before it opens Android's settings. `PhoneUse.kt` skips everything else, and passes on one
  time.
- Only while recording is on, the phone is parked and the screen is on, every 15 seconds.
- The time isn't stored and never leaves the phone. The study report says only whether the switch
  was on.

## The rules

**When it counts as leaving now**
- The map was opened from another app or the home screen. Unlocking the phone with the map still
  open doesn't count: that is what happens after arriving with it.
- After the stop was noticed, and in the last two minutes.

**What it changes**
- The drive it stands for is the expected one closest to now, up to 3 hours away in either
  direction. Without one today, SawAI stays quiet: it doesn't know where the driver is going.
- Every time is worked out from now instead of from the usual departure.
- If the stop was already suggested today and that suggestion ran out without an answer, it may be
  suggested once more. Never more than twice a day.

**What it doesn't change:** nothing in class, a turned-off stop, one already made today, the need
score, drive times that aren't known well enough, the goal, and the next class.

## Does it help? A simulation

**Written before the first run.** 120 simulated drivers over 10 weeks of weekdays. The first five
weeks are only learned from, the last five are counted. Each driver leaves campus for home at a usual
time between 13:00 and 17:00 (±10 minutes), and stops at a pharmacy on the way on two weekdays, on
85% of them. **On one day in four they leave at another time**, 45 minutes to 3 hours earlier or
later. Drives take 15 to 40 minutes to the stop and 10 to 30 on from it, ±8%.

- *Opening a map to leave:* 30%, 60% or 90% of departures, a third of the drivers each, up to 3
  minutes before leaving.
- *Opening it to look something up:* never, one day in ten, or one day in three, at any time on
  campus, a third of the drivers each.

The same days run through three versions: without phone use, with it but at most one suggestion a
day, and with it and the second chance above.

**What is counted,** on the days they do stop, apart for usual and other departure times:
- *Told:* notified on campus before leaving.
- *Told for the right time:* the last notification assumed a departure within 10 minutes of the real
  one, so its arrival time holds.

And over all days: notifications on days without the stop, second notifications, and notifications
because the map was only used to look something up.

**Expected**
- *Usual days:* about the same with and without, since SawAI speaks there anyway. Slightly fewer for
  the right time with at most one a day: looking something up uses it up.
- *Other times, without phone use:* about half told, nearly all for the wrong time. Those are the
  late departures, where the usual time passes while they are still parked. The early ones are missed.
- *Other times, with it:* told for the right time in about 60% of the cases with the second chance,
  the share that opens a map. With at most one a day about 30%, as the late ones were already told.
- *Cost:* about as many notifications as before on days without the stop, and one or two in five
  weeks at the wrong moment for the drivers who look things up every third day.

## Results

Made by `flutter test tool/phone_use_test.dart` (half a minute), which also writes
`evaluation/phone-use/results.json`. No rule was changed after this first run. 1,042 days with the
stop: 790 with a usual departure, 128 earlier, 124 later.

| Version | Usual: told | right time | Earlier: told | right time | Later: told | right time |
|---|---|---|---|---|---|---|
| Without | 93% | 77% | 5% | 1% | 90% | 0% |
| With, at most one a day | 93% | 74% | 57% | 48% | 90% | 0% |
| With, and once more | 95% | 80% | 57% | 51% | 91% | 45% |

Per driver, over the five weeks counted:

| Version | Notifications | On days without the stop | Second in a day | Only looking something up | …by those who often do |
|---|---|---|---|---|---|
| Without | 8.17 | 1.05 | 0.00 | 0.00 | 0.00 |
| With, at most one a day | 8.80 | 1.13 | 0.00 | 0.45 | 1.08 |
| With, and once more | 9.87 | 1.28 | 0.92 | 0.47 | 1.13 |

**What it shows.** Phone use helps on the days the routine doesn't hold, which SawAI otherwise
misses or gets wrong. It costs about two more notifications in five weeks. The second chance is
needed: with at most one suggestion a day, nothing is gained on late days, and usual days get a
little worse.

**What was not as expected**
- *Other times:* 51% and 45% for the right time, not 60%. Some maps are opened in the last seconds
  before leaving, and some second chances were already used by a map opened to look something up.
- *Usual days* got slightly better (77% to 80%), not just no worse.

**Limits.** How often drivers in Lebanon open a map before a drive they know, and how often for
something else, was made up. These drivers never answer a suggestion. One who does gets no second
one that day. The field study will show it: the report says whether the switch was on, so its
suggestions can be compared with those of the others.

## Tried on Android

On an emulator with Android 14 and the real Google Maps, 24 December 2026, with four weeks of made-up
drives, a usual departure at 11:42 and the phone parked at campus:

| Time | What happened | SawAI |
|---|---|---|
| 09:46:07 | Nothing opened yet | "You don't usually leave here around now" |
| 09:46:17 | Google Maps opened | Suggestion by 09:46:28, home by 10:35 |
| 10:06:47 | 20 minutes later, no answer | The suggestion is gone |
| 10:06:51 | Phone unlocked with Maps still open | Nothing, for 46 seconds |
| 10:07:42 | Google Maps opened again | Once more, by 10:07:43, home by 10:55 |

Not tried yet: Waze, a real phone, and Samsung's own settings pages.

## Not covered

- **Other map apps**, and a map shown on the car's own screen.
- **A map opened while already rolling.** SawAI notices leaving only after some 100 m, so the
  notification can come in the first seconds of the drive.
- **iPhones.**
