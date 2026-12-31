// node --test app/test/web/asr_worker_test.mjs
// The web's speech worker, with a private file system in memory. Set DZ_ASR_MODELS (a folder of unzipped models, see
// scripts/asr/fetch-models.sh) after `make speech-web` to hear the real engine as well; without it those tests are skipped.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const wasm = here('../../web/asr/dz_asr.wasm');
const models = process.env.DZ_ASR_MODELS;
const real = { skip: !(models && existsSync(wasm)) && 'no DZ_ASR_MODELS, or no web/asr/dz_asr.wasm' };

// ---- The browser around the worker -----------------------------------------
const files = new Map();
let room = Infinity;
const gone = () => Object.assign(new Error('gone'), { name: 'NotFoundError' });
const file = (name) => ({
  kind: 'file',
  getFile: async () => new Blob([files.get(name)]),
  createSyncAccessHandle: async () => {
    let bytes = Buffer.alloc(0);
    return {
      truncate: () => { bytes = Buffer.alloc(0); files.set(name, bytes); },
      write: (chunk, { at }) => {
        if (at + chunk.length > room) throw Object.assign(new Error('full'), { name: 'QuotaExceededError' });
        assert.equal(at, bytes.length);
        bytes = Buffer.concat([bytes, chunk]);
        files.set(name, bytes);
        return chunk.length;
      },
      flush: () => {},
      close: () => {},
    };
  },
});
const folder = {
  getFileHandle: async (name, options) => {
    if (!files.has(name)) {
      if (!options?.create) throw gone();
      files.set(name, Buffer.alloc(0));
    }
    return file(name);
  },
  removeEntry: async (name) => { if (!files.delete(name)) throw gone(); },
  entries: async function* () { for (const name of [...files.keys()]) yield [name, file(name)]; },
};
Object.defineProperty(globalThis, 'navigator', {
  value: { storage: { getDirectory: async () => ({ getDirectoryHandle: async () => folder }) } },
  configurable: true,
});

let reply = () => new Response('<!doctype html>', { headers: { 'content-type': 'text/html' } });
globalThis.fetch = async (url) => {
  assert.equal(String(url), 'https://app.test/asr/dz_asr.wasm');
  return reply();
};
const said = [];
let told = () => {};
globalThis.self = {
  location: { href: 'https://app.test/asr_worker.js' },
  postMessage: (m) => { said.push(m); told(); },
};
createRequire(import.meta.url)('../../web/asr_worker.js');
const send = (message) => self.onmessage({ data: message });

// Every answer to `id`, up to its last.
async function answers(id) {
  for (;;) {
    const mine = said.filter((m) => m.id === id);
    if (mine.some((m) => m.done || m.failed)) return mine;
    await new Promise((resolve) => { told = resolve; });
  }
}
let next = 1;
async function ask(message) {
  const id = next++;
  send({ id, ...message });
  return answers(id);
}
async function keep(name, chunks) {
  const id = next++;
  send({ id, op: 'keep', name });
  for (const bytes of chunks) send({ id, op: 'chunk', bytes });
  send({ id, op: 'end' });
  return answers(id);
}
const stored = async () => (await ask({ op: 'files' }))[0].files;

// ---- Files -----------------------------------------------------------------
test('a pack is unzipped, kept, listed and deleted', async () => {
  const zipped = gzipSync(Buffer.alloc(200000, 7));
  const said = await keep('hi-1', [zipped.subarray(0, 50), zipped.subarray(50)]);
  assert.equal(said.filter((m) => m.ack).length, 2);
  assert.deepEqual(await stored(), { 'hi-1': 200000 });
  assert.ok((await ask({ op: 'delete', name: 'hi-1' })).at(-1).done);
  assert.ok((await ask({ op: 'delete', name: 'hi-1' })).at(-1).done, 'twice is fine');
  assert.equal(files.size, 0);
});

