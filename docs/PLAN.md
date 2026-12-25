# SawAI: build plan

SawAI is a proactive, privacy-first road assistant for everyday trips in Lebanon. It
learns a driver's routines from their own trips. It speaks up only when it can save
them time or an errand, for example: "You can stop at the pharmacy and still be home
by 5:55." Everything it learns stays on the phone.

The clickable prototype (`../sawai_app`) fixed the design. This repo is the real app.

## Approach: data first

SawAI can't learn routines without real trips, and trips take weeks to collect. So
the first milestone is a background trip logger, not screens. It runs every day from
now on, and each later milestone is built and checked against the data it collects.

## Milestones

Dates are targets, to be confirmed against the faculty's FYP calendar.

| # | What | Done when | Target |
|---|------|-----------|--------|
| 1 | **Trip logger** (built, to test on a phone): records location in a foreground service and turns it into stops and drives. Data is stored encrypted on the phone, with export and delete. | It runs 3 weeks on my phone. Gaps and battery use are measured. Detected stops are checked by hand against a diary. | early Jan |
| 2 | **Places and routines** (built, waiting on real data): group stops into places, label home and campus from time of day, and find repeated trips (weekday, time window). | Offline on the logged data, it finds my real routines with few false ones. | late Jan |
| 3 | **Drive times** (built, waiting on real drives): compare four estimates with each logged drive: my own past drives, OpenStreetMap (OSRM), Google without traffic, Google with live traffic. Pick on accuracy and cost. | The error of each source against my real drive times is known. | Feb |
| 4 | **Suggestions** (built, waiting on real data): rule-based check of "stop at X and still be home by Y". It speaks only when parked, stays quiet when unsure, and asks once for feedback. | Replaying logged days gives sensible suggestions and few useless ones. | Mar |
| 5 | **Real UI** (built, waiting on real data): Home, Learned and Privacy tabs on real data, plus Settings and a first-run guide, in English and Arabic (RTL). Privacy lists every request that left the phone. | The main flows work on my own recorded days on the phone. | Apr |
| 6 | **Ask SawAI, offers, stops by category** (built, waiting on real data): questions about the driver's own drives, answered on the phone. At most the question leaves the phone, with places and times replaced by tokens, so a small server can name its type with Groq/Llama. Offers and shop lists are downloaded whole and matched on the phone. Suggestions and answers can be read aloud with on-device voices. | Works without leaking places or times. The offline parser and the LLM are compared on a set of real questions. | Apr–May |
| 7 | **Evaluation** (set up, waiting on drivers): a 5-week field study with 5–10 drivers, then the report. Study mode builds a report on the phone that the driver checks and shares; a frozen question set scores both parsers; one script makes the tables and figures, tried on six simulated drivers. Protocol and participant materials in [study/](study/PROTOCOL.md). | Results and the report are written. | May–Jun |

## Decisions so far

- **Platform:** Android only, Flutter. The background location limits on iOS would
  take the timeline on their own.
- **Storage:** on-device SQLCipher. The key is in the Android Keystore. Raw location
  is never uploaded.
- **Logic:** rule-based and explainable before any ML. The data from milestone 1
  decides whether ML is worth it.
- **Recording:** a visible foreground service that the user starts. No hidden
  tracking, and no "allow all the time" permission for now.
  - The price is that SawAI can't start again by itself after the phone
    restarts or the app is updated: Android 14 refuses. So it says so, with a
    notification that starts recording again on a tap or keeps it off. It also
    looks every half hour, without waking the phone, in case Android closed the
    app, and repeats the reminder at most once a day.
  - When the phone's location is switched off, the driver is told and the
    current stop or drive ends at the last known location. Waiting it out would
    record a stop that never happened, or one drive hours long.
  - When the phone closes SawAI without warning (a dead battery, a restart, an
    update), the stop it was in ends when it was last seen there. Left open, it
    would count until today: one short stop at campus could become "home".
    If Android brings SawAI back by itself, it goes on with the stop or drive it
    was in, from what was recorded: a drive keeps its start and its origin.
  - A stop is confirmed after 4 minutes. When the driver starts recording and
    leaves sooner, the drive still starts from there if it is a place SawAI
    knows. Already driving at the first location, it may just be passing by, so
    then only the place it was last at counts. Somewhere new, the origin stays
    unknown and the drive isn't used for routines.
  - GPS is disturbed in the region, and phones are shown at Beirut airport. A
    location no car could have reached is not believed, nor what follows from
    it, until the phone is back or drives around at the new place. Nothing is
    learned or suggested from it, and after three minutes the app says it isn't
    sure where you are. Doubted locations are kept, marked, for the evaluation.
    Rules, limits and a simulation in [wrong-locations.md](wrong-locations.md).
  - After more than 15 minutes without a believable location, a drive counts
    only if the car is still on the road. Otherwise its start or end isn't
    known, and it is left out.
