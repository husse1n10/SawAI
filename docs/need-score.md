# Need score and defer

Approved 22 Dec 2026. Code: `lib/suggest/need.dart` (the score),
`lib/suggest/engine.dart` (the decision).

## Why

The first rule treated any stop seen on 3 days in the last 8 weeks as a habit
and suggested it every matching day. A driver who quit a weekly stop kept
being told about it for about five more weeks, and "Go straight home" changed
nothing. The proposal asks for recent trips to weigh more, and for recent
dismissals to count, before SawAI stays silent, defers or speaks.

## The score

Look at the last 8 weeks of drives that left the same place, within 60 minutes
of the usual departure, on the weekdays the stop happens on. One entry per day.
Start at the first day with the stop: earlier days say nothing about a habit
that didn't exist yet. (Added after the first O5 run, see
[baselines.md](baselines.md).)

    weight = 0.5 ^ (age in days / 28)
    score  = (weights of days with the stop + 1)
             / (weights of all days + weights of dismissals + 2)

- A drive from 4 weeks ago counts half as much as one from today.
- The +1 and +2 pull the score towards 50% while there is little history, so
  few drives can't give a confident score.
- A dismissal is a suggestion for this stop answered "Go straight home" or
  rated not useful. It counts as one more day without the stop.
- The stop can also be one kind of shop, whichever shop it is
  ([kind-needs.md](kind-needs.md)). The score is the same.

| Score | Decision | What the driver sees |
|---|---|---|
| 60% or more | Speak | Notification with a sound, and the card on Home |
| 40% to 60% | Defer | No notification. The card waits on Home until 20 min after the usual departure |
| Under 40% | Quiet | Home says why |

The other checks are unchanged and come after the score: both drive times
known well enough, and home before the goal. When several stops are possible,
the highest score goes first.

A deferred suggestion that nobody answered is never followed by "was it
useful?": the driver may not have seen it.

## What else was considered

- **A trained model:** too few drives per person, and it couldn't say why.
- **Only shortening the 8 weeks:** weekly stops would never be learned, and
  dismissals would still be ignored.

## Baseline

`SuggestRule.fixed` is the first rule, unchanged. The replay runs either one
over the same days, which is the "fixed-rule" side of objective O5. The
comparison, with map-only, is in [baselines.md](baselines.md).

## What the simulations show

- Maya stops for five Fridays, then quits. The fixed rule makes 5 unwanted
  notifications; the need score makes 2, then 2 deferred cards, then goes
  quiet (`test/need_test.dart`).
- The six dry-run drivers never quit a stop, so nothing is gained there, and
  one loses out: P06 had stopped on 4 of 7 similar days (55%), so two
  suggestions they would have followed were deferred. That is the price of the
  60% bar.
- Over 100 simulated drivers, SawAI interrupts 2.0 times in ten weeks and the
  fixed rule 6.8, but it notifies about 47% of the wanted stops and the fixed
  rule about 59% ([baselines.md](baselines.md)).

## Still a guess

28 days, 40% and 60% were chosen by hand. Tune them on real drives: the score
is stored with each suggestion and is in the CSV export.
