# Performance baselines (audit Milestone 2)

The whole-repo bug and performance audit (2026-12-20) follows fast-anything's method: profile first, change one hot spot at a
time, prove the change against the old behaviour, and claim a gain only when it beats the noise of an A/A run. This file says
how to take each baseline, and records the ones taken.

## Go benchmarks

| Benchmark | Package | What it stands for |
|---|---|---|
| `MergeHome2k`, `MergeHome5k`, `MarkRefills5k`, `TimelineMerge` | `internal/timeline` | Home merge (see `timeline-merge-perf-2026-12-20.md`) |
| `LRUHomeLookups2kGet`, `…GetMany` | `pkg/platform/cache` | per-author cache lookups on Home |
| `MediaDeliveryCold100` | `internal/apiserver` | signing 100 media references on a new instance (fake 2 ms signBlob), audit P2 |
| `MediaDeliveryWarm100` | `internal/apiserver` | the clone and reflection walks of a response once every URL is cached, audit P7 |
| `RenderPostCard` | `internal/webpreview` | one Open Graph card, the only pure CPU-bound function per request, audit P8 |
| `NilPlanResponse`, `TimelinePage50`, `Interceptor…`, `PublicID…` | `pkg/platform/publicid`, `internal/apiserver` | public id translation |

Locally, from the repo root:

```sh
make bench BENCH_OUT=old.txt                   # main (BENCH_OUT is relative to backend/)
make bench BENCH_OUT=old2.txt                  # main again: the A/A noise floor
make bench BENCH_OUT=new.txt                   # the change
cd backend && go run golang.org/x/perf/cmd/benchstat@v0.0.0-20261209194708-331cfee220ce old.txt old2.txt new.txt
```

On GitHub: run the **Bench** workflow (Actions, workflow_dispatch) on a branch. It runs every benchmark twice on one runner,
writes the A/A benchstat to the run summary and keeps both runs as an artifact. Compare runs from the same kind of machine only.

## Profiles

A CPU profile of the API under load, built with the `pprof` tag (never in release images; it refuses to start outside ENV=local):

```sh
make emulators   # in one terminal
cd backend && ENV=local PPROF_ADDR=localhost:6060 FIREBASE_PROJECT_ID=demo-dzeroth-local \
  FIRESTORE_EMULATOR_HOST=localhost:8080 FIREBASE_AUTH_EMULATOR_HOST=localhost:9099 PUBSUB_EMULATOR_HOST=localhost:8085 \
  PORT=8081 go run -tags=pprof ./cmd/api
make loadtest SCENARIO=timeline_read   # another terminal; see loadtest/README.md for the rate-limit settings
go tool pprof -http=: 'http://localhost:6060/debug/pprof/profile?seconds=30'
```

Only a function at the top of such a profile is worth optimizing, and only a pure, deterministic, plain-data one (today only
`webpreview.Render*Card`) would be a fast-anything Rust port candidate.

## End to end and cost

- **k6 against the emulators:** `make loadtest SCENARIO=<name>`, then `node loadtest/analyzers/analyze_logs.js api.log <RPC>` for
  server-side latency and Firestore reads per RPC. Run main twice for the noise.
- **Live cost:** `make cost PROJECT_ID=<project>` prints the last 24 h of Firestore reads, writes and deletes and the month's
  Vision units. Take one before a cost milestone ships and one a day after.

## App

- Startup: `flutter run --profile --trace-startup` (writes `build/start_up_info.json`; the `startup.shell` and
  `startup.usableRoute` timeline marks are in `main.dart`).
- Frames and image memory: DevTools Performance and Memory in a profile build while scrolling Home.
- Web size: `flutter build web --release --source-maps --dart2js-option=--dump-info`, then the gzip size of `main.dart.js`.

## Baselines taken

None yet in this file: the audit sandbox could not download Go modules or run Flutter. The first Bench workflow run on main
after this lands is the Go baseline; its artifact name is the commit.
