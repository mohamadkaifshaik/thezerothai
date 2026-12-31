# media

Picking, editing and uploading photos, GIFs and videos. Files are prepared on the device and go straight to storage, not through the API.

| | |
|---|---|
| Backend | [media](../../../../backend/internal/media/README.md) |
| Feature flags named here | `content_disclosure`, `local_video_captions`, `media` |
| Uses features | [posts](../posts/README.md) |
| Used by | [posts](../posts/README.md), [messages](../messages/README.md), [profile](../profile/README.md), [communities](../communities/README.md), [onboarding](../onboarding/README.md), [search](../search/README.md), [articles](../articles/README.md), [settings](../settings/README.md), `lib/app`, `lib/shared` |
| Tests | `app/test/features/media/` |

## Key files

| Path | Role |
|---|---|
| `data/image` | Picking, resizing, the gallery, downloads; one version per platform |
| `data/upload` | `MediaRepository` and `MediaUploader`: reserve, upload in parts, finish |
| `data/video` | Reading and converting video, on Android and on the web |
| `domain` | Edits as data, size rules, the order of processing |
| `domain/speech_captions.dart`, `presentation/widgets/video_editor/speech_captions.dart` | Captions made on the device: words to lines, and the tool that asks for them |
| `presentation/bloc` | `AttachmentsCubit`: the files of one post |
| `presentation/widgets/photo_editor`, `presentation/widgets/video_editor` | The editors, one file per tool |
| `presentation/widgets`, `presentation/*.dart` | The attachment grid, alt text, the entry points of the editors |

<details><summary>RPCs it calls</summary>

- **MediaService**: createUpload, finalizeUpload, transcribeVideoAudio

</details>

## How to extend

- **A new photo tool:** a file such as `crop_mode.dart` in `photo_editor/`, a layer type in `edit_layer.dart`, and its drawing in `layer_painter.dart`. What you see and what is saved use the same painter.
- **A new place that uploads one picture:** use `ImageUploadSlot` (`image_upload_slot.dart`), as avatars do.

## Watch out

- An upload never carries the Firebase token. It uses a plain HTTP client with a signed link.
- A retry must reuse the finished parts, or it spends the daily quota again.
- With `local_video_captions` on, a video goes to `transcribeVideoAudio` only where the device cannot make captions at all: never
  after a failure, nor while that is not known (`SpeechService.available` is null).
- Photos wait until the person taps Post. A video starts earlier, when its editor closes.

The table of what the editor can and cannot do is in [app/README.md](../../../README.md#composer-media-editor).
