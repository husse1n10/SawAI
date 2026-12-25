// Builds data/pois/<category>.json from OpenStreetMap, through the Overpass
// API: every pharmacy, fuel station, bakery, café, ATM, supermarket and place
// to eat in Lebanon. Run it once, and again every few weeks: `npm run pois`, or
// `npm run pois -- food` for one list.
//
// Data © OpenStreetMap contributors, under the Open Database License.

import { writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

import { foodsOf } from '../src/foods.js';

// OVERPASS_URL picks another public instance when the main one is busy.
const OVERPASS = process.env.OVERPASS_URL ?? 'https://overpass-api.de/api/interpreter';

const CATEGORIES = {
  pharmacy: ['nwr["amenity"="pharmacy"]'],
  fuel: ['nwr["amenity"="fuel"]'],
  bakery: ['nwr["shop"="bakery"]'],
  cafe: ['nwr["amenity"="cafe"]'],
  atm: ['nwr["amenity"="atm"]', 'nwr["amenity"="bank"]["atm"="yes"]'],
  supermarket: ['nwr["shop"="supermarket"]', 'nwr["shop"="convenience"]'],
  food: ['nwr["amenity"="restaurant"]', 'nwr["amenity"="fast_food"]', 'nwr["amenity"="food_court"]'],
};

const out = fileURLToPath(new URL('../data/pois/', import.meta.url));

const wanted = process.argv.slice(2);
const unknown = wanted.filter((c) => !CATEGORIES[c]);
if (unknown.length) throw new Error(`no such list: ${unknown.join(', ')}`);

for (const category of wanted.length ? wanted : Object.keys(CATEGORIES)) {
  const filters = CATEGORIES[category];
  const query = `[out:json][timeout:180];
area["ISO3166-1"="LB"][admin_level=2]->.lb;
(${filters.map((f) => `${f}(area.lb);`).join('')});
out center tags;`;
  const { elements } = await ask(category, query);
  const pois = elements
    .map((e) => ({
      id: e.id,
      lat: round(e.lat ?? e.center?.lat),
      lng: round(e.lon ?? e.center?.lon),
      name: e.tags?.['name:en'] ?? e.tags?.name ?? null,
      name_ar: e.tags?.['name:ar'] ?? null,
      ...foods(category, e.tags),
    }))
    .filter((p) => p.lat != null && p.lng != null);
  await writeFile(
    `${out}${category}.json`,
    JSON.stringify({
      source: 'OpenStreetMap',
      license: 'ODbL, © OpenStreetMap contributors',
      updated: new Date().toISOString().slice(0, 10),
      pois,
    }),
  );
  console.log(`${category}: ${pois.length}`);
  await new Promise((r) => setTimeout(r, 5000)); // be gentle with the public server
}

// The public server answers 429 or 5xx when busy: wait longer each time.
async function ask(category, query) {
  for (let attempt = 1; ; attempt++) {
    const res = await fetch(OVERPASS, {
      method: 'POST',
      headers: {
        'content-type': 'application/x-www-form-urlencoded',
        'user-agent': 'sawai-server/0.1 (student research project)',
      },
      body: new URLSearchParams({ data: query }),
    });
    if (res.ok) return res.json();
    const busy = res.status === 429 || res.status >= 500;
    if (!busy || attempt === 4) throw new Error(`${category}: Overpass answered ${res.status}`);
    console.log(`${category}: Overpass answered ${res.status}, trying again in ${attempt * 30} s`);
    await new Promise((r) => setTimeout(r, attempt * 30_000));
  }
}

/// Only for places to eat that say what they serve.
function foods(category, tags) {
  const found =
    category === 'food'
      ? foodsOf(tags?.cuisine, tags?.name, tags?.['name:en'], tags?.['name:ar'])
      : [];
  return found.length ? { foods: found } : {};
}

function round(x) {
  return x == null ? null : Math.round(x * 1e5) / 1e5;
}
