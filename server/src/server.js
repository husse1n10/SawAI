// Starts the server. Settings come from the environment:
//   PORT          default 8787
//   GROQ_API_KEY  without it, /v1/parse answers 503 and the app parses on the phone
//   GROQ_MODEL    default llama-3.3-70b-versatile

import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';

import { createApp } from './app.js';
import { parseWithGroq } from './parse.js';

const key = process.env.GROQ_API_KEY;
const model = process.env.GROQ_MODEL ?? 'llama-3.3-70b-versatile';
const port = Number(process.env.PORT ?? 8787);

const app = createApp({
  parse: key ? (q) => parseWithGroq(q, { key, model }) : null,
  dataDir: fileURLToPath(new URL('../data', import.meta.url)),
});

createServer(app).listen(port, () => {
  console.log(`SawAI server on :${port}, parsing ${key ? `with ${model}` : 'off (no GROQ_API_KEY)'}`);
});
