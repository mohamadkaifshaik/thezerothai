# Translation of speech on the device

How the app shows what somebody said in another language, and writes what a person dictates in another one: what it does, why, where
the code is, and how to extend it. It stands on [speech to text](ON_DEVICE_SPEECH.md), which writes the words down. To turn it on, follow
[the rollout runbook](../runbooks/on-device-speech-rollout.md#5-translation).

> **State: built, not on.** The flag `local_translation` is off. It was never run with the real ML Kit on a phone; that comes first.

## What a person gets

| Place | Needs also | Android | Web, iOS |
|---|---|---|---|
| Under a voice message | `local_voice_transcribe` | yes | no: ML Kit has no translator for the web, and nothing writes speech down on iOS |
| Over a chat video (CC) | `local_video_captions` | yes | no |
| Dictated into a message: speak Hindi, and English is written | `local_dictation` | yes | no |

Three ways to read, one choice for the device (Settings > Data usage > Speech to text, or under any transcript):

| | `isTranslationEnabled` | `showSourceText` | Shows |
|---|---|---|---|
| **Transcript** (at first) | no | | what was said |
| **Both** | yes | yes | each sentence at once, and its translation under it |
| **Translation** | yes | no | the translation; what was said only where there is none |

What is dictated has a choice of its own, off or into one language: who reads Hindi speaks it too, and wants another language to come
out. It is made in the pill over the field or in the same settings. In that pill stands what is still said; a finished sentence goes
into the field translated, where the cursor is then.

59 languages to read in. Eight that can be written down cannot be translated: Malayalam, Punjabi, Odia, Assamese, Cantonese, Lao,
Azerbaijani and Amharic. The app names the language and keeps the transcript.

## Decisions

- **The words stay on the device; Google is told about the use.** ML Kit translates here, but sends Google usage data: the two
  languages, how long the texts are, how well it worked, the phone model and an ID of the installation
  ([its list](https://developers.google.com/ml-kit/android-data-disclosure)). There is no documented way to turn that off. So
  translation is never on before the person read this and chose it (`TranslationSettings.noticeAccepted`), also in encrypted
  chats. This is the one exception to the rule of the speech features that not even the language leaves the device.
- **Nothing runs for who does not want it.** In the mode Transcript the app makes no call to ML Kit. Its library still starts with
  the app on Android, like every ML Kit library: the plugin needs that. And it makes the download 7 MB larger for everybody, a third
  more than without it.
- **Only finished sentences are translated.** What may still change shows, and waits.
- **Dictation: only messages.** Once sent, the reader sees the text without Google's badge. In a private message it is the person's own
  text, which they saw and could change before. A post, a reply or an article is read by many, and has a page on the web, where Google
  asks for more. A guard keeps `translates: true` to the field of a message.
- **Nothing that was dictated is lost, and nothing goes in untranslated by itself.** Sentences go in as they were said. One that fails
  holds back those after it, with "Try again" and "Insert as said". Sending or clearing the field ends it, and drops what is left.
- **The microphone never goes on by itself.** A missing model is asked for before it is on, and after the download it takes a tap.
- **A person decides about every download.** A model is about 30 MB. ML Kit would get a missing one by itself, without a word, so
  the app looks first (`TranslationService.missing`) and opens no translator before both are here.
- **Translated once.** The translation is kept in the vault with the transcript, for the last three languages. It goes when the
  message goes, and when the message is written down again.
- **Google's badge stands beside every translation,** unchanged: its
  [rules](https://docs.cloud.google.com/translate/attribution) ask for the picture, not for words. They also ask for "Translate with
  Google" on the button, and for the disclaimer (Settings > Data usage > Speech to text > Licences).

## How it works

```
 TinyASR --> SpeechFlow --> Stream<SpeechSegment> --+--> SpeechPipeline.value --> bubble / captions
             (makes them)   (id, never changes)     |          ^
                                                    |          | the same id, with translatedText
                                                    +--> final ones --> kept? --> TranslationService --> ML Kit
```

| Path | What is there |
|---|---|
| `app/lib/core/speech/speech_segment.dart`, `speech_segments.dart` | A sentence of speech, and where speech is cut into them |
| `app/lib/core/speech/speech_source.dart` | What a recording and a person at the microphone have in common: they say segments |
| `app/lib/core/translation/speech_pipeline.dart` | Listens to one of them, and brings text and translation together |
| `app/lib/core/translation/translated_dictation.dart` | The other speaker: the microphone in, finished sentences into a field |
| `app/lib/core/translation/translation_service.dart` | One text at a time, one translator open, the models |
| `app/lib/core/translation/translation_settings.dart`, `translation_languages.dart` | The choice of the person; the languages |
| `app/lib/core/translation/translation_engine_io.dart` | The only file that knows ML Kit |
| `app/lib/shared/widgets/speech/` | `SpeechPipelineHost`, `TranslatedSegments` and `DictationPill` with the badge, the sheets, every text (`translation_copy.dart`) |

**The translator is closed** at once when translation is turned off, when the last text that could be translated leaves the screen,
when the vault closes and before a model is deleted; when the pair of languages changes; and after two minutes without work.

## Extend it

- **A new place:** wrap it in a `SpeechPipelineHost` with its `SpeechFlow` and a `TranslationCache`. Draw the translation with
  `TranslatedSegments` or `TranslatedLine`: a guard allows no other file to read it, so that none shows without the badge.
- **Another engine:** implement `TranslationEngine`. Without ML Kit, the notice, the badge and the disclaimer go as well.
- **More is told to Google** (a new ML Kit): change `TranslationCopy.told` and the privacy policy, and raise `kTranslationNotice`.
  Translation is then off until the person read the new text.

## Watch out

- A plugin's translator that was closed must not be used again. It would open once more, and nobody would close it.
- ML Kit does not say how far a download is, and cannot stop one. Without a connection it waits and says nothing; the app gives up
  after ten minutes.
- The plugin waits for Wi-Fi unless told otherwise. The app tells it otherwise, because the person just said yes to the size.
- English is a part of ML Kit: it counts as downloaded, and cannot be deleted.
- A sentence without a full stop is over when the engine hears the end of speech (1.6 seconds of silence) and 0.6 seconds later still
  has no open word. Nothing goes into the field within 0.7 seconds of a keystroke.
- Never log, report or name in an error what was translated, or from and into which language.

## Known limits

- Everything goes through English, so Hindi into Tamil is worse than Hindi into English. Google calls it a translator for "casual and
  simple translations".
- Chinese is one language for ML Kit. In which script it writes has to be looked at on a phone.
- A search finds what was said, not its translation.
- iOS builds link ML Kit too, through the plugin's Swift package, and never use it.
