# Study tables

> **SIMULATED DATA: made by tool/study_sim_test.dart to test this analysis. Not results.**

6 participants: P01, P02, P03, P04, P05, P06.

### Recording (SIMULATED)

| Participant | Days | Hours | Sessions | Ended unexpectedly | Restarted by Android | Gaps over 5 min | Gap time (min) | Lost after kill (min) |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 35 | 866.0 | 1 | 0 | 0 | 10 | 196.0 | 0.0 |
| P02 | 35 | 866.0 | 1 | 0 | 0 | 31 | 630.0 | 0.0 |
| P03 | 35 | 866.0 | 1 | 0 | 0 | 10 | 215.0 | 0.0 |
| P04 | 29 | 721.7 | 13 | 12 | 6 | 15 | 332.0 | 8658.0 |
| P05 | 35 | 866.0 | 1 | 0 | 0 | 20 | 442.0 | 0.0 |
| P06 | 33 | 817.9 | 5 | 4 | 2 | 13 | 254.0 | 2885.0 |
| **Total** | **202** | **5003.6** | **22** | **16** | **8** | **99** | **2069.0** | **11543.0** |

Days: days with at least one stop recorded. A session ends unexpectedly when Android stops the app without it being turned off.

### Battery while recording (O5) (SIMULATED)

| Participant | Platform | Parked (h) | Drain parked (%/h) | Moving (h) | Drain moving (%/h) | On a charger (h) |
|:--|--:|--:|--:|--:|--:|--:|
| P01 | android | 538.8 | 1.0 | 68.2 | 4.9 | 252.9 |
| P02 | android | 580.8 | 1.0 | 26.2 | 5.2 | 252.9 |
| P03 | android | 564.7 | 1.0 | 42.3 | 4.9 | 252.9 |
| P04 | android | 579.7 | 1.0 | 26.4 | 5.1 | 252.8 |
| P05 | android | 571.8 | 1.0 | 35.2 | 5.0 | 252.9 |
| P06 | android | 546.0 | 1.0 | 60.7 | 4.9 | 252.9 |
| **Median** | **–** | **568.2** | **1.0** | **38.8** | **5.0** | **252.9** |

The whole phone while SawAI records, off the charger, not SawAI alone: Android does not tell an app its own share. That share, from Android's battery screen, is in the questionnaire table. Moving includes the first 4 minutes of each stop, before it is confirmed. No rate for under an hour.

### What SawAI learned (RQ1) (SIMULATED)

| Participant | Places | Home found | Campus/work found | Routines | Right | Wrong | Not checked |
|:--|--:|--:|--:|--:|--:|--:|--:|
| P01 | 4 | yes | yes | 4 | 4 | 0 | 0 |
| P02 | 4 | yes | yes | 9 | 6 | 1 | 2 |
| P03 | 4 | yes | yes | 5 | 2 | 0 | 3 |
| P04 | 4 | yes | yes | 5 | 5 | 0 | 0 |
| P05 | 4 | yes | yes | 4 | 3 | 0 | 1 |
| P06 | 4 | yes | yes | 6 | 5 | 1 | 0 |
| **Total** | **24** | **6/6** | **6/6** | **33** | **25** | **2** | **6** |

Routines the drivers judged right: 25 of 27 (93%).

### Drive-time estimates against real drives (RQ2) (SIMULATED)

| Source | Participants | Drives | Median absolute error (min) | Median bias (min) | Range of participant medians (min) |
|:--|--:|--:|--:|--:|--:|
| Own past drives | 6 | 317 | 1.4 | -0.1 | 0.7 to 2.4 |
| OSRM | 6 | 351 | 6.5 | -6.5 | 3.0 to 12.5 |
| Google | 2 | 134 | 1.3 | -1.3 | 1.1 to 3.0 |
| Google, traffic | 2 | 134 | 0.9 | -0.2 | 0.7 to 1.2 |

Error = estimate − real drive time, pooled over all drives; negative means the estimate was too short. Own past drives: only drives finished before.

### Suggestions in the field (RQ3) (SIMULATED)

| Participant | Shown | Add stop | Straight home | Never | No answer | Stopped | Kept promise | Useful | Not useful | Not rated | Deferred | Deferred, stopped |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| P02 | 13 | 10 | 0 | 3 | 0 | 13 | 13 | 7 | 6 | 0 | 0 | 0 |
| P03 | 2 | 1 | 0 | 1 | 0 | 2 | 2 | 2 | 0 | 0 | 0 | 0 |
| P04 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| P05 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| P06 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 2 |
| **Total** | **16** | **11** | **0** | **4** | **1** | **15** | **15** | **9** | **7** | **0** | **2** | **2** |

Shown: with a notification. Deferred: only waited on Home, and not in the other columns. Kept promise: arrived by the time the suggestion promised.

### Replay: what SawAI would have said on every recorded day (RQ3) (SIMULATED)

