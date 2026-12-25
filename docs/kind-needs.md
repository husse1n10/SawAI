# Needs that aren't tied to one place (O2)

The proposal says SawAI will "estimate a possible need before ranking a location". Until now it only
knew needs at one place: *the* pharmacy, on Fridays. Someone who gets coffee every morning, at
whichever café is handy, never had a routine, because no single café reached three days.

Now SawAI also learns "a café, weekdays around 7:45, on the way to campus". It scores that need, and
then picks the café for today's drive with the ranking of [ranking.md](ranking.md).

Code: `lib/learn/shop_habits.dart` (which stops count as what), `lib/suggest/kinds.dart` (which habit
goes first), `lib/stops/pick.dart` (the shop).

## The rules

**What kind of stop it was.** A stop counts for a shop on the map within 100 m of where the driver
parks. In a town several kinds are often that close: then it is the kind found at the most of the
different places they stop at, and the nearest one if that doesn't tell. It must be reached by car
and last 45 minutes or less. Home and campus never count. This needs the shop lists, which are
downloaded for all of Lebanon only if the driver turns that on. The matching happens on the phone.

**The same rules, on a different view.** Every such stop is relabelled "a café", whichever café it
was. The routine finder, the need score, the drive times and the replay then run unchanged on the
relabelled drives. So a kind of shop needs the same evidence as a place (3 days in 8 weeks, at about
the same time), speaks from 60%, waits on Home from 40%, and counts each dismissal. There is no
second set of numbers to choose or explain.

**At least two different shops.** With only one, it is a habit at that place, and the older rule
covers it.

**Which goes first.** A place the driver always goes to is the better suggestion, so its rules run
first. The kind is tried when they don't lead to a notification. Both count as one: after a
suggestion for a café, SawAI doesn't suggest another one that day.

**Which shop.** The first in the ranking (detour, own habit, verified offers) on the road driven
last time, that they didn't ask not to hear about and that still meets their goal. If there is none,
SawAI stays quiet, and Home says that it knows no shop that fits. A shop without a name on the map is
skipped: the driver couldn't look for it.

**What it says.** The need first, then the place: "Café on your way: Stories". Under it: "You usually
stop at a café: Thursdays. This one is about 8 km from here."

**The promised time** comes from their own earlier drives with such a stop. If the chosen shop is
further off the road than that allows for, the later time is promised.

**Saying no.** "Don't suggest cafés" turns off the whole kind, and each café they usually go to.
Suggestions can be allowed again on the Suggestions screen, as for a place.

## Does it help? A simulation

**Written before the first run.** 150 simulated drivers, 25 of each kind below, ten weeks each. Each
has a road between two real fuel stations 4 to 20 km apart, with real shops along it (OpenStreetMap).
They park up to 60 m from the shop, and the phone's error is about 15 m more.

| Driver | The stop, on workdays on the way to work |
|---|---|
| different | 8 mornings in 10, a different shop of the same kind each time |
| favourite | the same, but 7 times in 10 at their favourite |
| one shop | 8 in 10, always the same shop |
| unmapped | like "different", but 4 shops in 10 aren't on SawAI's map |
| errands | 4 in 10, any kind of shop, whichever is there |
| visits | 4 in 10, 10 to 40 minutes at one of five friends. They live up to 300 m from a shop on the road, since that is where towns are |

The last two have no need for SawAI to find. "Visits" is the dangerous one: in a Lebanese town there
is often a pharmacy or a station within 100 m of anywhere.

Compared: SawAI until now (places only) and with kinds. Both run in the app's own replay, which knows
only what came before each day. Drivers answer "Go straight" to half of the suggestions they don't
want.

- **Coverage:** wanted stops that came with a notification.
- **Relevance:** notifications followed by a stop of that kind.
- **Unwanted:** notifications not followed by one, per driver in ten weeks.
- **Wrong kind:** drivers told about a kind of shop they never went to.

