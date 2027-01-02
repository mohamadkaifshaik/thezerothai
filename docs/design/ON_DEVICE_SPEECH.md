# Speech to text on the device

How the app turns speech into text: what it does, why it is built this way, where the code is, and how to extend it.
To turn it on, follow [the rollout runbook](../runbooks/on-device-speech-rollout.md). The engine itself is explained in
[app/rust_asr](../../app/rust_asr/README.md).

> **State: built, not on.** All three flags are off. It was never measured on a phone; that comes first.

## What a person gets

| Feature | Flag | Android | Web |
|---|---|---|---|
| Read a voice message as text; tap a word to play from there; find it in search | `local_voice_transcribe` | yes | yes |
| Turn a recording into text before it is sent | `local_voice_transcribe` | yes | yes |
| Captions of a post's video, in the editor | `local_video_captions` | yes | yes |
| Captions over a chat video (CC) | `local_video_captions` | yes | yes |
| Speak instead of typing: messages, posts, replies, articles, both searches | `local_dictation` | yes | no: a browser cannot keep up |
| A translation of it: voice messages, chat videos, and what is dictated into a message | `local_translation` too | yes | no |

iOS has none of it. 43 languages: 12 Indian ones (Hindi, Bengali, Marathi, Telugu, Tamil, Gujarati, Urdu, Kannada, Odia,
Malayalam, Punjabi, Assamese) and 31 others. For the other ten scheduled languages of India there is no model; the app says
so by name.

## Decisions

- **Nothing leaves the device.** Encrypted chats must not be read by any server, ours included. So there is no request, log,
  crash report or analytics event with sound, text or even the detected language, and errors carry no detail. One exception, which
  the person has to turn on: with a [translation](ON_DEVICE_TRANSLATION.md), Google's ML Kit tells Google the two languages and how
  long the text was, never the text.
- **No silent fallback to the server.** With `local_video_captions` on, a device that can make captions never sends a video to
  be transcribed, also not after a failure, and neither does one that could not find out whether it can: it asks to try again.
  Only where the device *cannot* (iOS, a build without the engine, a browser without SIMD or private files, which some
  private windows refuse) does the server make them, as without the flag.
- **A person decides about every download.** A language is 31 to 40 MB, so its button always states the size. Music or silence
  downloads nothing: the small helpers find out first whether anybody speaks.
- **Ask instead of guessing a language.** See the rule below.
- **One flow for every recording.** Voice messages, recordings, and both kinds of video go through `SpeechFlow`, so a prompt,
  an error or a rule is written once.
- **The engine is a file like any other.** Its models are not in the app, their hashes are. A file that is not exactly the
  expected one is thrown away, whoever put it on the server.

## How it works

```
 bubble / recording bar / video editor / chat video          field with a DictationButton
              |  draws the state with SpeechFlowView                  |
        SpeechFlow  (one per recording)                          Dictation  (one per field)
   speech? -> language? -> pack here? -> write -> keep                |
              |                                                       |
              +------------------- SpeechService ---------------------+        one for the app
                 |            |              |            |         |
            SpeechAudio  SpeechEngine  SpeechPackStore  Spoken   MicSamples
            sound file   the engine    language packs   Languages
             -> 16 kHz       |              |  ^
                 |           |              |  +-- SpeechPackDownloader <- our bucket (hash checked)
 Android:  MediaCodec     isolate +     files of
           (Kotlin)       libdz_asr.so  the app
 Web:      WebAudio,      asr_worker.js private files
           FFmpeg worker  + dz_asr.wasm (OPFS)
```

| Path | What is there |
|---|---|
| `app/lib/core/speech/speech_service.dart` | All parts together. Screens get it from the widget tree and open a flow. |
| `app/lib/core/speech/speech_flow.dart` | The steps from sound to text, as states |
| `app/lib/core/speech/dictation.dart`, `field_dictation.dart` | Speaking into a field, and the microphone it shares with a [translated](ON_DEVICE_TRANSLATION.md) one |
| `app/lib/core/speech/speech_languages.dart`, `speech_packs.dart` | The languages; the files with their sizes and hashes |
| `app/lib/core/speech/speech_choice.dart` | Which language a recording is in |
| `app/lib/core/speech/*_io.dart`, `*_web.dart` | Android and the browser |
| `app/lib/shared/widgets/speech/` | The view of a flow, the two sheets, the dictation button, every text (`speech_copy.dart`) |
| `app/lib/app/speech_wiring.dart` | Builds it, and stops it when the vault closes |
| `app/lib/features/messages/domain/chat_transcripts.dart` | Transcripts of voice messages and videos |
| `app/lib/features/media/domain/speech_captions.dart` | Words to caption lines |
| `app/rust_asr/`, `app/web/asr_worker.js`, `scripts/asr/` | The engine, its browser worker, building and publishing |
| `infra/terraform/modules/speech-models/` | The public bucket of the models |

### Which language

The detector is right 99% of the time when it is at least 80% sure, which is about half of the recordings. Less sure, it
confuses neighbours: Punjabi was found in 15 of 30 clips, Odia in 12. So `chooseSpeechLanguage` uses, in this order:

