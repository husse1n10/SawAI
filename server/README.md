# SawAI server

A small Node server for the parts of SawAI that need one. It has no dependencies
and stores nothing: no questions, no IP addresses, no accounts. Each log line has
only the method, path, status and time taken.

## What it does

- `POST /v1/parse` with `{"q": "...", "lang": "en"}`: names the type of a
  question that the phone has already redacted (place names become `P1`, `P2`,
  clock times `T1`, amounts of money `M1`, other numbers `#`). It asks Groq (Llama 3.3) and returns
  JSON such as `{"ask": "canStop", "place": "P1", "to": "home", "by": "T1"}`.
  The answer itself is worked out on the phone. Questions that still contain
  coordinates or long numbers are refused. The limit is 20 questions a minute
  per IP and 300 characters a question.
- `GET /v1/offers`: the offer list for all of Lebanon. The phone downloads it
  whole and matches it to the driver's places and drives itself.
- `GET /v1/pois/<category>`: shops of one kind (pharmacy, fuel, bakery, cafe,
  atm, supermarket, food) for all of Lebanon, from OpenStreetMap.
- `GET /health`.

Lists carry an ETag, so the phone downloads them again only when they change.

## Run

Needs Node 20+.

```
npm start
```

Settings come from the environment:

- `PORT`: default 8787.
- `GROQ_API_KEY`: without it, `/v1/parse` answers 503 and the app parses on the
  phone. Never commit the key.
- `GROQ_MODEL`: default `llama-3.3-70b-versatile`.

## Data

- `data/offers.json`: five sample offers taken from the prototype, all marked
  `"sample": true`. The app shows them as samples, not real deals. `price` is
  what one person pays with the offer, in dollars; leave it out when the offer
  isn't a price ("15% off"). `foods` can say what a place to eat serves, in the
  words of `src/foods.js`.
- `data/pois/`: built by `npm run pois`, which asks the Overpass API for each
  category over Lebanon, 5 s apart (`npm run pois -- food` for one). Data © OpenStreetMap contributors (ODbL).

## Test

```
npm test
```
