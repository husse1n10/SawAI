# Class schedule

Code: `lib/learn/schedule.dart` (the classes), `lib/suggest/plan.dart` (what
they change), `lib/screens/schedule_screen.dart`.

The proposal lists "optional schedules" as one of the inputs SawAI learns from.
The driver can type in their weekly classes in **Settings → Class schedule**.
Without them, everything works as before. The schedule stays in the encrypted
database, never leaves the phone, and is deleted with the trip data. The study
report only says whether there was one.

## What it changes

- **In class** (or in a break of up to an hour), SawAI says nothing.
- **Leaving campus:** expected when the day's last class ends, plus how long
  the driver usually stays after it: the median since they entered the
  classes, from the second day on. Before that, a usual departure within the
  hour after class, else the end of class.
- **Going to campus:** Home shows the class and the latest time to leave for
  it (its start, less the drive time and its margin). A usual departure up to
  45 minutes before that still counts as the plan.
- **Suggestions:** a stop that would make them late for class isn't suggested.
- **Ask:** "When should I leave for class?" and "Will I make it to class?" use
  the class time.
- **Which place is campus:** where the car was parked during the most classes,
  at least two. Without a schedule this takes three weekdays between 8:00 and
  17:00, and can pick a workplace.

What it doesn't handle: holidays, cancelled classes and exam weeks. SawAI then
expects a drive that doesn't come, and at worst stays quiet or suggests a stop
too late. An old timetable has to be changed by hand.

## Does it help? (O2, simulated)

**Question.** Suggestions depend on knowing when the driver will leave. How often is the expected
departure right, with and without a schedule, above all when a new term changes the timetable?

**Expected before the first run.** Without a schedule, the departure is unknown for the first weeks
(a routine needs three days), then mostly right, then wrong again for about three weeks after the
change. With one, it is right from the first day of either term, less often than 100% because of
cancelled classes and long stays.

**Design.** 40 simulated students over 12 weeks, with a new random timetable from week 7: three to
five days a week, one or two classes a day. Each has their own drive time (25 to 70 minutes, ±8%),
usual stay after class (0 to 40 minutes) and habit of being early (5 to 25 minutes), all with up to
8 minutes of noise a day. When there are two classes, the last one is cancelled one day in ten. One
day in six they stay one to three hours longer. The schedule is entered the evening before each term
and says nothing about any of that. Each drive is planned knowing only the days before it. A plan
within 15 minutes of the real departure is right. Without a schedule, the closest usual drive counts,
which favours the version without.

| Week | Leaving campus: learned only | with schedule | Leaving for class: learned only | with schedule |
|---|---|---|---|---|
| 1 | 0% | 35% | 0% | 47% |
| 2 | 3% | 78% | 5% | 83% |
| 3 | 29% | 74% | 58% | 90% |
| 4 | 50% | 78% | 100% | 100% |
| 5 | 58% | 71% | 100% | 100% |
| 6 | 66% | 76% | 100% | 100% |
| **7, new term** | 13% | 43% | 23% | 90% |
| 8 | 19% | 72% | 25% | 85% |
| 9 | 40% | 77% | 88% | 98% |
| 10 | 53% | 81% | 100% | 100% |
| 11 | 69% | 85% | 100% | 100% |
| 12 | 72% | 81% | 100% | 100% |

161 to 166 drives per cell. Made by `flutter test tool/schedule_test.dart` (a minute), which also
writes `evaluation/schedule/weekly.json`.

**What it shows.** The schedule is worth most in the first two weeks of a term. After four or five
weeks of the same timetable, learning alone is as good for the drive to class, and close for the
drive home. The expectation was wrong on one point: with a schedule, leaving campus is not right
from the first day (35% and 43%), because SawAI doesn't know yet how long this student stays after
class. It takes two days to learn that.

**Changed after the first run.** The first run (60 other students) showed three problems, fixed
before this table was made with new ones:
1. The stay after class was learned per weekday, from two days on, so one long stay spoiled it:
   week 3 was worse than week 2. It is now learned over all weekdays together.
2. A usual departure counted up to 90 minutes before the latest one, which is one class slot, so
   last term's time was kept. It is now 45 minutes.
3. After one drive at a new hour, the drive time counted as unknown although there were many at
   other hours. All drives between the two places are now used until there are two at that hour.
   This was a bug for every driver, with or without a schedule.

**Limits.** The simulation assumes that students follow the timetable they typed in, which is what
the schedule is good at. How closely real students do is a question for the field study.