1. the detector, when it is at least 80% sure (a language without a model is said by name, and nothing is downloaded);
2. the language last chosen in this chat;
3. the language the person hears, when it is only one and the detector finds it possible at all;
4. a question, with their languages first and the detector's guesses after them.

The answer to a question, or to **Change** under a transcript, is remembered for the chat.

### Where text is kept

- **Of a message:** in the vault, sealed like the message (`vault_transcripts`). It goes when the message goes: deleted,
  expired, unsent, or with the vault. A write that comes too late is refused, so an expired message never leaves its words
  behind. Message search reads it together with what was typed.
- **Of anything else** (a recording, captions, dictation): nowhere but in the field or the video project it was made for.
- **Packs** belong to the device, not to the account. A sign-out leaves them; Settings > Data usage > Speech to text deletes
  them, also while the features are off.

### Memory and time

The engine takes about 100 MB while it works. It does one thing at a time, on one thread, and lets go of the memory after two
minutes without work, when the vault closes, or before a pack is deleted. Measured on a server CPU: native 10 to 36 times
faster than speech, in the browser 2 to 5 times. **It was not measured on a phone yet**; the runbook asks for that first.

## How good it is

Word error rate counts every wrong, missing or extra word, also a different spelling or two words written as one. Measured
with 30 read-aloud clips per language (FLEURS): Hindi 10%, Bengali 12%, Urdu 15%, Telugu 17%, Marathi 19%, Gujarati, Punjabi,
Kannada and Assamese 20%, Malayalam 22%, Odia 23%, Tamil 24%, English 8%. Most of the errors are one or two letters or a
space, so the text reads well, but names and numbers slip. That is why the sound always stays beside the text.

Against others, by the engine's own published benchmark: in the Indian languages it was better than OpenAI's open Whisper
large-v3 in 29 of 29 tests, and than Google's cloud model (Chirp 3) in 18 of 33. In English the large cloud models are clearly
better.

## Extend it

- **A new place that turns a recording into text:** make a `SpeechFlow` with where the sound comes from (`SpeechAudio`) and
  what it keeps (`SpeechMemory`, or `NoSpeechMemory`). Show it with `SpeechFlowView`, begin it with `startSpeech`. Dispose it
  when the place is gone.
- **Dictation in another field:** put a `DictationButton` with the field's controller beside it. It draws nothing where there
  is no dictation. Give it `onChanged` when a cubit follows the text.
- **Another language of the engine:** a line in `speech_languages.dart`; if its pack is new, one in `speech_packs.dart`, and run
  `scripts/asr/publish-models.sh`. Offer only languages whose accuracy is known.
- **Newer models:** change revision, sizes and hashes in `speech_packs.dart`. They go to a new folder of the bucket, so older
  apps keep working. The app deletes the old files by itself.
- **A translation beside the text:** [ON_DEVICE_TRANSLATION.md](ON_DEVICE_TRANSLATION.md).
- **Another engine** (for the ten missing Indian languages): implement `SpeechEngine`. Nothing above it knows `tinyasr`.

## Test it

| What | How |
|---|---|
| Everything above the engine | `flutter test test/core/speech test/shared/widgets/speech`, and the tests of each feature; the parts are in `test/support/fakes/fake_speech.dart` |
| The pictures | `test/looks/speech_look_test.dart` |
| The engine with real models | `app/rust_asr/README.md`. With `DZ_ASR_LIB` and `DZ_ASR_MODELS` set, `speech_engine_io_test.dart` uses it too. |
| The browser's worker | `node --test app/test/web/asr_worker_test.mjs` |
| A real browser | `app/integration_test/speech_web_test.dart`; its header has the commands |

## Watch out

- Somebody else made the recording. A small file can hold days of silence, so nothing is read beyond `kLongestSound`. In a
  browser only our Android app's recordings go to the browser's decoder, cut to that length first (`adts.dart`); it cannot
  stop by itself. Everything else goes through FFmpeg, 10 MB to download the first time.
- The microphone's sound is kept from the moment it is on (`samplesOf`). `record` drops what nobody listens to, and the engine
  may first have to finish something else.
- Never log, report or name in an error what was said, a language that was heard, or a file of a message.
- `dz_asr_file_next` answers an empty text at the end and NULL for a failure. Taking one for the other would cut a transcript
  without a word.
- A page that is still open must not meet a newer worker: change the `?v=` number together with `asr_worker.js` or
  `video_worker.js`.
- On the host, a missing file is answered with the app's page. `supported()` looks at the content type for that reason, and
  `firebase.json` must never make `/asr/**` immutable.
- The engine takes a sentence that is repeated word for word for its own echo and drops it. A test that loops one clip loses
  words.

## Known limits

- Names, numbers and word endings slip, most of all in Tamil and in noise.
- Punjabi is written in Gurmukhi only. A recording that changes its language half-way is written in one.
- A transcript is made when somebody asks for it, on each device again. It is not synced and not part of a backup.
