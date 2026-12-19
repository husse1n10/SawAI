// SawAI's server. Three jobs, and it keeps nothing:
// - POST /v1/parse: picks the question type of a redacted question.
// - GET /v1/offers: the whole list of offers, the same for everyone.
// - GET /v1/pois/:category: every pharmacy, fuel station… in Lebanon, from
//   OpenStreetMap, the same for everyone.
// The phone does all matching against the driver's places and drives itself.
// Questions are never logged; the log line has the method, path and status.

import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

import { CATEGORIES } from './parse.js';

const MAX_BODY = 2048;
const MAX_QUESTION = 300;

/// Something that should have been redacted on the phone: coordinates, or a
/// long number (a phone number, an ID).
const UNREDACTED = /\d+\.\d{3,}|\d{5,}/;

export function createApp({ parse, dataDir, limit = 20, windowMs = 60_000, log = console.log }) {
  const hits = new Map(); // ip → recent request times, for /v1/parse only

  function tooMany(ip, now) {
    const recent = (hits.get(ip) ?? []).filter((t) => now - t < windowMs);
    recent.push(now);
    hits.set(ip, recent);
    if (hits.size > 10_000) hits.clear();
    return recent.length > limit;
  }

  async function staticJson(req, res, file) {
    let body;
    try {
      body = await readFile(join(dataDir, file));
    } catch {
      return send(res, 404, { error: 'not available yet' });
    }
    const etag = `"${createHash('sha1').update(body).digest('hex')}"`;
    if (req.headers['if-none-match'] === etag) {
      res.writeHead(304, { etag });
      return res.end();
    }
    res.writeHead(200, {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'public, max-age=3600',
      etag,
    });
    res.end(body);
  }

  async function handle(req, res) {
    const url = new URL(req.url, 'http://x');
    if (req.method === 'GET' && url.pathname === '/health') {
      return send(res, 200, { ok: true, parse: Boolean(parse) });
    }
    if (req.method === 'GET' && url.pathname === '/v1/offers') {
      return staticJson(req, res, 'offers.json');
    }
    const poi = url.pathname.match(/^\/v1\/pois\/([a-z]+)$/);
    if (req.method === 'GET' && poi) {
      if (!CATEGORIES.includes(poi[1])) return send(res, 404, { error: 'unknown category' });
      return staticJson(req, res, join('pois', `${poi[1]}.json`));
    }
    if (req.method === 'POST' && url.pathname === '/v1/parse') {
      if (!parse) return send(res, 503, { error: 'parsing is off on this server' });
      if (tooMany(req.socket.remoteAddress ?? '', Date.now())) {
        return send(res, 429, { error: 'too many questions, wait a minute' });
      }
      let body;
      try {
        body = JSON.parse(await readBody(req));
      } catch {
        return send(res, 400, { error: 'expected JSON' });
      }
      const q = typeof body?.q === 'string' ? body.q.trim() : '';
      if (!q || q.length > MAX_QUESTION) return send(res, 400, { error: 'bad question' });
      if (UNREDACTED.test(q)) return send(res, 400, { error: 'question was not redacted' });
      try {
        return send(res, 200, await parse(q));
      } catch {
        return send(res, 502, { error: 'the language model did not answer' });
      }
    }
    return send(res, 404, { error: 'not found' });
  }

  return async (req, res) => {
    const start = Date.now();
    try {
      await handle(req, res);
    } catch {
      if (!res.headersSent) send(res, 500, { error: 'server error' });
    }
    log(`${req.method} ${new URL(req.url, 'http://x').pathname} ${res.statusCode} ${Date.now() - start}ms`);
  };
}

function send(res, status, obj) {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(obj));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) {
        reject(new Error('too big'));
        req.destroy();
      } else {
        chunks.push(c);
      }
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}
