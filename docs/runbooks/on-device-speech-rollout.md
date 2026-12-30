# Turn on speech to text on the device

What it is: [design/ON_DEVICE_SPEECH.md](../design/ON_DEVICE_SPEECH.md). Three flags, each on its own:
`local_voice_transcribe`, `local_video_captions`, `local_dictation`. All are off in dev and prod.

**To stop it at any time:** turn the flag off. The buttons disappear at the next `GetMe`; transcripts that were kept stay in
the vault, and people can still delete the downloads. To stop the downloads alone, set `public = false` on the module
`speech_models` and apply.

## 1. Bring in the engine (once)

1. Copy the source in, as [app/rust_asr/README.md](../../app/rust_asr/README.md#the-engine) says. The script refuses anything
   that is not under Apache-2.0. **Never use the release 0.1.0 from crates.io: it is under the GPL.**
2. Commit `vendor/tinyasr` and `Cargo.lock` in a pull request of its own. The CI job `speech` now runs its tests with real
   models; Android and web builds include it from here on.

## 2. Measure it on a phone

Run the benchmark in [app/rust_asr/README.md](../../app/rust_asr/README.md#measure-on-a-phone) on a phone with 4 GB of memory,
with real voice messages. **If a limit there is missed, stop**: leave the flags off, or take the language out of
`kSpeechLanguages`. For the web, time a one-minute message in Chrome on an ordinary laptop: 30 seconds or less.

## 3. Publish the models

Per environment, dev first. Needs `gcloud auth login` with write access to the bucket.

1. `terraform apply` makes the bucket `<project>-speech-models`. It is public on purpose: the models are, and the app must send
   no token there.
2. Copy the files (710 MB), each checked against the hash in the app:

   ```bash
   scripts/asr/publish-models.sh <project>-speech-models /tmp/speech-models
   ```

## 4. Turn it on in dev, and look

Set the flag for dev in Terraform. Then, on the phone (and in Chrome, except for dictation):

1. Transcribe a Hindi message: the sheet asks for one download with its size. Then switch to airplane mode and transcribe
   another one. Tap a word. Search for it. Restart the app: the text is still there.
2. In a chat whose messages disappear after a minute, transcribe near the end: no text is left, and search finds nothing.
3. Send Punjabi and Odia messages in a new chat: the app asks for the language, and not again for the second message.
4. Send a Nepali message: it says that Nepali isn't supported yet, and downloads nothing.
5. Switch the network off and on during a download: it can be tried again.
6. Watch the network during a transcription: no request.
7. Make captions for a trimmed video; close the tool half-way; show CC on a chat video.
8. Dictate into a message, and send while the microphone is on: it goes off.
9. Settings > Data usage > Speech to text: delete a language. The storage bar follows, transcripts stay.

Before a language goes to prod, let people who speak it judge ten real messages.

## 5. Prod

1. The two workflows and the app must have been released with the engine inside (step 1). An app without it shows nothing.
2. Repeat step 3 for prod.
3. Raise the ceiling of the flag in `scripts/promotion/flag-ceiling.json` in a pull request of its own, then the percentage in
   Terraform, in steps. Voice messages and chat videos also need `chat_media`, `chat_voice` and `chat_video`.

**Cost:** recognition is free. A download is about 0.4 US cents of network traffic; there is an alert on the budget, not on the
bucket.