- **Drive-time comparison:**
  - *Past drives* are the median of earlier drives between the same two places,
    preferring the same time of day and the same kind of day (weekday or
    weekend). Only drives that ended before the one being checked are used.
  - *OSRM and Google without traffic* give the same answer whenever asked, so
    they are asked once per pair of places.
  - *Google with traffic* refuses past departure times for driving, so it is
    asked live: when the driver leaves a place, for the one or two places
    they usually drive to from there at that time.
  - Online estimates are off until the user turns them on. Each request sends
    two place centres rounded to about 100 m, and nothing else.
  - The Google key is given at build time (`--dart-define`) and never
    committed. Without it, only past drives and OSRM are compared.
- **Suggestions:**
  - SawAI speaks only while parked, from 30 min before to 20 min after the
    usual departure from that place on that weekday.
  - With a class schedule (optional, typed in), the end of the last class
    gives the departure instead, SawAI stays quiet in class, and a stop must
    not make the driver late for class. Details and a simulated comparison in
    [schedule.md](schedule.md).
  - A suggestion is a notification of its own, with a sound and a pop-up. It
    used to replace the text of the recording notification, which Android keeps
    silent, so it was easy to miss in the few minutes it is good for. It comes
    at most once a day for each stop (twice with phone use, below), goes away
    when the driver leaves, answers or runs out of time, and can be silenced by
    itself in Android's settings.
    A locked phone set to hide sensitive content shows only "SawAI has a
    suggestion", without the place or the time.
  - Phone use (optional, Android only, off by default): opening Google Maps or
    Waze while parked counts as leaving now, for the closest expected drive up
    to 3 hours away. SawAI reads only when a map was last opened and doesn't
    keep it. In a simulation, days with an unusual departure get the right time
    in about half the cases instead of almost never. Rules, simulation and
    limits in [phone-use.md](phone-use.md).
  - The stop must be a usual short stop on that weekday on the way to the
    usual next place. Not today if it was already suggested, already visited,
    or turned off by the user.
  - The usual stop can be one place, or one kind of shop: "a café, weekdays
    around 7:45", whichever café it is. The same rules decide, and then the
    ranking names the café on today's road. It needs the downloaded shop
    lists. Rules, simulation and limits in [kind-needs.md](kind-needs.md).
  - A need score decides whether the stop is wanted: the share of similar past
    drives with the stop, counted from the first time it was made, where a
    drive counts half as much after 28 days and each dismissal counts as one more drive without it. 60% or more speaks,
    40–60% waits on Home without a notification (deferred), less stays quiet.
    Details, and what else was considered, in [need-score.md](need-score.md).
    The first rule, which always spoke, stays as the fixed-rule baseline.
    Map-only, the fixed rule and SawAI are compared on the same simulated
    journeys (O5) in [baselines.md](baselines.md).
  - Each leg uses past drives (2+, at that time of day if there are enough,
    else at any time), with a 10 min margin until 3 drives have
    been compared, then their typical error. Otherwise an online estimate
    corrected by its measured bias, only once 3 drives have been compared.
    A margin over 15 min means unsure, and SawAI stays quiet.
  - The promised time is departure + both legs + the usual stop length +
    the combined margin, rounded up to 5 min. When their stops there aren't
    always as long (a meal), the margin also covers nine in ten of them. It
    must not pass the user's "be home by" goal.
  - Answers ("Add stop", "Go straight home", "Don't suggest this place" or
    "Don't suggest cafés")
    and the one "was it useful?" question are stored for the evaluation.
  - A replay runs the same rules over every recorded day, using only what
    was known before each moment. It reports how often the stop was made and
    whether the promised time held.
