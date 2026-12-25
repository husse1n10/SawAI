// Turns a redacted question into one of SawAI's question types, with Llama on
// Groq. The model only picks the type and copies tokens; the phone works out
// the answer from the driver's own data.

export const ASKS = [
  'onTime', 'whenLeave', 'driveTime', 'canStop', 'findStop',
  'usual', 'today', 'whyQuiet', 'offers', 'sent', 'help',
];
export const CATEGORIES = ['pharmacy', 'fuel', 'bakery', 'cafe', 'atm', 'supermarket', 'food'];

const SYSTEM = `You turn a driver's question into JSON for a road assistant in Lebanon.
The question may be in English, Arabic, Lebanese Arabic or Arabizi (Arabic in Latin letters,
with 2, 3, 7 for ء, ع, ح). The driver's place names were replaced with P1, P2…, and clock
times with T1, T2…, and amounts of money with M1, M2…. "home" and "campus" mean the driver's home and university; going to a class
or a lecture means going to campus.

Reply with one JSON object and nothing else:
{"ask": "...", "place": ..., "to": ..., "by": ..., "category": ..., "weekday": ...}

ask, one of:
- onTime: will I arrive in time, will I be late
- whenLeave: when should I leave
- driveTime: how long is the drive
- canStop: can I make a stop and still arrive in time
- findStop: is there a kind of shop on the way
- usual: when do I usually leave or drive
- today: where did I go today
- whyQuiet: why did the assistant say nothing
- offers: deals or discounts
- sent: what data left the phone
- help: anything else
place: for canStop the stop; for driveTime and usual, where from. "P1".."P9", "home",
  "campus" or null.
to: where to. Same values as place.
by: a time token "T1".."T9" or null.
category: pharmacy, fuel, bakery, cafe, atm, supermarket, food (a place to eat: a restaurant,
  a meal, lunch, pizza, a burger, shawarma), or null.
weekday: 1 (Monday) to 7 (Sunday), or null.
Only use tokens that appear in the question. If unsure, use "help".`;

const EXAMPLES = [
  ['Can I stop at P1 and still be home by T1?',
    { ask: 'canStop', place: 'P1', to: 'home', by: 'T1', category: null, weekday: null }],
  ['fi benzine 3al tari2 3al beit?',
    { ask: 'findStop', place: null, to: 'home', by: null, category: 'fuel', weekday: null }],
  ['ايمتى لازم فل لوصل عالجامعة قبل T1؟',
    { ask: 'whenLeave', place: null, to: 'campus', by: 'T1', category: null, weekday: null }],
  ['adesh bta3mol men P1 la P2?',
    { ask: 'driveTime', place: 'P1', to: 'P2', by: null, category: null, weekday: null }],
  ['jou3an, fi shi ta7et M1 3al tari2?',
    { ask: 'findStop', place: null, to: null, by: null, category: 'food', weekday: null }],
  ['what time do i normally head home on fridays',
    { ask: 'usual', place: null, to: 'home', by: null, category: null, weekday: 5 }],
];

/// Keeps only values the phone accepts. Tokens must appear in the question,
/// so the model can't add a place or a time the driver didn't ask about.
export function validate(obj, q) {
  const tokens = new Set(q.match(/\b[PT][1-9]\b/g) ?? []);
  const place = (v) =>
    v === 'home' || v === 'campus' || (/^P[1-9]$/.test(v) && tokens.has(v)) ? v : null;
  const o = obj && typeof obj === 'object' ? obj : {};
  return {
    ask: ASKS.includes(o.ask) ? o.ask : 'help',
    place: place(o.place),
    to: place(o.to),
    by: /^T[1-9]$/.test(o.by) && tokens.has(o.by) ? o.by : null,
    category: CATEGORIES.includes(o.category) ? o.category : null,
    weekday: Number.isInteger(o.weekday) && o.weekday >= 1 && o.weekday <= 7 ? o.weekday : null,
  };
}

/// Asks Groq. Throws on a network error or a bad reply.
export async function parseWithGroq(q, { key, model, fetch = globalThis.fetch }) {
  const messages = [{ role: 'system', content: SYSTEM }];
  for (const [question, json] of EXAMPLES) {
    messages.push({ role: 'user', content: question });
    messages.push({ role: 'assistant', content: JSON.stringify(json) });
  }
  messages.push({ role: 'user', content: q });
  const res = await fetch('https://api.groq.com/openai/v1/chat/completions', {
    method: 'POST',
    headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      model,
      messages,
      temperature: 0,
      max_tokens: 120,
      response_format: { type: 'json_object' },
    }),
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`groq ${res.status}`);
  const body = await res.json();
  return validate(JSON.parse(body.choices?.[0]?.message?.content ?? '{}'), q);
}