| Participant | Days | Suggestions | Stopped | Kept promise | Arrival error (min) | Deferred | Deferred, stopped | Quiet: noErrand |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 29 | 0 | 0 | 0 | – | 0 | 0 | 30 |
| P02 | 29 | 13 | 13 | 13 | 0.8 | 0 | 0 | 26 |
| P03 | 30 | 2 | 2 | 2 | 2.8 | 0 | 0 | 28 |
| P04 | 15 | 1 | 0 | 0 | – | 0 | 0 | 11 |
| P05 | 29 | 0 | 0 | 0 | – | 0 | 0 | 32 |
| P06 | 29 | 0 | 0 | 0 | – | 2 | 2 | 24 |
| **Total** | **161** | **16** | **15** | **15** | **–** | **2** | **2** | **151** |

Each day is replayed with only what was known before it.

### Ask SawAI in the field (RQ5) (SIMULATED)

| Participant | Questions | On the phone | Online | Fell back | Not understood | Answered | Not answered | Not rated | Shared questions |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 6 | 6 | 0 | 0 | 1 | 3 | 2 | 1 | yes |
| P02 | 10 | 0 | 9 | 1 | 2 | 5 | 4 | 1 | yes |
| P03 | 6 | 0 | 6 | 0 | 1 | 2 | 1 | 3 | yes |
| P04 | 3 | 3 | 0 | 0 | 0 | 1 | 1 | 1 | no |
| P05 | 6 | 6 | 0 | 0 | 1 | 2 | 3 | 1 | yes |
| P06 | 8 | 8 | 0 | 0 | 0 | 7 | 0 | 1 | yes |
| **Total** | **39** | **23** | **15** | **1** | **5** | **20** | **11** | **8** | **5/6** |

Fell back: the server did not answer, so the phone parsed the question.

### Response times (O5) (SIMULATED)

| What | Platform | Times | Median (ms) | 90th percentile (ms) | Longest (ms) |
|:--|--:|--:|--:|--:|--:|
| Answer: on the phone | android | 23 | 140 | 166 | 167 |
| Answer: online | android | 15 | 870 | 1121 | 1365 |
| Answer: online, then the phone | android | 1 | 7392 | 7392 | 7392 |
| Request: Ask | android | 15 | 901 | 1198 | 1220 |
| Request: OSRM | android | 34 | 410 | 519 | 555 |
| Request: Google | android | 10 | 470 | 550 | 553 |
| Request: Google, traffic | android | 130 | 404 | 532 | 558 |

Answer: from sending a question to Ask SawAI until its answer is ready, including any request. Request: one call to a service, only if it worked; failures are counted in the privacy table.

### What left the phone (RQ4) (SIMULATED)

| Participant | Ask | Google | Google, traffic | OSRM | Failed | Per day | Online estimates | Ask online |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 0 | 0 | 0 | 6 | 0 | 0.2 | no | no |
| P02 | 10 | 6 | 78 | 6 | 4 | 2.9 | yes | yes |
| P03 | 6 | 0 | 0 | 6 | 0 | 0.3 | no | yes |
| P04 | 0 | 0 | 0 | 6 | 0 | 0.2 | no | no |
| P05 | 0 | 4 | 56 | 4 | 1 | 1.8 | yes | no |
| P06 | 0 | 0 | 0 | 6 | 0 | 0.2 | no | no |
| **Total** | **16** | **10** | **134** | **34** | **5** | **–** | **–** | **–** |

Requests by service, from the in-app privacy log. Each carried only what the log shows: rounded coordinates, a redacted question, or a list name.

### Usability and trust (SIMULATED)

| Participant | SUS | T1 | T2 | T3 | T4 | T5 | T6 | T7 | T8 | T9 | Battery |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| P01 | 65.0 | 4 | 5 | 1 | 4 | 4 | 5 | 2 | 3 | 3 | 4% / 7 d |
| P02 | 77.5 | 3 | 4 | 1 | 4 | 3 | 4 | 2 | 3 | 3 | 2% / 7 d |
| P03 | 70.0 | 5 | 3 | 2 | 5 | 4 | 4 | 2 | 3 | 5 | 2% / 7 d |
| P04 | 55.0 | 4 | 5 | 2 | 3 | 5 | 3 | 3 | 4 | 5 | 3% / 7 d |
| P05 | 85.0 | 3 | 5 | 3 | 4 | 5 | 5 | 3 | 3 | 3 | 2% / 7 d |
| P06 | 70.0 | 3 | 3 | 1 | 5 | 5 | 5 | 1 | 5 | 4 | 4% / 7 d |
| **Median** | **70.0** | **3.5** | **4.5** | **1.5** | **4.0** | **4.5** | **4.5** | **2.0** | **3.0** | **3.5** | **–** |

SUS 0-100 (Brooke, 1996); range 55.0 to 85.0. T1-T9: 1 strongly disagree to 5 strongly agree, items in docs/study/questionnaire.md; T3 and T7 are worded the other way round.

### Parsing the question set (RQ5)

| Language | Questions | Phone: type | Phone: all slots |
|:--|--:|--:|--:|
| English | 40 | 23 (58%) | 20 (50%) |
| Arabic | 30 | 19 (63%) | 18 (60%) |
| Lebanese | 25 | 21 (84%) | 17 (68%) |
| Arabizi | 25 | 9 (36%) | 8 (32%) |
| All | 120 | 72 (60%) | 63 (53%) |

Held-out set of 120 questions, frozen before either parser was run on it (evaluation/ask/README.md). Type: the right question; all slots: also every labelled place, time, shop kind and weekday.