- **Ask SawAI:**
  - The language model only names the question type ("can I stop", "when
    should I leave", "fuel on the way", about 11 in all). The phone works out
    the answer from its own data with the same rules as the suggestions. This
    is stricter than sending a redacted summary: no place, time or drive
    leaves the phone.
  - Before a question leaves, place names become P1, P2, clock times T1,
    amounts of money M1, and other numbers #. A name counts in any Arabic
    spelling, and so does one word of it ("Nour" for "Nour Pharmacy"). The
    server refuses anything that still looks like coordinates. What was sent is shown under the question and in Privacy.
  - A built-in parser reads English, Arabic and Lebanese Arabizi questions
    offline. Online parsing is off until the user turns it on. Comparing the
    two on real questions is part of the evaluation.
  - Questions and answers are kept only while the app is open, except in
    study mode (see Evaluation).
- **Offers and stops by category:**
  - The phone downloads the whole list for Lebanon (offers, and shops by kind
    from OpenStreetMap) and matches it itself, so the server never learns
    where the driver goes. Downloads are off until the user turns them on.
  - A shop is on the way if it is within 300 m of the road last driven between
    the two places, away from the first and last 200 m. The extra time is the
    detour at 25 km/h plus a usual stop for that kind of shop. For someone who
    always stops on the way, the two halves of the drive are joined, for the
    road and for the time it takes.
  - Shops are ranked by extra time, the driver's own habit, verified offers
    they can use within their budget, and the food they like (O3). Those that
    miss the goal go last. When there is no time for the usual stop, Home names
    one of its kind that still fits.
    Rules and a simulated comparison in [ranking.md](ranking.md).
  - The offers are samples for now, and the app says so.
- **Voice:**
  - Suggestions and answers can be read aloud with the phone's own speech
    engine, using only voices installed on the phone, so the text is never
    sent to a speech server. A setting (off by default) reads a new
    suggestion aloud when it shows up while the app is open.
  - No voice input for now: Android's speech recognition sends the audio to
    Google on many phones. Reading a suggestion aloud from the background
    service, with the app closed, is not built yet.
- **On the road:**
  - While somebody drives, one dark screen covers the app: the time left, where
    to, and the stop they added, in large type, with one large button that reads
    it aloud. No questions, lists or typing; those come back when they park,
    where they were left. The proposal asks for distracting interactions to be
    deferred while driving.
  - Driving means two locations at 7 m/s (25 km/h) or more since leaving the last
    stop, until the car has stood still for 2 minutes. Walking doesn't count, a
    red light doesn't end it, and after 15 minutes without a location the app
    opens as usual.
  - "I'm not driving" opens it for the rest of that drive: SawAI can't tell a
    passenger from a driver.
  - Directions to a stop open the driver's own map app (Google Maps, Waze or any
    other), only on a tap. That app gets the stop's position and nothing else:
    no name, and not where the drive goes after. It is listed in Privacy. In private mode SawAI asks first:
    it sends nothing itself, but the map app may go online.
  - After "Add stop" on the notification, the notification itself offers the
    directions, until the driver leaves.
- **App layout:**
  - Five tabs: Home (today's status, the next or current drive, a
    suggestion or why SawAI is quiet, today's timeline), Learned (routines,
    places, how SawAI decides), Ask, Offers, and Privacy (recording, what left
    the phone, export and delete). Settings opens from Home.
  - Arrival is a state of Home. Driving covers the whole app (above).
  - When SawAI is quiet, Home says why in plain words (no usual stop on this
    drive, not sure of the time, would be late), so the rules can be checked
    by eye on real days.
  - Every request that leaves the phone (online maps, the SawAI server) is
    logged on the phone, sent or failed, with exactly what it carried.
    Privacy shows the log and the total.
  - Private mode blocks all of them with one switch, in the app and in the
    recording service. Every request goes through one gate, which refuses while
    it is on, or if the setting can't be read. A refused request is not in the
    log: it never left. The other switches keep their positions for later.
    Lists already downloaded still work.
  - A fresh install sends nothing by itself. Checked on an Android 14 emulator
    (23 Dec 2026) with Android's per-app data counters: no traffic from SawAI
    through the first screen, in both languages. The fonts used to be
    downloaded from Google there; they now come with the app.
  - What the app promises about privacy is checked with made-up records, on the
    computer and on an Android (O4): [privacy.md](privacy.md).
