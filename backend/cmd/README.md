# Commands

| Command | What it is | Deployed? |
|---|---|---|
| `api` | The API: loads the configuration, calls `apiserver.Build` and serves | Yes, Cloud Run |
| `media-screen` | A private service that takes still frames from videos and GIFs, so FFmpeg stays out of the API | Yes, Cloud Run |
| [opsctl](opsctl/README.md) | The operator's tool: moderation, repairs, one-off jobs | No |
| [seedstudio](seedstudio/README.md) | A dashboard on this machine that creates starter accounts and content | No |
| `seedrankings` | Fills the local emulator with demo rankings. Refuses to run without `FIRESTORE_EMULATOR_HOST`. | No |
| `locationbackfill` | A one-time migration of location labels on profiles. Without `--apply` it only reports. | No |

`main.go` should stay thin. Logic belongs in a module under `internal/`, where it can be tested.

## api

| File | Role |
|---|---|
| `main.go` | Start, serve, shut down |
| `local_ffmpeg.go`, `local_ffmpeg_stub.go` | Whether this build can decode video itself |
| `pprof.go` | The profiler, only with `-tags=pprof` and `ENV=local`. See [debugging.md](../../docs/guides/debugging.md#slow-code). |

`MEDIA_SCREEN_MODE` chooses who decodes video: `local` is this process, `remote` is `media-screen`.

## Add a command

Prefer a new `opsctl` command: it already has the project check, the confirmation for prod and the dry run. Make a separate
program only if it must never be able to reach prod, or must be deployed on its own.
