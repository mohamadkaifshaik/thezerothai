// Dzeroth speech worker: keeps the language packs in the browser's private file system and turns speech into text with
// app/rust_asr, off the UI thread. lib/core/speech/speech_worker_web.dart talks to it; its answers have the shapes that
// app/rust_asr/src/lib.rs describes, as on Android. Nothing it hears or writes leaves it but as an answer, and nothing is
// logged.
//
// In:  {id, op: 'listen', vad, lid, pcm}                      how much speech, and which language
//      {id, op: 'write', asr, vad, par, language, pcm}         the words, piece by piece
//      {id, op: 'keep', name} {id, op: 'chunk', bytes} {id, op: 'end'}   a gzipped pack, unzipped and kept
//      {id, op: 'files'} {id, op: 'delete', name}
//      {id, op: 'stop'}                                        nobody wants the answer any more
// Out: {id, text} | {id, files} | {id, ack: true}, then {id, done: true} or
//      {id, failed: 'engine' | 'space' | 'damaged' | 'stopped'}
// vad, lid, asr and par are names of kept files. The engine's work is asked for one at a time (Dart sees to it). To give its
// memory back, Dart ends the worker: the memory of a WebAssembly module never shrinks.
'use strict';

const answer = (id, what, transfer) => self.postMessage({ id, ...what }, transfer ?? []);

const stopped = new Set();
const keeping = new Map();

self.onmessage = async ({ data: { id, op, ...what } }) => {
  if (op === 'stop') {
    if (keeping.has(id)) return keeping.get(id).stop();
    return stopped.add(id);
  }
  if (op === 'chunk') return keeping.get(id)?.chunk(what.bytes);
  if (op === 'end') return keeping.get(id)?.end();
  try {
    if (op === 'keep') await keep(id, what.name);
    else if (op === 'files') answer(id, { files: await kept() });
    else if (op === 'delete') await forget(what.name);
    else if (op === 'listen') await listen(id, what);
    else if (op === 'write') await write(id, what);
    answer(id, { done: true });
  } catch (error) {
    // Never the error itself: what is said there is not for a log.
    answer(id, { failed: error instanceof Failure ? error.why : 'engine' });
  } finally {
    stopped.delete(id);
    keeping.delete(id);
  }
};

class Failure extends Error {
  constructor(why) {
    super(why);
    this.why = why;
  }
}

// ---- Files -----------------------------------------------------------------
// A pack is the file `name`, and `name.ok` once all of it is there. A tab that is closed half-way leaves the first without
// the second.

const folder = async () => (await navigator.storage.getDirectory()).getDirectoryHandle('speech', { create: true });

async function remove(from, name) {
  try {
    await from.removeEntry(name);
  } catch (error) {
    // Gone already, or another tab is writing it.
    if (error.name !== 'NotFoundError' && error.name !== 'NoModificationAllowedError') throw error;
  }
}

async function forget(name) {
  const from = await folder();
  await remove(from, `${name}.ok`);
  await remove(from, name);
}

async function kept() {
  const from = await folder();
  const names = new Map();
  for await (const [name, handle] of from.entries()) names.set(name, handle);
  const files = {};
  for (const [name, handle] of names) {
    if (name.endsWith('.ok')) continue;
    if (names.has(`${name}.ok`)) files[name] = (await handle.getFile()).size;
    else if (![...keeping.values()].some((k) => k.name === name)) await remove(from, name);
  }
  return files;
}

async function keep(id, name) {
  const unzip = new DecompressionStream('gzip');
  const zipped = unzip.writable.getWriter();
  let why = null;
  // What goes wrong with the bytes shows where they are read, below.
  const quiet = () => {};
  zipped.closed.catch(quiet);
  keeping.set(id, {
    name,
    chunk: (bytes) => zipped.write(bytes).then(() => answer(id, { ack: true }), quiet),
    end: () => zipped.close().catch(quiet),
    stop: () => {
      why = 'stopped';
      zipped.abort().catch(quiet);
    },
  });
  await forget(name);
  const to = await folder();
  const out = await (await to.getFileHandle(name, { create: true })).createSyncAccessHandle();
  try {
    out.truncate(0);
    let at = 0;
    const plain = unzip.readable.getReader();
    for (;;) {
      const { done, value } = await plain.read();
      if (done) break;
      if (out.write(value, { at }) !== value.length) throw new Failure('space');
      at += value.length;
    }
    out.flush();
  } catch (error) {
    out.close();
    await forget(name);
    if (why) throw new Failure(why);
    if (error instanceof Failure) throw error;
    throw new Failure(error.name === 'QuotaExceededError' ? 'space' : 'damaged');
  }
  out.close();
  await to.getFileHandle(`${name}.ok`, { create: true });
}