test('half a pack, a damaged one or a full disk leaves nothing', async () => {
  const zipped = gzipSync(Buffer.from('some model'.repeat(1000)));
  const id = next++;
  send({ id, op: 'keep', name: 'half' });
  send({ id, op: 'chunk', bytes: zipped.subarray(0, 20) });
  send({ id, op: 'stop' });
  assert.equal((await answers(id)).at(-1).failed, 'stopped');
  assert.equal((await keep('bad', [Buffer.from('no gzip at all')])).at(-1).failed, 'damaged');
  assert.equal((await keep('cut', [zipped.subarray(0, 20)])).at(-1).failed, 'damaged');
  room = 100;
  assert.equal((await keep('big', [zipped])).at(-1).failed, 'space');
  room = Infinity;
  assert.deepEqual(await stored(), {});
  assert.equal(files.size, 0);
});

test('what a closed tab left behind is not taken for a pack, and goes', async () => {
  files.set('left-1', Buffer.from('ab'));
  assert.deepEqual(await stored(), {});
  assert.equal(files.size, 0);
});

// ---- The engine ------------------------------------------------------------
const helpers = { vad: 'vad', lid: 'lid' };

test('a page in the place of the engine is an error, and is tried again next time', async () => {
  for (const op of ['listen', 'write']) {
    const heard = await ask({ op, ...helpers, asr: 'x', par: 'x', language: 'hi', pcm: new Float32Array(16) });
    assert.deepEqual(heard.map((m) => m.failed), ['engine']);
  }
});

function clip() {
  const wav = readFileSync(here('../../rust_asr/tests/data/hi.wav'));
  const at = wav.indexOf('data') + 8;
  const pcm = new Float32Array((wav.length - at) >> 1);
  for (let i = 0; i < pcm.length; i++) pcm[i] = wav.readInt16LE(at + i * 2) / 32768;
  return pcm;
}
function useRealEngine() {
  reply = () => new Response(readFileSync(wasm), { headers: { 'content-type': 'application/wasm' } });
  for (const [name, path] of [
    ['vad', 'silero_vad.onnx'], ['lid', 'tinylid.bin'], ['par', 'tinypar.tpar'], ['hi', 'hi-mr-ur.tzf'],
  ]) {
    files.set(name, readFileSync(`${models}/${path}`));
    files.set(`${name}.ok`, Buffer.alloc(0));
  }
}
const write = { op: 'write', asr: 'hi', vad: 'vad', par: 'par', language: 'hi' };

test('the real engine hears Hindi and writes it down', real, async () => {
  useRealEngine();
  const heard = JSON.parse((await ask({ op: 'listen', ...helpers, pcm: clip() }))[0].text);
  assert.equal(heard.g[0][0], 'hi');
  assert.ok(heard.ms > 1000);
  const pieces = (await ask({ ...write, pcm: clip() })).filter((m) => m.text).map((m) => JSON.parse(m.text));
  const words = pieces.flatMap((p) => p.w).map((w) => w[0]).join(' ');
  assert.equal(words, 'टेलीविज़न रिपोर्टों में प्लांट से निकलने वाला सफ़ेद धुआं दिखाया गया है.');
});

test('the real engine stops when it is told to, and works again', real, async () => {
  useRealEngine();
  const id = next++;
  send({ id, ...write, pcm: clip() });
  send({ id, op: 'stop' });
  assert.deepEqual((await answers(id)).map((m) => m.text), [undefined]);
  assert.ok((await ask({ ...write, pcm: clip() })).at(-1).done);
});

test('a missing model or an unknown language fails, and only this once', real, async () => {
  useRealEngine();
  assert.equal((await ask({ ...write, asr: 'nowhere', pcm: clip() })).at(-1).failed, 'engine');
  assert.equal((await ask({ ...write, language: 'xx', pcm: clip() })).at(-1).failed, 'engine');
  assert.ok((await ask({ ...write, pcm: clip() })).at(-1).done);
});