**Expected:**
1. "Different" goes from almost no coverage to more than half.
2. "Favourite" gains a little, and "one shop" stays the same.
3. "Unmapped" gains clearly less than "different".
4. "Errands" and "visits" get more unwanted notifications than before, but fewer than 2 per driver in
   ten weeks. If "visits" gets more, 100 m is too far for this and has to shrink.

### The first run, and one change

The first run used drivers 1 to 25 of each kind, and a simpler rule: a stop counted for the *nearest*
shop (`evaluation/kind-needs/first-run.json`).

| Driver | Coverage, places only | Coverage, with kinds | Unwanted, places only | Unwanted, with kinds |
|---|--:|--:|--:|--:|
| different | 1% | 50% | 2.2 | 8.5 |
| favourite | 17% | 51% | 5.4 | 9.8 |
| one shop | 73% | 73% | 7.4 | 7.4 |
| unmapped | 4% | 12% | 2.4 | 4.4 |
| errands | 0% | 2% | 0.2 | 1.2 |
| visits | 0% | 1% | 1.2 | 1.3 |

"Different" varied from 5% to 79% between drivers. The cause: one stop in eight was counted as the
wrong kind, and every time the right kind was also within 100 m. A café next to a pharmacy became a
pharmacy, and the habit fell apart. So the rule now looks at which kind their stops have in common.

### The result

25 new drivers of each kind (51 to 75), with both rules, so that the change isn't judged on the
drivers that led to it (`evaluation/kind-needs/results.json`):

| Driver | Version | Coverage | Relevance | Unwanted | Wrong kind |
|---|---|--:|--:|--:|--:|
| different | places only | 1% | 14% | 2.2 | – |
| | nearest shop | 47% | 70% | 8.4 | 0 of 25 |
| | **in the app** | **63%** | **75%** | **8.3** | **0 of 25** |
| favourite | places only | 23% | 57% | 6.8 | – |
| | nearest shop | 59% | 69% | 10.6 | 0 of 25 |
| | **in the app** | **63%** | **71%** | **10.4** | **0 of 25** |
| one shop | places only | 72% | 79% | 7.6 | – |
| | nearest shop | 72% | 79% | 7.6 | 0 of 25 |
| | **in the app** | **72%** | **79%** | **7.6** | **0 of 25** |
| unmapped | places only | 2% | 27% | 1.9 | – |
| | nearest shop | 19% | 58% | 5.6 | 2 of 25 |
| | **in the app** | **22%** | **60%** | **6.0** | **2 of 25** |
| errands | places only | 0% | 17% | 0.2 | – |
| | nearest shop | 1% | 16% | 1.0 | – |
| | **in the app** | **1%** | **8%** | **1.4** | – |
| visits | places only | 0% | 3% | 1.1 | – |
| | nearest shop | 1% | 11% | 1.7 | 10 of 25 |
| | **in the app** | **1%** | **11%** | **1.9** | **14 of 25** |

The first four skip the stop one morning in five, so relevance can't go much above 80%. When a stop
was notified and made, the promised time held at least 98% of the time in the app's version, except
for "visits": 5 times out of 6 (3 before the change under "Places to eat").

Against what was expected:

1. **Met.** "Different" goes from 1% to 63%. With the first rule it was right at the line (50%).
2. **Half wrong.** "One shop" is unchanged, but "favourite" gains a lot, not a little: 23% to 63%. A
   favourite chosen 7 times in 10, on 8 mornings in 10, is visited on about 60% of mornings: right at
   the bar for a notification.
3. **Met.** "Unmapped" reaches 22%, a third of "different". What OpenStreetMap doesn't have, SawAI
   can't learn.
4. **Met, but only just for "visits".** 1.9 unwanted per driver against a limit of 2. More than half of
   the drivers who only visit friends were told at least once about a kind of shop they never go to
   (25 notifications for 25 drivers in ten weeks). The new rule makes this slightly worse than the first
   one. The distance stays at 100 m, and "Don't suggest pharmacies" ends it.

More suggestions also means more unwanted ones. "Different" goes from 2.2 to 8.3 in ten weeks: 174 of
those 208 came on mornings without a stop, and in the other 34 SawAI counted their stop as another
kind. Silent cards on Home rise for the drivers who don't need them: from 1.4 to 8.5 for "errands" and
from 6.0 to 9.7 for "visits".