- **Evaluation:**
  - Study mode is opt-in, with a participant code. While it's on, the phone
    also keeps each redacted question, its type, where it was parsed and the
    "did this answer your question?" reply.
  - The study report is made on the phone from counts and minutes: no
    coordinates, place names or times of day, and questions only if the
    driver ticks the box. The driver sees the whole file and shares it
    themself; nothing is uploaded.
  - Recording sessions are logged (start, stop, started again by Android), so
    the report can count unexpected stops, gaps and lost time.
  - Five weeks, not three: a weekly stop becomes a routine in week 3, so it can
    only be suggested from week 4.
  - The question set (120 questions in English, Arabic, Lebanese and Arabizi)
    was frozen before either parser was run on it, with its SHA-256 recorded.
    The parsers are not tuned on it.
- **Map:** Home uses cards for now. Google's terms forbid showing Routes API
  results on a non-Google map, so the map follows from the drive-time source
  chosen in milestone 3: an offline OpenStreetMap map if past drives and OSRM
  are close enough, a Google map if live traffic is needed. Decided once real
  drives show which one wins.

## Risks and how they get tested

| Risk | Test |
|------|------|
| The phone maker kills background apps (Xiaomi, Samsung, Huawei) | Logger gaps over 3 weeks, and the "Last location" time on screen. A reminder when recording stopped by itself, so a kill costs hours and not days. Try on 2–3 phone brands. |
| Battery use | Measured by the app in study mode, parked and moving apart, plus a bench test with recording on and off ([performance.md](performance.md)). Lower the GPS rate if it's too high. |
| Bad GPS indoors or in tunnels gives fake stops or misses stops | Stop detection checked against a written diary for one week. A stray point 300–700 m away still makes a short fake drive. |
| Disturbed GPS shows the phone somewhere else | Simulated ([wrong-locations.md](wrong-locations.md)): a false position that stays put makes no stops or drives any more, unless recording starts there. On the phone: look at the locations marked `suspect` in the export, and whether they were really wrong. |
| The drive-time API is wrong or expensive for Lebanese roads | Milestone 3 compares providers on real drives before committing. First sign: OSRM gives Beirut to Zahle as 41 min, well under a usual real drive. |
| OSRM's public server is best-effort, one request a second, and can be withdrawn | Fine for one driver's comparison. A deployment would run its own OSRM with the Lebanon map. |
| Suggestions come too late or too often to help | Replay on the logged days before the field study: how many suggestions, how many were acted on, and how often the promised time held. |
| The language model misreads Lebanese Arabic or Arabizi | Score the offline parser and the LLM on the frozen question set, then on the questions drivers share. Wrong types must give a harmless answer, never a wrong promise. First sign: the phone's parser gets the type right for 60% of the 120 questions, 36% in Arabizi; 32 of its 48 misses fall back to the "what I can answer" reply. |
| Too few suggestions in five weeks to judge them | The simulated dry run: a driver whose only stop is weekly, and who skips it one time in five, got none. Recruit drivers with a stop twice a week or more, and report the replay over all recorded days alongside. |
| OpenStreetMap misses shops in Lebanon | Check the shop lists on the roads I drive against the shops I know. First sign: 1,031 pharmacies and 1,154 fuel stations are mapped, but only 183 ATMs. |
| Privacy and ethics approval for the study | Ask the supervisor early. Participants consent, and data stays on their phones. |

## Questions for the supervisor

1. What are the FYP deadlines and deliverables (proposal, midterm, final, defense)?
2. Does the field study need ethics approval or consent forms?
3. Is there a budget for a paid maps API, or should it stay on OpenStreetMap?
4. Are real offers from businesses expected, or are labelled sample offers
   enough for the demo?
