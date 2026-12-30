// node serve_models.mjs <folder of .gz files> <port>
// The models for speech_web_test.dart, as our bucket would give them; `damaged/` gives the right size and wrong bytes.
import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { basename, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [folder, port] = process.argv.slice(2);
const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const clips = { 'hi.wav': here('../../rust_asr/tests/data/hi.wav'), 'feed-clip.mp4': here('../fixtures/feed-clip.mp4') };

createServer((request, response) => {
  const name = basename(request.url);
  const path = clips[name] ?? join(folder, name);
  response.setHeader('Access-Control-Allow-Origin', '*');
  if (!existsSync(path)) return response.writeHead(404).end();
  if (request.url.startsWith('/damaged/')) return response.end(Buffer.alloc(statSync(path).size, 1));
  createReadStream(path).pipe(response);
}).listen(Number(port), 'localhost');