An earlier version of this second run let the replay use later days to tell which kind of shop a stop
was. That is corrected here, and it moved no figure in the table by more than one driver, one point or 0.1.

## Places to eat

The restaurant list came later: 1,947 places to eat, more than any other kind. A meal also takes
longer, so a stop counts for one up to 90 minutes instead of 45. Both make it easier to take another
stop for a meal.

**Written before the first run.** The same 150 drivers (51 to 75), who never go to eat, with the
restaurants added to SawAI's map. And 25 new ones, "meals": 8 mornings in 10, 15 to 70 minutes at a
different place to eat each time. `flutter test tool/food_needs_test.dart` (a minute).

**Expected:**
1. "Different" loses at most 5 points of coverage: the kind their stops have in common still wins.
2. "Visits" goes over the limit of 2 unwanted per driver, since a visit to a friend now looks like a
   meal more often. If so, the rule for places to eat has to be stricter.
3. "Meals" gets a notification for more than half of its stops.

**The first run, and one change.** "Meals" got a notification for 62% of its stops, but the promised
time held for only 376 of 618 (61%). The promise used the usual length of the stop, and only added a
margin for the driving. That is fine for a pharmacy, and wrong for a meal that takes 15 minutes one
day and 70 the next. So the margin now also covers nine in ten of the driver's own stops there. A
stop that is always about as long (within 5 minutes) changes nothing. Meals of 60 to 90 minutes were
also left out when learning the habit, and now count.

**The result**, with 25 more drivers (76 to 100) that the change wasn't made for
(`evaluation/kind-needs/food.json`):

| Driver | Restaurants on the map | Coverage | Relevance | Unwanted | Kept promise | Wrong kind |
|---|---|--:|--:|--:|--:|--:|
| different | no | 63% | 75% | 8.3 | 98% | 0 of 25 |
| | yes | 63% | 75% | 8.3 | 98% | 0 of 25 |
| favourite | no | 63% | 71% | 10.4 | 99% | 0 of 25 |
| | yes | 62% | 70% | 10.4 | 99% | 0 of 25 |
| one shop | no | 72% | 79% | 7.6 | 99% | 0 of 25 |
| | yes | 72% | 79% | 7.6 | 99% | 0 of 25 |
| unmapped | no | 22% | 60% | 6.0 | 99% | 2 of 25 |
| | yes | 22% | 60% | 5.9 | 99% | 5 of 25 |
| errands | no | 1% | 8% | 1.4 | 3 of 3 | – |
| | yes | 1% | 13% | 1.4 | 5 of 5 | – |
| visits | no | 1% | 11% | 1.9 | 5 of 6 | 14 of 25 |
| | yes | 2% | 14% | 2.0 | 7 of 8 | 14 of 25 |
| meals | yes | 67% | 77% | 8.2 | 93% | 0 of 25 |
| **meals, new drivers** | **yes** | **62%** | **75%** | **8.5** | **95%** | **1 of 25** |

1. **Met.** "Different" loses nothing.
2. **Wrong, but only just.** "Visits" goes from 47 to 49 unwanted notifications for 25 drivers: 1.96
   each, against a limit of 2. The rule stays as it is.
3. **Met.** 62% for the new drivers.

What the restaurants do cost is in "unmapped", where the driver's real shops are often missing: 14
notifications named the wrong kind of shop, up from 2, for 5 drivers instead of 2. A restaurant next
door is then the only thing SawAI sees. "Don't suggest places to eat" ends it.

## Limits

- Simulated drivers, on straight roads. Real drives decide.
- The replay and the simulation don't check whether a shop could be named that day. The app does, and
  stays quiet if not, so real coverage is a little lower.
- A stop shorter than about four minutes isn't seen as a stop at all, so a quick ATM or fuel stop is
  often missed.
- Only the seven kinds of the shop lists.
- SawAI names the shop and says how far down the road it is, but doesn't guide the driver there.
- While driving, Home guesses where they are heading from places only, not from kinds of shop.