// ---- The engine ------------------------------------------------------------

let loading = null;

// The functions of app/rust_asr. A page in the place of the file (the host answers so for a missing one) does not start.
function engine() {
  loading ??= (async () => {
    const reply = await fetch(new URL('asr/dz_asr.wasm', self.location.href));
    if (!reply.ok) throw new Failure('engine');
    const { instance } = await WebAssembly.instantiate(await reply.arrayBuffer(), {
      env: { dz_asr_now: () => performance.now() / 1000 },
    });
    return instance.exports;
  })();
  loading.catch(() => {
    loading = null;
  });
  return loading;
}

// Room in the engine's memory while `use` runs. The memory may grow and move at every call, so a view of it is never kept.
class Room {
  constructor(asr) {
    this.asr = asr;
    this.taken = [];
  }

  take(size) {
    const at = this.asr.dz_asr_alloc(size);
    if (at === 0) throw new Failure('engine');
    this.taken.push([at, size]);
    return at;
  }

  put(bytes) {
    const at = this.take(bytes.byteLength);
    new Uint8Array(this.asr.memory.buffer, at, bytes.byteLength).set(
      new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength),
    );
    return at;
  }

  // Straight from the disk, so that a pack is in memory once.
  async file(name) {
    const from = await folder();
    await from.getFileHandle(`${name}.ok`);
    const file = await (await from.getFileHandle(name)).getFile();
    const at = this.take(file.size);
    let to = at;
    const reader = file.stream().getReader();
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      new Uint8Array(this.asr.memory.buffer, to, value.length).set(value);
      to += value.length;
    }
    return [at, file.size];
  }

  free() {
    for (const [at, size] of this.taken) this.asr.dz_asr_dealloc(at, size);
    this.taken = [];
  }
}

async function within(use) {
  const asr = await engine();
  const room = new Room(asr);
  try {
    return await use(asr, room);
  } finally {
    room.free();
  }
}

function text(asr, at) {
  if (at === 0) return null;
  const memory = new Uint8Array(asr.memory.buffer);
  return new TextDecoder().decode(memory.subarray(at, memory.indexOf(0, at)));
}

const made = (object) => {
  if (object === 0) throw new Failure('engine');
  return object;
};

let helpers = 0;
let model = { name: null, at: 0 };

const listen = (id, { vad, lid, pcm }) =>
  within(async (asr, room) => {
    if (helpers === 0) {
      helpers = made(asr.dz_asr_helpers_load(...(await room.file(vad)), ...(await room.file(lid))));
      room.free();
    }
    const said = text(asr, asr.dz_asr_listen(helpers, room.put(pcm), pcm.length));
    if (said === null) throw new Failure('engine');
    answer(id, { text: said });
  });

// Another model is let go of first, so that there is never more than one in memory.
async function open(asr, room, { asr: pack, vad, par }) {
  if (model.name === pack) return model.at;
  asr.dz_asr_model_close(model.at);
  model = { name: null, at: 0 };
  const at = made(
    asr.dz_asr_model_load(...(await room.file(pack)), ...(await room.file(vad)), ...(await room.file(par))),
  );
  room.free();
  model = { name: pack, at };
  return at;
}

const write = (id, what) =>
  within(async (asr, room) => {
    const at = await open(asr, room, what);
    const language = room.put(new TextEncoder().encode(`${what.language}\0`));
    const file = made(asr.dz_asr_file_new(at, room.put(what.pcm), what.pcm.length, language));
    room.free();
    try {
      while (!stopped.has(id)) {
        const said = text(asr, asr.dz_asr_file_next(file));
        if (said === null) throw new Failure('engine');
        if (said === '') break;
        answer(id, { text: said });
        // Hears a stop between two pieces.
        await new Promise((resolve) => setTimeout(resolve));
      }
    } finally {
      asr.dz_asr_file_free(file);
    }
  });
