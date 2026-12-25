# Which stop on the way comes first (O3)

O3 asks SawAI to "rank feasible actions using route data, preferences and verified local offers".
Until now, "Pharmacy on the way?" listed the first three shops in the order of the road. This is the
ranking that replaced it. It runs on the phone (`lib/stops/rank.dart`), on shop and offer lists that
are the same for everyone, so no request says where the driver goes or what they want.

## The rules

**What is feasible**
- Within 300 m of the road driven last time, and not next to where the drive starts or ends. If they
  always stop on the way, that road is the two halves joined.
- While driving, still ahead. If the phone is more than 500 m from the usual road, SawAI says it
  can't tell what is ahead.
- Shops that would make the driver miss their "be home by" goal, or their class, go last and say so.
  Places they asked not to hear about go after the others.

**The order.** One score, in minutes, the lowest first:

    detour − 5 × habit − 3 if there is an offer they can use − 3 if it serves food they like

- *Detour:* there and back from the road at 25 km/h. All shops of a kind get the same time inside.
- *Habit:* the share of the driver's stops at this kind of shop that were at this one. A stop counts
  half after 28 days, as in the need score, and one is added to the total so that a single visit
  isn't a habit yet. A stop counts for the nearest shop within 100 m of where they park, if it
  lasted 45 minutes or less. Home and campus never count.
- *Offer:* verified, not over, not a sample, and for everyone, or for students if the driver turned
  on "I'm a student" in Settings. Within their budget, if it has a price.
- *Food:* for places to eat, a kind of food the driver chose in Settings. Added later, with the
  budget ("Budget and food" below); neither was in the simulation.

So a verified offer is worth a three-minute detour, one earlier visit doesn't outweigh it, and a
shop they always go to does. The weights are choices, not learned: with a few stops a week there is
too little data per driver to fit them.

## Budget and food

Added in December 2026, for the example in the proposal: a meal within a student's budget, at a
place on the way with a verified discount.

- **The budget** is the most the driver wants to spend at a stop, chosen in Settings ($3 to $30, or
  no limit). Prices come from the offer list: `price` is what one person pays with that offer.
  An offer over the budget doesn't count. If all SawAI knows of a shop is over the budget, the shop
  goes after the others, and is never the one a suggestion names.
- **A price nobody knows is not a price that fits.** The map has no prices, so most shops have none.
  They keep their place in the order, and SawAI doesn't claim that they fit.
- **A question can ask for both:** "Pizza under $5 on the way?" puts places known to have it first,
  in place of the budget in Settings. Pizza at an unknown price still goes before a cheap burger.
  When there is none, SawAI says it doesn't know of one and shows what there is, with "price not
  known". Amounts can be in dollars or pounds ("450 ألف"), at 89,500 pounds to the dollar.
- **Privacy.** The budget and the kinds of food stay on the phone. In a question, an amount becomes
  M1 before anything is sent, as places and times do. The phone reads the amount and the kind of
  food itself, also when the server names the question type.
- **What places serve** comes from OpenStreetMap. Of 1,947 places to eat in Lebanon, 385 (20%) said
  something SawAI knows on 24 December 2026. The name says it for 188 more ("Urban Sushi"), so it is
  known for 573 (29%). That is why it only moves a place up, and never takes one out.
- A meal can take 90 minutes and still be a stop at that place. Other shops keep the 45.

## Where it shows

- **Ask:** the best three, each with the extra time, the arrival, how often they stopped there, and
  the offer. "Can I get fuel and still be home by 6?" now checks every shop on the way. Before, it
  checked the first three and could wrongly say no.
- **Home, no time for the usual stop:** when the usual pharmacy would make them late, Home names one
  on the way that doesn't, with the arrival time.
- **Home, with a suggestion:** one line if the usual stop, or another shop of its kind on the way,
  has an offer they can use.

- **A habit at a kind of shop** (added later, [kind-needs.md](kind-needs.md)): the first shop in the
  ranking is the one the suggestion names.

