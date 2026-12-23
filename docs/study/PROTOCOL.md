# SawAI field study: protocol

Milestone 7. A five-week study with 5–10 drivers, run after the pilot on my own
phone. Draft until the supervisor confirms the deadlines and whether ethics
approval is needed (questions 1 and 2 in [PLAN.md](../PLAN.md)).

## Research questions

| # | Question | Measured by |
|---|---|---|
| RQ1 | Can a phone learn a driver's places and routines from passive logging? | Recording coverage and gaps; routines found, and how many the driver marks right or wrong; home and campus found. |
| RQ2 | How close are drive-time estimates to real drives on Lebanese roads, by source? | Median absolute error and bias of past drives, OSRM, Google and Google with traffic, against each recorded drive. |
| RQ3 | Are the stop suggestions right, and are they useful? | Suggestions per week, with a notification or deferred (only waiting on Home); the driver's answer; whether they stopped; whether they arrived by the promised time; the "was it useful?" answer. The replay over every recorded day as a second view. |
| RQ4 | How little can leave the phone while this works? | Requests per day by service, and which online features each driver turned on. |
| RQ5 | How well are drivers' questions understood offline and by the language model, in English, Arabic and Arabizi? | Accuracy on a fixed, labelled question set; in the study, the share of questions understood and the "did this answer your question?" answers. |
| — | Is it usable, and do drivers trust it? | System Usability Scale, a few trust and privacy items, and a short interview. |

## Participants

- 5–10 adults who drive in Lebanon on most weekdays, mostly the same routes,
  with an Android 10+ phone.
- Recruited from the university (students and staff) and people I know.
  A convenience sample: the results describe these drivers, not drivers in
  general.
- When recruiting, I ask about regular stops on the way (bakery, pharmacy,
  gym, fuel) and aim for at least half the drivers to have one twice a week or
  more. Nobody is turned away for not having one; see "Why five weeks".
- Each gets a code (P01, P02 …). My own pilot phone is P00 and is reported
  apart.

## Procedure

1. **Pilot (1 week, P00).** My phone, to catch problems before anyone else
   installs it.
2. **Day 0, setup (20 min, in person or by call).** Consent form, install the
   APK, first-run screens, turn on **Study mode** in Settings with the code,
   turn on **Compare with online maps** (needed for RQ2), start recording, and
   hand over the participant guide. Everything else is left to the driver.
3. **Days 1–35.** Drive as usual. Suggestions start on their own once SawAI has
   seen a routine 3 times. Drivers are asked to try **Ask** a few times a week.
   On day 7 I check in by message: any problems, and the "Last location" time
   on Home.
4. **Day 35, wrap-up (20 min).** The driver opens **Settings → Study mode →
   Make my study report**, marks each routine right or wrong, sees exactly
   what the file contains, chooses whether to include their questions, and
   shares the file with me. Then the questionnaire and a 10-minute
   interview. They can keep the app or delete it
   with **Delete all trip data**.

A driver can stop at any time and keep or delete their data. A report is used
only if they share it.

### Why five weeks

A stop becomes a routine after it is seen on 3 days. A weekly stop (the
pharmacy on Fridays) is seen for the third time in week 3, so the first
suggestion can only come in week 4. Three weeks, as first planned, would give
no suggestions at all for weekly stops; the simulated driver shows this
(`test/suggest_test.dart`, "three weeks are not enough to speak"). Five weeks
give two chances per weekly stop. Recording is passive, so the extra weeks
cost the drivers little.

The dry run shows the limit of this. With drivers who skip their stop one
time in five, the one whose only stop is a Friday pharmacy got no suggestion
in five weeks, while daily and twice-weekly stops gave 2 to 13, two of them
deferred: they waited on Home without a notification. Hence the
recruiting aim above, and the replay as a second view: it counts what SawAI
would have said on every recorded day, so a driver with few live suggestions
still contributes.

## What comes back

Only the study report, a JSON file the driver reviews before sharing
(`lib/study/report.dart`). It holds counts, durations and errors:

- no coordinates, place names, or times of day;
- drive-time errors as minutes, without when or where the drive was;
- questions only if the driver ticks the box, and then only with places and
  times already replaced by P1, T1 (what the server would have seen);
- the phone's battery drain while recording, and how long answers and requests
  took ([performance.md](../performance.md)).

SawAI's own share of the battery is read off Android's battery screen at
wrap-up, since an app can't measure it.

## Materials

| File | What it is |
|---|---|
| [consent.md](consent.md) | Information sheet and consent form, English and Arabic. |
| [guide.md](guide.md) | One-page participant guide, English and Arabic. |
| [questionnaire.md](questionnaire.md) | SUS, trust and privacy items, background, open questions; how they are scored. |
| [interview.md](interview.md) | Ten-minute interview guide, English and Arabic. |

## Keeping the data

Reports, `questionnaire.csv` and interview notes go in `evaluation/reports/`
on my laptop. That folder is ignored by git, so none of it reaches the public
repository; only the tables and figures made from it do. Signed consent forms
stay on paper. Everything is deleted by the date on the consent form.

## The question set (RQ5)

- **Development set:** the questions in the app and in `test/ask_test.dart`.
  The offline parser was tuned on these.
- **Test set:** `evaluation/ask/test.json`, written once without running it,
  then frozen. It is scored once for the offline parser now and once for the
  language model when the server has a key. Its SHA-256 is recorded in
  `evaluation/ask/README.md`, so any later change shows.
- **Field set:** the redacted questions drivers share, labelled by me after the
  study. A second test that neither parser has seen.

## Analysis

`evaluation/analyze.py` reads every report in a folder, and the questionnaire
and question-set results, and writes the tables (Markdown and LaTeX) and
figures for the report. With 5–10 drivers the results are descriptive: counts,
medians and ranges per driver and pooled. The one test is McNemar's exact
test, comparing the two parsers on the same 120 questions. Every number is
traceable to a report file.

Before the study, the same script runs on six simulated drivers
(`tool/study_sim_test.dart`, output in `evaluation/sim/` and
`evaluation/results-sim/`). That checks the whole pipeline. Its numbers come
from the simulator's assumptions, are marked SIMULATED in every table and
figure, and are not results.

## Threats to validity

- Small convenience sample, many from one university.
- Five weeks is still short: a weekly stop gets at most two suggestions per
  driver, so the suggestion results rest on few cases.
- Drivers may act differently because they are in a study, and they know me.
- My own data (P00) shaped the rules; it is reported apart.
- Online estimates depend on drivers turning them on and on Google's free tier.
