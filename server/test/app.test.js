import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, it } from 'node:test';

import { createApp } from '../src/app.js';
import { foodsOf } from '../src/foods.js';
import { parseWithGroq, validate } from '../src/parse.js';

/// Starts the app on a free port with a fake parser, and returns a fetch
/// helper for it.
async function start(opts = {}) {
  const dataDir = await mkdtemp(join(tmpdir(), 'sawai-'));
  await mkdir(join(dataDir, 'pois'));
  await writeFile(join(dataDir, 'offers.json'), JSON.stringify({ sample: true, offers: [] }));
  await writeFile(join(dataDir, 'pois', 'fuel.json'), JSON.stringify({ pois: [] }));
  const lines = [];
  const app = createApp({
    parse: async (q) => validate({ ask: 'canStop', place: 'P1', to: 'home', by: 'T1' }, q),
    dataDir,
    limit: 100,
    log: (l) => lines.push(l),
    ...opts,
  });
  const server = createServer(app);
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = (path, init) => fetch(base + path, init);
  const ask = (q) =>
    call('/v1/parse', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ q, lang: 'en' }),
    });
  return { server, call, ask, lines };
}

describe('server', () => {
  let s;
  before(async () => (s = await start()));
  after(() => s.server.close());

  it('parses a redacted question, and never logs it', async () => {
    const res = await s.ask('Can I stop at P1 and still be home by T1?');
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      ask: 'canStop', place: 'P1', to: 'home', by: 'T1', category: null, weekday: null,
    });
    assert.ok(s.lines.some((l) => l.startsWith('POST /v1/parse 200')));
    assert.ok(s.lines.every((l) => !l.includes('P1') && !l.includes('stop')));
  });

  it('refuses a question that still has coordinates or a long number', async () => {
    assert.equal((await s.ask('can I stop at 33.8463,35.9020')).status, 400);
    assert.equal((await s.ask('call me on 70123456')).status, 400);
    assert.equal((await s.ask('x'.repeat(301))).status, 400);
  });

  it('limits questions per phone per minute', async () => {
    const t = await start({ limit: 2 });
    try {
      assert.equal((await t.ask('hi')).status, 200);
      assert.equal((await t.ask('hi')).status, 200);
      assert.equal((await t.ask('hi')).status, 429);
    } finally {
      t.server.close();
    }
  });

  it('serves the same lists to everyone, with an ETag', async () => {
    const first = await s.call('/v1/offers');
    assert.equal(first.status, 200);
    assert.deepEqual(await first.json(), { sample: true, offers: [] });
    const again = await s.call('/v1/offers', {
      headers: { 'if-none-match': first.headers.get('etag') },
    });
    assert.equal(again.status, 304);
    assert.equal((await s.call('/v1/pois/fuel')).status, 200);
    assert.equal((await s.call('/v1/pois/pharmacy')).status, 404, 'not built yet');
    assert.equal((await s.call('/v1/pois/..%2Foffers')).status, 404);
    assert.equal((await s.call('/v1/pois/casino')).status, 404);
  });

  it('says parsing is off without a key', async () => {
    const t = await start({ parse: null });
    try {
      assert.equal((await t.ask('hi')).status, 503);
      assert.deepEqual(await (await t.call('/health')).json(), { ok: true, parse: false });
    } finally {
      t.server.close();
    }
  });
});

describe('validate', () => {
  it('keeps only tokens that are in the question, and known values', () => {
    const q = 'Can I stop at P1 by T1?';
    assert.deepEqual(
      validate(
        { ask: 'canStop', place: 'P2', to: '33.84,35.90', by: '18:00', category: 'casino', weekday: 9 },
        q,
      ),
      { ask: 'canStop', place: null, to: null, by: null, category: null, weekday: null },
    );
    assert.equal(validate({ ask: 'rm -rf' }, q).ask, 'help');
    assert.equal(validate(null, q).ask, 'help');
  });
});

describe('Groq call', () => {
  it('sends the redacted question only, and validates the reply', async () => {
    let sent;
    const fetch = async (url, init) => {
      sent = { url, body: JSON.parse(init.body), auth: init.headers.authorization };
      return {
        ok: true,
        json: async () => ({
          choices: [{ message: { content: '{"ask":"findStop","category":"fuel","to":"P9"}' } }],
        }),
      };
    };
    const r = await parseWithGroq('fi benzine 3al tari2?', { key: 'k', model: 'm', fetch });
    assert.equal(sent.url, 'https://api.groq.com/openai/v1/chat/completions');
    assert.equal(sent.auth, 'Bearer k');
    assert.equal(sent.body.messages.at(-1).content, 'fi benzine 3al tari2?');
    assert.equal(sent.body.temperature, 0);
    assert.deepEqual(r, {
      ask: 'findStop', place: null, to: null, by: null, category: 'fuel', weekday: null,
    });
  });

  it('throws when Groq fails, so the app falls back to the phone', async () => {
    const fetch = async () => ({ ok: false, status: 500 });
    await assert.rejects(parseWithGroq('hi', { key: 'k', model: 'm', fetch }));
  });
});

describe('what a place to eat serves', () => {
  it('reads the map’s tag, and says nothing it doesn’t know', () => {
    assert.deepEqual(foodsOf('burger;pizza'), ['burgers', 'pizza']);
    assert.deepEqual(foodsOf('Lebanese, sushi'), ['lebanese', 'asian']);
    assert.deepEqual(foodsOf('fish_and_chips'), ['seafood']);
    assert.deepEqual(foodsOf('regional;coffee_shop'), []);
    assert.deepEqual(foodsOf(undefined), []);
    // The name often says it when the map doesn't.
    assert.deepEqual(foodsOf(undefined, 'Obi Urban Sushi'), ['asian']);
    assert.deepEqual(foodsOf('lebanese', 'Malak Al Tawouk', 'ملك الطاووق'), ['lebanese', 'chicken']);
    assert.deepEqual(foodsOf(undefined, null, 'برغر وفلافل الخضر'), ['sandwiches', 'burgers']);
    assert.deepEqual(foodsOf(undefined, 'Tom Grill', 'أبو أحمد'), []);
    assert.deepEqual(foodsOf(undefined, 'Kingfisher'), []);
  });
});
