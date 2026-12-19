import assert from 'node:assert/strict';
import { test } from 'node:test';

import { score, table } from '../scripts/eval-parse.mjs';

test('scores the type and every labelled slot', () => {
  const gold = { ask: 'canStop', place: 'P1', to: 'home', by: 'T1' };
  const right = { ask: 'canStop', place: 'P1', to: 'home', by: 'T1', category: null, weekday: null };
  assert.deepEqual(score(gold, right), {
    type: true, full: true, slots: { place: true, to: true, by: true },
  });
  assert.equal(score(gold, { ...right, by: null }).full, false);
  assert.equal(score(gold, { ...right, ask: 'onTime' }).type, false);
  // A slot redaction missed (null in the label) can't be got.
  assert.equal(score({ ask: 'whenLeave', by: null }, { ask: 'whenLeave', by: null }).full, false);
  assert.deepEqual(score(gold, null), {
    type: false, full: false, slots: { place: false, to: false, by: false },
  });
});

test('a table per language', () => {
  const t = table([
    { lang: 'en', type: true, full: true },
    { lang: 'ar', type: true, full: false },
  ]);
  assert.match(t, /en\s+1\/1 \(100%\)\s+1\/1 \(100%\)/);
  assert.match(t, /all\s+2\/2 \(100%\)\s+1\/2 \(50%\)/);
});
