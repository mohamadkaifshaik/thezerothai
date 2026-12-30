# dz_asr: the speech engine

A thin C interface over [`tinyasr`](https://github.com/dkaraush/tinyasr), which turns speech into text on the device. The same
source makes `libdz_asr.so` for Android and `dz_asr.wasm` for the web. What the app does with it is explained in
[docs/design/ON_DEVICE_SPEECH.md](../../docs/design/ON_DEVICE_SPEECH.md); start there.

It shares nothing with the encryption core (`crypto/`, `app/rust`): another workspace, another library, another worker.

| Path | What it is |
|---|---|
| `src/lib.rs` | The interface. Its header comment has the rules every function follows. |
| `src/engine.rs` | The objects behind it: helpers (is this speech, in which language), a language pack, a recording, live speech |
| `src/json.rs` | The answers, written by hand: a few shapes need no library |
| `tests/abi.rs` | Calls it the way the app does, with real models |
| `examples/bench.rs` | Speed, memory and accuracy on the device it runs on |
| `.cargo/config.toml` | NEON for 32-bit phones |
| `vendor/tinyasr/` | The engine's source, **not in the repository yet** (see below) |

## The engine

**Status: the engine still has to be copied in.** Everything around it is finished. Until then Android and web builds leave
the library out, `SpeechEngine.supported()` answers false, and no speech button shows, whatever the flags say.

Why it is missing: the only release on crates.io, 0.1.0, is under the **GPL-3.0** and must not ship in this app. The authors
changed the licence to Apache-2.0 on 2026-12-29, after that release. The repository allows no git dependencies, so the
source is copied:

```bash
git clone https://github.com/dkaraush/tinyasr /tmp/tinyasr
```

```bash
scripts/asr/vendor-engine.sh /tmp/tinyasr
```

The script refuses a copy whose `LICENSE` or `Cargo.toml` does not say Apache-2.0, and writes the commit to
`vendor/tinyasr/UPSTREAM`. Then run the tests below and commit the folder with `Cargo.lock`. A new dependency needs the
owner's yes ([development.md](../../docs/guides/development.md)).

## Test

```bash
scripts/asr/fetch-models.sh app/rust_asr/models
```

```bash
cd app/rust_asr && DZ_ASR_MODELS=$PWD/models cargo test --release
```

Without `DZ_ASR_MODELS` the tests that need models pass without doing anything; CI (job `speech`) always sets it. One slow
test, about memory in a long session, runs with `-- --ignored`.

CI also runs `cargo fmt --check`, `cargo clippy --release --all-targets -- -D warnings`, and `cargo deny --config
../../crypto/deny.toml check` with the policy of the encryption core.

## Measure on a phone

Do this before a flag is turned on, and again after every change of the engine or the models. Take real voice messages, not
read-out sentences. Put `clip.txt`, with what is said, beside `clip.wav` (16-bit, mono, 16 kHz).

```bash
cargo ndk --platform 24 -t arm64-v8a build --release --example bench
```

```bash
adb push target/aarch64-linux-android/release/examples/bench models clips /data/local/tmp/asr/
```

```bash
adb shell 'cd /data/local/tmp/asr && ./bench models hi-mr-ur.tzf hi 1 clips/*.wav'
```

| On a phone with 4 GB of memory | Must be |
|---|---|
| A one-minute message | written in 15 s or less |
| Peak memory (`VmHWM`) | 200 MB or less |
| Words wrong, on real clips | 35% or less; a language above that leaves `kSpeechLanguages` |

Try 1 and 2 threads. The app uses `kSpeechThreads` in `app/lib/core/speech/speech_engine_io.dart`.

## How it is built

- **Android:** `app/rust_builder/android/build.gradle` runs `cargo ndk` for it exactly as for the encryption core
  ([crypto/README.md](../../crypto/README.md#android)), into `app/build/dzmls_flutter/asrJniLibs`. About 1 MB per ABI.
  `scripts/ci/check-android-bundle.sh` checks both libraries.
- **Web:** `make speech-web` writes `app/web/asr/dz_asr.wasm` (not committed; 230 KB zipped). `app/web/asr_worker.js` loads it
  when speech is first used.

## Bring the engine up to date

1. `git rm -r app/rust_asr/vendor/tinyasr`, then the vendoring steps above with a newer checkout.
2. If the new version wants new model files: change the revision, sizes and hashes in
   `app/lib/core/speech/speech_packs.dart`, and publish them with `scripts/asr/publish-models.sh`. Older apps keep the old
   folder of the bucket.
3. Run the tests and the benchmark. The expected text of `tests/data/hi.wav` may change; read the new one before you accept it.

## Watch out

- The models of `DzFile` and `DzLive` are borrowed for as long as an `Arc` beside them lives. Keep the borrowing field first.
- The engine drops a sentence that is said twice in a row in live speech: it takes it for its own echo. A test that repeats one
  clip loses words for that reason.
- No text and no sound may ever be logged here, a panic message included.
