# Turn on speech to text on the device

What it is: [design/ON_DEVICE_SPEECH.md](../design/ON_DEVICE_SPEECH.md). Three flags, each on its own:
`local_voice_transcribe`, `local_video_captions`, `local_dictation`. All are off in dev and prod. A fourth, `local_translation`, adds the
translation ([step 5](#5-translation)).

**To stop it at any time:** turn the flag off. The buttons disappear at the next `GetMe`; transcripts that were kept stay in
the vault, and people can still delete the downloads. To stop the downloads alone, set `public = false` on the module
`speech_models` and apply.

## 1. Measure it on a phone

Run the benchmark in [app/rust_asr/README.md](../../app/rust_asr/README.md#measure-on-a-phone) on a phone with 4 GB of memory,
with real voice messages. **If a limit there is missed, stop**: leave the flags off, or take the language out of
`kSpeechLanguages`. For the web, time a one-minute message in Chrome on an ordinary laptop: 30 seconds or less.

## 2. Publish the models

Per environment, dev first. Needs `gcloud auth login` with write access to the bucket.

1. `terraform apply` makes the bucket `<project>-speech-models`. It is public on purpose: the models are, and the app must send
   no token there.
2. Copy the files (710 MB), each checked against the hash in the app. CI also takes its models from the dev bucket from then
   on, and from Hugging Face only when that fails:

   ```bash
   scripts/asr/publish-models.sh <project>-speech-models /tmp/speech-models
   ```

## 3. Turn it on in dev, and look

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

## 4. Prod

1. The app must have been released with the engine inside. An older one shows nothing.
2. Repeat step 2 for prod.
3. Raise the ceiling of the flag in `scripts/promotion/flag-ceiling.json` in a pull request of its own, then the percentage in
   Terraform, in steps. Voice messages and chat videos also need `chat_media`, `chat_voice` and `chat_video`.

**Cost:** recognition is free. A download is about 0.4 US cents of network traffic; there is an alert on the budget, not on the
bucket.

## 5. Translation

What it is: [design/ON_DEVICE_TRANSLATION.md](../design/ON_DEVICE_TRANSLATION.md). The flag is `local_translation`; it shows nothing
without the flags above. **To stop it:** turn the flag off. People can still delete the models in Settings.

**The library is in every Android app from the release that brings it, flag on or off.** So do step 1 before that release, not only
before the flag. An arm64 phone downloads 27.3 MB instead of 20.2 MB, a third more (measured with `bundletool get-size` on the commits
before and after). The bundle itself grew by 40 MB: Google Play gets the library once more as debug symbols, which no phone downloads.

### Look at it on a phone first

Nothing below was ever done: the tests of the app use a stand-in for ML Kit. With the flag on in dev:

1. **Before turning translation on, watch the network** from the start of the app on, with a transcript open. No request may go to
   Google for ML Kit. **If one does, stop:** the privacy policy and the notice say that it is only after the person turned it on.
2. Turn it on. The notice comes first. Translate a Hindi message into English: one download with its size, then the sentences one
   after the other. Close the chat and open it again, in airplane mode: the translation is there at once.
3. On mobile data, download a model: it says so, and does not wait for Wi-Fi.
4. In airplane mode, ask for a model: what it says after ten minutes, and that "Try again" works once the phone is online.
5. Hindi into Tamil, and English into Chinese: let people who read them judge ten real messages each. Look which script the Chinese is
   in; if it is Simplified only, say so in the list of languages (`translation_languages.dart`).
6. Send a Malayalam and a Punjabi message: it names the language, and keeps the text.
7. Measure the memory (`adb shell dumpsys meminfo com.dzeroth.dzeroth`) before, while it translates, and after Transcript is chosen:
   it has to come back down.
8. Play a video with CC in all three modes. The badge can be read on every picture, also in the dark theme and in your own bubbles.
9. Dictate Hindi into an English message, for a few minutes. How long does it take from the end of a sentence to its text? Type and delete
   between two sentences, and in the middle of one, with the keyboard you use every day: no letter may be lost or doubled. Send while
   something is still in the pill.
10. Measure the memory again while you dictate like that: both engines are loaded then, on a phone with 4 GB.

### Before prod

1. The owner approves the paragraph "Translation of speech" in `app/web/privacy.html`.
2. Answer Google Play's data safety form again ([console-answers.md](../../releases/play-store/console-answers.md)).
3. Google wants to be named in the help and in the store. Add to `app/web/help.html`, in the section Messages:

   ```html
   <div class="qa">
   <h3>Can I read a voice message in my language?</h3>
   <div class="prose">
   <p>On Android, yes. Choose Transcribe beside the message, then Translate with Google. Your phone translates it with Google Translate's models. The words are not sent to Google.</p>
   </div>
   </div>
   ```

   Say there as well that a message can be dictated in another language, if that is on by then. Then add to the store description, under MESSAGES:
   "Read voice messages in your language, translated on your phone with Google Translate".
4. Raise the ceiling of `LOCAL_TRANSLATION` in `scripts/promotion/flag-ceiling.json` in a pull request of its own, then the percentage.
