# When the phone's location is wrong

GPS is disturbed in the region: phones in Lebanon, Jordan and Gaza have been shown at Beirut airport
(Breaking Defense, October 2024; Al-Monitor, July 2024; L'Orient Today). The false position looks
fine: it stays put, with an accuracy of a few metres. SawAI only checked the accuracy, so one point
at the airport ended the stop on campus and saved a 10 km drive that never happened. From there it
goes into places, home and campus, routines, drive times and suggestions.

The check runs on the phone, in `lib/trips/trust.dart`, before a location becomes a stop or a drive.

## The rules

**What is not believed**
- *A jump no car can make:* over 1 km, and faster than 200 km/h since the last believed location, or
  than 100 km/h on average if the phone was parked there.
- *Everything after the jump that agrees with it.* Otherwise time would make it possible: a parked
  phone 5 km away "could" be at the airport after three minutes.
- *A place that was wrong before,* within 1 km, unless the phone was seen going there. This covers
  the airport coming back after a few minutes without any location.
- *A location made up by an app.* Android marks those. Disturbed GPS isn't marked, so this only adds
  to the rest. To show the app with a simulated drive, build with
  `--dart-define=SAWAI_ALLOW_MOCK=true`.

**When it is over**
- *Back near the last believed place* (1 km): one location is enough, and the stop or drive goes on.
- *Somewhere else the car could have reached:* three locations in a row that agree.
- *The far place turns out real* (a flight, or recording started during the disturbance): once the
  phone drives around there, at least 1 km and five different spots. A false position stays put.
  What was recorded since the jump then counts from its first location, so nothing is lost, only
  late. No drive is made up between the two places. A driver who doesn't want to wait can stop
  recording and start it again: then the current location is taken as it is.
- *Believed by mistake:* after some minutes without a location, the airport looks like a place the
  phone was driven to. If it then jumps back to where it was, it never left: the made-up stop and
  drive are removed, and the stop before goes on. This takes having seen the phone drive to that
  stop. Otherwise either of the two places may be the false one.
- *Right after the start* nothing is certain yet: until three locations agree, a jump replaces the
  earlier ones. That drops an old first location from another place.

**A long time without a believable location,** over 15 minutes, whatever the reason:
- At the same place: the stop goes on.
- Parked, and next seen within 1 km: it leaves now, not hours ago.
- Driving, and still driving, at 10 km/h or more on average: the same drive.
- Anything else: the stop ends when the phone was last seen there, and a new one starts where it is
  seen again. The drive between is not recorded, since nobody knows when it began or ended. This is
  what already happens when location is switched off.

**Silence on the road.** Four minutes without a location used to count as a stop. Unless the phone
was seen at the same spot for a minute first, it now takes twelve: a tunnel or a disturbed stretch
is shorter, an underground car park longer.

**Wrong times.** The first location after recording starts is left out if it is over two minutes
old. One dated in the future gets the phone's time, or every real one after it would look late.

The numbers are choices, not measurements. They lean towards doubting, since a wrong doubt only
delays what is recorded.

## What the driver sees

After three minutes of doubt, Home says "Not sure where you are" and why, the recording notification
says it is paused, and Ask gives no answer that depends on where they are. There is no sound: nothing
needs doing. SawAI makes no suggestion from the first doubtful location on, and takes back one that
is showing.

Doubted locations are kept in the database and in the CSV export with `suspect = 1`, so the raw data
shows what happened, but nothing is learned from them.

## Does it help? A simulation

**Written before the first run.** 200 simulated days, 7:00 to 21:00: home, a drive to campus around
7:50, a drive back around 16:00, on half of the days with 8 minutes at a pharmacy. Campus is 3 to
15 km from the airport, home 8 to 35 km from campus. Speeds change every minute (15 to 100 km/h) with
stops at lights. As in the app, there is a location every 10 s while moving and every 30 s at a stop,
off by up to 20 m, and 2% are missing. The same days run through each kind of trouble, once without
the check and once with it:

| Trouble | What the phone reports |
|---|---|
| None | The truth |
| One point, parked or driving | One location at the airport |
| 10 minutes, parked or driving | The airport |
| 2 hours, parked | The airport |
| 2 hours, over a drive | The airport, from up to an hour before leaving campus |
| Back and forth | For an hour on campus, each location is the airport or the truth, by chance |
| Silence first | Parked: 1 to 10 minutes of nothing, then an hour at the airport |
| Silence first, four times | The same, 30 minutes each, spread over the time on campus |
| From the start | The airport for the first 30 minutes of recording |
| Old first location | One location from another continent |
| Silence on the road | 3 to 10 minutes of nothing during a drive |
| Nearby point | Parked: one location 300 to 700 m away |
| Moving false position | Parked: half an hour of circles, 1 km wide on each side, around the airport |
| A flight | True: 3 hours of nothing, then parked 1,000 km away, and a drive there |

A recorded stop is *fake* if there was no real stop within 200 m at that time. A recorded drive is
fake if no real drive went to the same place, with the start and the end right to 15 minutes. A real
stop or drive is *lost* if nothing recorded matches it.

**Expected:**
- *None:* the same with and without the check, at most 2% of real stops and drives lost, and never a
  "not sure".
- *Without the check:* a fake drive on nearly every day with one point, and a fake stop and two fake
  drives with 10 minutes or more.
- *With it:* nothing fake for one point, 10 minutes, 2 hours, back and forth, and an old first
  location, and no real stop lost. After 2 hours over a drive, most of those drives are lost with
  and without: their start or end isn't known.
- *Silence first:* only caught when the silence is too short to drive to the airport. About half slip
  through, each with one fake stop and up to two fake drives. Four times: fewer per time, because
  once caught, the place is remembered.
- *From the start:* one fake stop at the airport either way, but no fake drive with the check.
- *Silence on the road:* a fake stop in most cases without, none with.
- *Nearby point and moving false position:* not caught. No better than without the check.
- *A flight:* all stops kept either way, and a 1,000 km drive only without the check.

## Results

Made by `flutter test tool/wrong_locations_test.dart` (seconds), which also writes
`evaluation/wrong-locations/results.json`. Each cell is without → with the check, over 200 days.

| Trouble | Fake stops | Fake drives | Real stops lost | Real drives lost | Not sure |
|---|---|---|---|---|---|
| None | 4 → 4 | 5 → 5 | 0 → 0 of 691 | 1 → 1 of 491 | 0 min a day |
| One point, parked | 4 → 4 | 199 → 5 | 0 → 0 | 1 → 1 | 0 |
| One point, driving | 4 → 4 | 5 → 5 | 0 → 0 | 1 → 1 | 0 |
| 10 minutes, parked | 204 → 4 | 405 → 5 | 0 → 0 | 1 → 1 | 7 |
| 10 minutes, driving | 204 → 7 | 307 → 22 | 16 → 15 | 119 → 32 | 8 |
| 2 hours, parked | 204 → 4 | 405 → 5 | 0 → 0 | 1 → 1 | 117 |
| 2 hours, over a drive | 202 → 2 | 403 → 3 | 91 → 91 | 292 → 292 | 118 |
| Back and forth | 4 → 4 | 205 → 5 | 0 → 0 | 1 → 1 | 1 |
| Silence first | 204 → 4 | 405 → 5 | 0 → 0 | 1 → 1 | 27 |
| Silence first, four times | 804 → 4 | 1605 → 5 | 0 → 0 | 1 → 1 | 94 |
| From the start | 204 → 203 | 205 → 4 | 0 → 0 | 1 → 1 | 19 |
| Old first location | 4 → 4 | 198 → 5 | 0 → 0 | 1 → 1 | 0 |
| Silence on the road | 176 → 12 | 202 → 23 | 8 → 8 | 34 → 19 | 0 |
| Nearby point | 4 → 4 | 199 → 199 | 0 → 0 | 1 → 1 | 0 |
| Moving false position | 4 → 4 | 205 → 5 | 0 → 0 | 1 → 1 | 201 |
| A flight | 1 → 0 | 201 → 0 | 0 → 0 of 600 | 0 → 0 of 200 | 40 |

The 4 fake stops and 5 fake drives without any trouble are long waits at lights, which SawAI takes
for stops with or without the check.

**The rules changed after the first run.** It used days 1 to 200 (`first-run.json`). The table above
uses 200 other days, which the changes were not made on. What the first run showed:
- *Nearby point* was worse than expected: the stray point was believed, and then the real place, a
  few hundred metres away, looked like the jump and was doubted for the rest of the stop. Now nothing
  within 1 km is a jump.
- *Silence first:* 120 of 200 slipped through, and campus was then doubted until the next drive. Now
  the jump back undoes it.
- *Silence on the road* left 42 fake stops, not none: the rule looked at the speed before the
  silence, which says nothing at a light. Now it looks at how long the phone was at that spot.

**What else was not as expected**
- One point while driving makes no fake drive even without the check. It adds the way to the airport
  and back to the length of the real one, which this table doesn't show.
- Ten minutes while driving still costs some drives. In all but one, the car arrived while the
  position was false. In three, the road passes within 1 km of the airport, so there was no jump.
- A moving false position makes no fake drive with the check, but the real place is then doubted
  until the next drive, over three hours a day.

**What it shows.** Once recording is under way, a false position that stays put no longer makes stops
or drives, for minutes or hours, unless the road passes right by it. No real stop was lost because of
the check, and without trouble it changes nothing and never says "not sure".

**Limits.** This checks the rules against disturbances made up from news reports, not recorded ones.
How the phones here behave, for how long, and whether Android mixes the false position with Wi-Fi
is not known. The marked locations in the export of the first weeks will show it.

## Tried on Android

On an emulator (Android 14, 23 December), the phone stood at campus until the stop was recorded, and
was then shown at the airport:
- The stop went on, and no drive was made. After three minutes the notification said that recording
  is paused, and Home that SawAI isn't sure where the driver is.
- 23 seconds after the position was right again, it was recording at the same stop.
- With the app closed by force during the false position, Android brought it back and it still
  doubted the airport.

This also showed a mistake: under "Not sure where you are", the stop still read "still here". It now
shows only when the driver arrived. A real phone with really disturbed GPS has not been tried.

## Not covered

- **Recording started at the false place.** It is saved as a stop, since nothing says otherwise yet.
  No drive leads there, but the stop stays.
- **A false position close to the real one.** Within 1 km there is no jump. One stray point 300 to
  700 m away still ends the stop and makes a short drive, as before.
- **A false position that slides away slowly** or drives around. It looks like a car.
- **A drive that begins or ends while the position is false** for over 15 minutes. It is missing, and
  the stop before it seems to end early.
