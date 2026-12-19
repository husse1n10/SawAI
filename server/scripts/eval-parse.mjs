// RQ5: the language model on the frozen question set, through a running
// SawAI server (with GROQ_API_KEY set). The questions are the redacted ones
// the phone would send, written by test/ask_eval_test.dart:
//
//   flutter test test/ask_eval_test.dart --dart-define=WRITE_EVAL=true
//   node server/scripts/eval-parse.mjs          (from sawai_mobile)
//
//   SAWAI_SERVER  default http://localhost:8787
//
// Writes evaluation/ask/results-llm.json, the same shape as the phone's.

import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const dir = fileURLToPath(new URL('../../evaluation/ask/', import.meta.url));
const server = process.env.SAWAI_SERVER ?? 'http://localhost:8787';
// The server takes 20 questions a minute from one address.
const gapMs = 3500;

/** Each labelled slot, and whether the answer got it. */
export function score(gold, got) {
  const slots = {};
  for (const [k, v] of Object.entries(gold)) {
    if (k !== 'ask') slots[k] = v !== null && got?.[k] === v;
  }
  const type = got?.ask === gold.ask;
  return { type, full: type && Object.values(slots).every(Boolean), slots };
}

export function table(rows) {
  const pct = (rs, key) => {
    const n = rs.filter((r) => r[key]).length;
    return `${n}/${rs.length} (${Math.round((100 * n) / rs.length)}%)`;
  };
  const lines = ['lang      type             full'];
  for (const lang of ['en', 'ar', 'leb', 'arabizi', 'all']) {
    const rs = rows.filter((r) => lang === 'all' || r.lang === lang);
    lines.push(`${lang.padEnd(9)} ${pct(rs, 'type').padEnd(16)} ${pct(rs, 'full')}`);
  }
  return lines.join('\n');
}

async function main() {
  const health = await fetch(`${server}/health`).then((r) => r.json());
  if (!health.parse) throw new Error(`${server} has no GROQ_API_KEY: parsing is off`);
  const set = JSON.parse(await readFile(`${dir}redacted.json`, 'utf8'));
  const rows = [];
  for (const [i, item] of set.items.entries()) {
    if (i > 0) await new Promise((r) => setTimeout(r, gapMs));
    const started = Date.now();
    let got = null;
    let error = null;
    const res = await fetch(`${server}/v1/parse`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ q: item.q }),
    });
    if (res.ok) got = await res.json();
    else error = `${res.status} ${(await res.json()).error}`;
    const s = score(item.gold, got);
    rows.push({ id: item.id, lang: item.lang, gold: item.gold.ask, got: got?.ask ?? null,
      ...s, ms: Date.now() - started, ...(error ? { error } : {}) });
    process.stdout.write(`\r${i + 1}/${set.items.length}`);
  }
  console.log(`\n\nLanguage model on the test set (${server})\n${table(rows)}`);
  const failed = rows.filter((r) => r.error);
  if (failed.length) console.log(`${failed.length} requests failed: ${failed[0].error}`);
  const out = { parser: 'llm', now: set.now, rows };
  await writeFile(`${dir}results-llm.json`, `${JSON.stringify(out, null, 2)}\n`);
  console.log('Wrote evaluation/ask/results-llm.json');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
