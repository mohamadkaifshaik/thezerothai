# media

Photos, GIFs and videos: signed upload links, checks on every file, screening, and clean-up. The bytes never pass through the API.

| | |
|---|---|
| Service | `dzeroth.media.v1.MediaService`, specified in [media.proto](../../../proto/dzeroth/media/v1/media.proto) |
| Owns (Firestore) | `media`, `admin/vision-{yyyymm}` |
| Feature flags named here | `media`, `gif`, `content_disclosure` |
| In the app | [media](../../../app/lib/features/media/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/api`, `cmd/media-screen`, `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | `Service`, the purposes a file can have, limits, and the interfaces for storage and screening |
| `server.go`, `service.go`, `observe.go` | Handlers, and creating an upload |
| `finalize.go` | The main path: check size, type and hash, screen, then publish |
| `gifscan.go`, `gifscreen.go`, `webpscan.go`, `metascan.go`, `imagedims.go`, `screencap.go` | Reading files that nobody has checked yet |
| `video.go`, `sheets.go`, `sheets_http.go` | Still frames of a video or GIF, built here or by the `media-screen` service |
| `vision.go`, `vision_budget.go`, `captions.go` | Cloud Vision screening, its usage counter, and speech to text (not asked for by an app with `local_video_captions` on) |
| `attach.go` | What posts and profiles use to attach a finished file |
| `jobs.go`, `retire.go`, `orphan_sweep.go`, `repo_orphan.go`, `repo_count.go` | Deleting files of deleted posts, replaced avatars, and uploads nothing uses |
| `gcs.go`, `repo_firestore.go`, `purge.go` | Cloud Storage, Firestore, erasure |
| `ffmpegdecoder` | A subpackage: FFmpeg in WebAssembly. Only binaries that decode video import it. |

<details><summary>RPCs</summary>

- **MediaService**: CreateUpload, FinalizeUpload, TranscribeVideoAudio

</details>

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## How to extend

- **A new purpose for a file** (as avatars are): add a `Purpose` in `api.go`, its limits in `service.go`, a way to attach it like `attach.go`, and a holder in `orphan_sweep.go`, or the sweep deletes it as unused.
- **A new file type:** a scanner beside `webpscan.go`, called from `finalize.go`. Treat every byte as hostile and bound every loop.

## Watch out

- Nothing becomes readable before it has passed screening. Keep that order in `finalize.go`.
- With `ENV=local` screening allows everything, so a refusal cannot be seen locally.
- This package has its own, higher coverage gate in `make test-int`: it reads untrusted input.
- Some names say "public" (`PublicBaseURL`, `publicObject`). They are older than the private bucket and mean the bucket files are served from.

## See also

- [media-gc-rollout.md](../../../docs/runbooks/media-gc-rollout.md)
- `cmd/media-screen` in [cmd/README.md](../../cmd/README.md)
