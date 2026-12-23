# O5: map-only, fixed rule and SawAI on the same journeys

Written 22 Dec 2026, before the comparison was run. The numbers are in
[evaluation/baselines/tables.md](../evaluation/baselines/tables.md); anything
changed after the first run is listed at the end.

## The three versions

| Version | What it does |
|---|---|
| Map-only | Never speaks first. A driver who wants a stop sets the destination, searches for the stop and adds it. |
| Fixed rule | SawAI's first version (`SuggestRule.fixed`): a stop seen on 3 days is a habit, and is suggested every matching day. |
| SawAI | The need score (`SuggestRule.need`, [need-score.md](need-score.md)): speak, defer or stay quiet. |

The last two run the app's own code, through the same replay as the
Suggestions screen: each day knows only what was recorded before it. Map-only
needs no run: its row follows from the definition.

## The journeys

Ten kinds of driver, ten drivers of each kind, ten weeks each. Commutes, times
and noise differ between drivers. Whether a driver wants the stop is drawn
first, from the kind of driver, and is the same for every version.

| Kind | The stop |
|---|---|
| weekly | Fridays on the way home, 9 times in 10 |
| daily | Every workday on the way to work, 9 in 10 |
| twice | Mondays and Thursdays on the way home, 8 in 10 |
| sometimes | Any workday on the way home, 35 in 100 |
| quits | Fridays, 95 in 100 for five weeks, then never |
| moves | Fridays for five weeks, then Wednesdays, 9 in 10 |
| fades | Tuesdays and Thursdays, from 9 in 10 down to 1 in 10 |
| starts | Mondays and Wednesdays, only from week 5, 9 in 10 |
| deadline | Fridays, but only when leaving early enough to be home by their goal |
| none | Four different shops at random, about one stop every two weeks each |

Drivers answer some suggestions, and the answers count from the next day on:
"Go straight home" to half of the notifications they didn't want, and "Add
stop" to 8 in 10 of the ones they did. They open the app and see a deferred
card 3 times in 10.

## What is measured

- **Relevance:** the share of notifications the driver acted on.
- **Interruptions:** notifications the driver didn't act on, per driver.
- **Coverage:** the share of wanted stops that came with a notification, and
  the share that at least had a card on Home.
- **Search effort:** steps to the stop with an arrival time. Notification: 1
  (Add stop). Deferred card: 2 (open SawAI, Add stop). Nothing: 4 (open the
  map, set the destination, search for the stop, add it). These are counted
  from the screens, not timed. A card only helps if it is seen, so it counts
  as 2 steps 3 times in 10 and as 4 otherwise: 3.4 on average.
- **Kept promise:** of the notifications acted on, the share that arrived by
  the promised time.

## What we expect

1. The need score interrupts less than the fixed rule where habits change
   (quits, moves, fades) or are loose (sometimes, none).
2. It costs coverage: some wanted stops get a card instead of a notification,
   mostly for "sometimes".
3. For steady habits (weekly, daily, twice) the two are nearly the same.

The settings (28 days, 40%, 60%) were chosen before this comparison and are
not tuned on it. A second table shows how much the result depends on them.

## What this can't show

- The journeys are made up. The result depends on the mix of drivers, so the
  table per kind matters more than the total, and there are no p-values: more
  simulated drivers would make any difference "significant".
- Drivers here never change their mind because of a suggestion.
- Satisfaction can't be simulated. It comes from the user trials, as do real
  relevance and battery use.

## After the first run

The first run ([first-run.json](../evaluation/baselines/first-run.json),
drivers 1 to 10 of each kind) used the need score as it was then. In total it
did what we expected: 155 interruptions instead of 675, but 642 of 1,496 wanted
stops with a notification instead of 874.

It also showed a mistake in the score. For "starts" it notified about 26 of 101
wanted stops, the fixed rule about 61. The score counted every similar day in
the last eight weeks, so the weeks before a habit existed counted against it.
It now counts from the first day the stop was made (`NeedSettings.fromFirstStop`).

That change was made because of these results, so they can't also be used to
judge it. The results in tables.md come from ten new drivers of each kind (51
to 60), with the first scoring kept as its own row. They are new drivers, but
drawn from the same ten kinds, so this is a check against luck, not against
the kinds being wrong. 28 days, 40% and 60% were not changed.

Counting unseen cards as 4 steps was also added here, before the second run.
The first version of this page counted every card as 2, which favours SawAI.

## Results

Second run, 100 new drivers, 1,521 wanted stops. All tables, per kind and with
other settings, are in [tables.md](../evaluation/baselines/tables.md); the
figure is [baselines.svg](../evaluation/baselines/baselines.svg).

| | Map-only | Fixed rule | SawAI |
|---|--:|--:|--:|
| Interruptions per driver, ten weeks | 0 | 6.8 | 2.0 |
| Relevance | – | 57% | 78% |
| Wanted stops with a notification | 0% | 59% | 47% |
| ...or at least a card on Home | 0% | 59% | 55% |
| Steps per wanted stop | 4.0 | 2.2 | 2.5 |

Against what we expected:

1. **Fewer interruptions where habits change or are loose: yes.** Quits 5.0 to
   1.7, moves 5.4 to 1.2, fades 8.5 to 3.2, sometimes 16.9 to 2.6, none 22.2
   to 1.6.
2. **It costs coverage: yes, and not only for "sometimes".** Sometimes 53% to
   12%, moves 46% to 19%, fades 62% to 35%, deadline 56% to 37%.
3. **Steady habits the same: yes for weekly and daily** (identical), nearly for
   twice (74% to 68%).

So SawAI is not better on everything. The fixed rule reminds drivers of more
stops and saves slightly more steps; SawAI is right more often when it speaks.
Which one drivers prefer is a question for the user trials.

- **The mix matters.** "none" and "sometimes" make up most of the fixed rule's
  interruptions. Without those two kinds it is 3.7 against 2.0 per driver, and
  69% against 62% of wanted stops.
- **Counting from the first stop** raised "starts" to 60%, next to 63% for the
  fixed rule. Over all drivers it notified about 47% of wanted stops instead of
  43%, for 2.0 interruptions instead of 1.8.
- **The settings matter less than the rule.** With the settings tried,
  interruptions stay between 1.4 and 2.9 per driver. The fixed rule's 6.8 is
  outside that range.
- **"Promise kept" (99 to 100%) says little here.** Simulated drives vary by 8%
  at most, and real traffic doesn't.

## Known weakness: a stop that changes day

When a Friday stop moves to Wednesday, both days share one score. Earlier
Wednesdays and later Fridays without the stop both count against it, so the
score sits near 50% and the new habit waits on Home as a card. A score per
weekday might fix it, at the price of fewer days behind each score. It is not
changed here: a second fix chosen from these results would need another set of
new drivers.
