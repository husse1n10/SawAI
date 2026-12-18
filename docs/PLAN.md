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
| 3 | **Drive times**: compare OpenStreetMap (OSRM) and Google Routes on my logged drives, e.g. Hadath to Zahle. Pick one on accuracy and cost. | The error of each provider against my real arrival times is known. | Feb |
| 4 | **Suggestions**: rule-based check of "stop at X and still be home by Y". It speaks only when parked, stays quiet when unsure, and asks once for feedback. | Replaying logged days gives sensible suggestions and few useless ones. | Mar |
| 5 | **Real UI**: the prototype screens wired to real data, in English and Arabic (RTL), with privacy controls. | All of the prototype's main flows work on real data. | Apr |
| 6 | **Ask SawAI** (stretch): chat through Groq/Llama, sending only a redacted summary, never raw location. Offers come from a small backend. | Works without leaking places or times. | Apr–May |
| 7 | **Evaluation**: a 2–3 week field study with 5–10 drivers, then the report. | Results and the report are written. | May–Jun |

## Decisions so far

- **Platform:** Android only, Flutter. The background location limits on iOS would
  take the timeline on their own.
- **Storage:** on-device SQLCipher. The key is in the Android Keystore. Raw location
  is never uploaded.
- **Logic:** rule-based and explainable before any ML. The data from milestone 1
  decides whether ML is worth it.
- **Recording:** a visible foreground service that the user starts. No hidden
  tracking, and no "allow all the time" permission for now.

## Risks and how they get tested

| Risk | Test |
|------|------|
| The phone maker kills background apps (Xiaomi, Samsung, Huawei) | Logger gaps over 3 weeks, and the "Last location" time on screen. Try on 2–3 phone brands. |
| Battery use | Android battery stats per day while logging. Lower the GPS rate if it's too high. |
| Bad GPS indoors or in tunnels gives fake stops or misses stops | Stop detection checked against a written diary for one week. |
| The drive-time API is wrong or expensive for Lebanese roads | Milestone 3 compares providers on real drives before committing. |
| Privacy and ethics approval for the study | Ask the supervisor early. Participants consent, and data stays on their phones. |

## Questions for the supervisor

1. What are the FYP deadlines and deliverables (proposal, midterm, final, defense)?
2. Does the field study need ethics approval or consent forms?
3. Is there a budget for a paid maps API, or should it stay on OpenStreetMap?
