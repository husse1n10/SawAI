# Baselines (O5)

> **SIMULATED JOURNEYS: made by tool/baselines_test.dart. They show how the rules behave, not how real drivers do.**

### Three versions on the same journeys (SIMULATED)

| Version | Notifications | Relevance | Interruptions per driver | Wanted stops notified | Notified or on a card | Steps per wanted stop | Promise kept |
|:--|--:|--:|--:|--:|--:|--:|--:|
| Map-only | 0 | – | 0.0 | 0% | 0% | 4.0 | – |
| Fixed rule | 1579 | 57% | 6.8 | 59% | 59% | 2.2 | 99% |
| SawAI, first scoring | 838 | 79% | 1.8 | 43% | 55% | 2.6 | 100% |
| SawAI | 913 | 78% | 2.0 | 47% | 55% | 2.5 | 100% |

100 simulated drivers, 10 weeks each, 1521 wanted stops. Relevance: notifications acted on. Interruptions: notifications not acted on. Steps are counted from the screens, not timed.

### Fixed rule and SawAI by kind of driver (SIMULATED)

| Driver | Wanted stops | Interruptions, fixed | SawAI | Relevance, fixed | SawAI | Notified, fixed | SawAI | SawAI, or on a card |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|
| weekly | 92 | 0.3 | 0.3 | 95% | 95% | 67% | 67% | 67% |
| daily | 448 | 3.8 | 3.8 | 90% | 90% | 80% | 80% | 80% |
| twice | 156 | 3.5 | 3.0 | 77% | 78% | 74% | 68% | 74% |
| sometimes | 198 | 16.9 | 2.6 | 38% | 47% | 53% | 12% | 38% |
| quits | 49 | 5.0 | 1.7 | 28% | 53% | 39% | 39% | 39% |
| moves | 93 | 5.4 | 1.2 | 44% | 60% | 46% | 19% | 42% |
| fades | 105 | 8.5 | 3.2 | 43% | 54% | 62% | 35% | 60% |
| starts | 107 | 1.0 | 1.0 | 87% | 86% | 63% | 60% | 63% |
| deadline | 70 | 1.9 | 1.6 | 67% | 62% | 56% | 37% | 54% |
| none | 203 | 22.2 | 1.6 | 9% | 0% | 10% | 0% | 2% |

10 drivers of each kind. Interruptions are per driver over 10 weeks.

### SawAI with other settings (SIMULATED)

| Setting | Relevance | Interruptions per driver | Wanted stops notified | Notified or on a card | Steps per wanted stop |
|:--|--:|--:|--:|--:|--:|
| as used (28 days, 60%) | 78% | 2.0 | 47% | 55% | 2.5 |
| half-life 14 days | 79% | 1.8 | 45% | 55% | 2.6 |
| half-life 56 days | 77% | 2.2 | 47% | 55% | 2.5 |
| speak from 50% | 73% | 2.9 | 51% | 55% | 2.5 |
| speak from 70% | 81% | 1.4 | 41% | 55% | 2.7 |

One change at a time. For showing how much the settings matter, not for choosing them.
