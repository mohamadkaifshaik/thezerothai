// @ffmpeg/core 0.12.10, single-threaded UMD distribution. Loaded only on a video pick.
importScripts('ffmpeg/0.12.10/ffmpeg-core.js');

let wasmBinaryPromise = null;

function loadWasmBinary() {
  if (!wasmBinaryPromise) {
    wasmBinaryPromise = fetch('ffmpeg/0.12.10/ffmpeg-core.wasm')
      .then((res) => {
        if (!res.ok) throw new Error('wasm_fetch');
        return res.arrayBuffer();
      })
      .catch((err) => {
        wasmBinaryPromise = null;
        throw err;
      });
  }
  return wasmBinaryPromise;
}

self.onmessage = async ({data}) => {
  let stage = 'init';
  try {
    stage = 'wasm_fetch';
    const wasmBinary = await loadWasmBinary();
    stage = 'core_init';
    const core = await createFFmpegCore({ wasmBinary });
    if (data.pcmCommand && data.bytes) {
      // A voice message for the speech engine, small and in memory only.
      core.FS.mkdir('/in');
      core.FS.writeFile('/in/source', data.bytes);
    }
    stage = 'input_fetch';
    const inputRes = data.bytes ? null : await fetch(data.url);
    if (inputRes && !inputRes.ok) throw new Error('input_fetch');
    if (data.pcmCommand) {
      stage = 'audio_extraction';
      if (inputRes) {
        // The sound of a video. That stays the browser's blob and is read from it a part at a time.
        core.FS.mkdir('/in');
        core.FS.mount(core.FS.filesystems.WORKERFS, {blobs: [{name: 'source', data: await inputRes.blob()}]}, '/in');
      }
      if (core.exec(...data.pcmCommand) !== 0) throw new Error('audio_extraction');
      const pcm = core.FS.readFile('sound.f32');
      self.postMessage({pcm}, [pcm.buffer]);
      return;
    }
    core.FS.writeFile('input', new Uint8Array(await inputRes.arrayBuffer()));
    if (data.captionCommands) {
      stage = 'audio_extraction';
      const captionAudio = [];
      for (const segment of data.captionCommands) {
        core.reset();
        if (core.exec(...segment.args) !== 0) throw new Error('audio_extraction');
        captionAudio.push(core.FS.readFile(segment.output));
      }
      self.postMessage({captionAudio}, captionAudio.map(chunk => chunk.buffer));
      return;
    }
    stage = 'artwork';
    for (const item of data.artwork ?? []) {
      core.FS.writeFile(item.path, item.png);
    }
    stage = 'encode';
    if (core.exec(...data.encode) !== 0) throw new Error('encode');
    core.reset();
    // The 0.12.10 probe can leave ret at -1 after writing a successful report.
    // Each pick has a fresh filesystem, so read the newly produced report.
    stage = 'probe';
    core.ffprobe(...data.probe);
    const metadata = core.FS.readFile('metadata.json', {encoding: 'utf8'});
    if (!JSON.parse(metadata).streams?.length) throw new Error('metadata');
    stage = 'poster';
    let poster;
    const candidates = Array.isArray(data.poster[0]) ? data.poster : [data.poster];
    for (const args of candidates) {
      core.reset();
      const success = core.exec(...args) === 0;
      if (core.FS.analyzePath('poster.jpg').exists) {
        const candidate = core.FS.readFile('poster.jpg');
        if (success && candidate.length > 0) {
          poster = candidate;
          break;
        }
        core.FS.unlink('poster.jpg');
      }
    }
    if (!poster) throw new Error('poster');
    stage = 'read_video';
    const video = core.FS.readFile('post.mp4');
    // Hash the encoded container bytes, including its headers, in the worker.
    stage = 'digest';
    core.reset();
    if (core.exec('-f', 'data', '-i', 'post.mp4', '-map', '0:0', '-c', 'copy',
                  '-f', 'md5', 'digest.txt') !== 0) throw new Error('digest');
    const digest = /^MD5=([0-9a-f]{32})$/i.exec(core.FS.readFile('digest.txt', {encoding: 'utf8'}).trim());
    if (!digest) throw new Error('digest');
    const fullMd5 = btoa(String.fromCharCode(...digest[1].match(/../g).map(pair => parseInt(pair, 16))));
    self.postMessage({metadata, video, poster, fullMd5}, [video.buffer, poster.buffer]);
  } catch (_) {
    self.postMessage({error: true, stage});
  }
};