When the usual stop is one place, SawAI never sends a notification for another shop. The need score is
then about that place, and says nothing about wanting a different one.

## Does it help? A simulation

**Written before the first run.** 400 simulated drivers. Each has a straight road between two real
fuel stations 4 to 20 km apart, one kind of shop, and the real shops of that kind along the road
(OpenStreetMap, at least four). What a driver wants is hidden from SawAI:
- how much they like each shop (0 ± 2 minutes), the same on every trip
- the real detour, 1 to 2 times SawAI's estimate, since roads aren't straight
- what an offer is worth to them, 0 to 6 minutes; half are students
- a whim per shop and trip (0 ± 1 minute), left out of the results

One shop in ten has an offer: half of them for students only, 70% verified, and only half of the
unverified ones are real. Earlier stops were chosen by the driver without knowing the offers, as
today. The best shop is the one they would pick knowing everything.

| Version | Order |
|---|---|
| Road order | As the driver passes them: SawAI until now |
| Closest to the road | What a map search along the route gives |
| SawAI | The score above |

Also SawAI without the habit, without offers, and with both weights halved and doubled.

**Expected:** with no earlier stops, SawAI is a little better than closest to the road, from offers
alone. From three stops on it is clearly better. Road order is about as good as chance. Halving or
doubling the weights changes the first pick's share by less than 5 points.

## Results

400 drivers with 4 to 55 shops each, half of them with 10 or more. Picking at random would put the
best shop first 12% of the time. Made by `flutter test tool/ranking_test.dart` (seconds), which also
writes `evaluation/ranking/results.json`.

| Version | Earlier stops | Best shop first | Best shop among the three shown | Minutes lost with the first |
|---|---|---|---|---|
| Road order (before) | any | 10% | 39% | 3.7 |
| Closest to the road | any | 21% | 51% | 2.8 |
| **SawAI** | 0 | 28% | 59% | 2.1 |
| **SawAI** | 1 | 54% | 78% | 0.9 |
| **SawAI** | 3 | 61% | 87% | 0.7 |
| **SawAI** | 10 | 71% | 91% | 0.5 |
| without offers | 3 | 58% | 81% | 0.8 |
| without offers | 10 | 67% | 85% | 0.6 |
| weights halved | 3 | 62% | 86% | 0.7 |
| weights halved | 10 | 68% | 88% | 0.6 |
| weights doubled | 3 | 60% | 87% | 0.8 |
| weights doubled | 10 | 70% | 91% | 0.6 |

Without the habit, SawAI stays at its "0 stops" row however many there were.

**What it shows.** Nothing was changed after the first run, and what was expected held. Most of the
gain comes from the habit. Offers matter most before SawAI knows the driver, and add 1 to 4 points to
the first pick after that. The exact weights matter little: halving or doubling them moves the first
pick by 3 points at most.

**Limits.** This checks that the rules do what they are meant to, not that drivers like the result.
The simulated drivers care about exactly the things SawAI looks at (extra time, a favourite shop,
offers), in proportions it doesn't know. Real ones also care about price, opening hours, parking and
which side of the road it is. The field study has to show how often drivers go to the first shop.

## Not covered

- **Opening hours.** OpenStreetMap has them for 146 of about 1,940 places to eat in Lebanon (8%), 48 of
  585 cafés, and 16 of 1,031 pharmacies (24 December 2026). Leaving closed shops out would need
  hours for most of them, so SawAI doesn't use the few there are. Google Places has more, but asking
  it would tell Google which shops are on the driver's road.
- **A signed offer list.** "Verified" is a field in the list, trusted because it comes from the SawAI
  server over HTTPS. A signature would let the phone check it whoever hands it out.
- **Shops further than 300 m from the road.** The detour is measured in a straight line, which is
  too optimistic for longer ones, above all in the mountains. This leaves out the driver's own shop
  too when it is that far: Home still suggests it, from the drives they really made there.
- **The sample offers** are for shops that don't exist, so they never move a shop up. For a demo,
  build with `--dart-define=SAWAI_SAMPLE_OFFERS=true`.
