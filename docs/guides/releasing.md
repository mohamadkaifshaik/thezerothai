# Releasing

How a change reaches dev and prod, what each workflow does, and what a person has to do by hand.
For the scripts behind it, read [scripts/promotion/README.md](../../scripts/promotion/README.md); for the record each release
needs, [releases/README.md](../../releases/README.md).

## How a change ships

1. Branch (`feat|fix|chore|docs|test/<slug>`), conventional-commit title, one concern per PR, squash-merge.
2. A pull request runs `.github/workflows/ci.yml`. A `changes` job (`scripts/ci/changed-groups.sh`) decides which job
   groups run from the changed paths, and any shared or unknown path turns every group on. Required checks are
   "make ci", "make test-int", "promotion scripts" and, for `infra/terraform/**`, the Terraform lint and plan. The two
   summary jobs fail on any unexpected skip or failure, so a skipped group is not silently green.
   The groups also cover the Rust core, the browser tests of the encryption, a debug Android build and an encrypted
   messaging smoke test against the real API on the emulators.
3. The slow suites are sharded: Flutter tests (6 shards), Go unit tests (3) and Go integration tests (6). Shards are packed
   by `scripts/ci/shard.sh` from the timing files in `scripts/ci/timings/`; refresh them with
   `scripts/ci/refresh-timings.sh` (modes `flutter`, `go-names`, `go-packages`, `go-costs`), whose header explains how to get
   the logs. Integration shard time is dominated by `internal/apiserver`.
4. Merge to `main` runs `deploy-dev.yml`: build, validate the Cloud Run revision with the promotion scripts, smoke test,
   promote and soak, with automatic rollback. It is a dry run unless the repository variable `DEV_PROMOTE` is `true`.
5. Production: merge `releases/vX.Y.Z-readiness.md` with a line that is exactly `VERDICT: GO`, run `ci.yml` by hand on that
   commit of `main` and wait until it is green (both prod workflows refuse a commit without it), push tag `vX.Y.Z`
   (`release-prod.yml` stages a zero-traffic candidate and builds the mobile artifacts), then a human runs
   `promote-prod.yml` at stage 10 and, 15 minutes to 24 hours later, at stage 100 with the stage-10 run id. Only stage 100
   deploys prod Hosting. The rollback target is the revision that stage 10 recorded as its baseline; a stage that fails,
   is cancelled or times out before its new traffic is verified returns to it by itself. Stage 100 stops first when a
   rollback floor forbids that return (`allow_no_rollback` goes on without one). (In dev it is only ever the `last-good` tag.)
6. Infrastructure is Terraform in `infra/terraform/envs/{dev,prod}` over shared `modules/`. CI only plans; a human applies.

| Workflow | Trigger | Purpose |
|---|---|---|
| `ci.yml` | pull request, manual (`verbose_test_int`) | all checks; never deploys |
| `deploy-dev.yml` | push to `main`, manual | dev build, validate, promote or dry run, then rules and Hosting |
| `release-prod.yml` | tag `v*`, manual on a tag | zero-traffic prod candidate and the signed Android bundle. The iOS job refuses to build while the app has no encryption engine on iOS and prod may require encryption |
| `promote-prod.yml` | manual only | human-approved traffic shift (stage 10, then 100) |
| `terraform.yml` | PRs touching `infra/terraform/**` | fmt, tflint, checkov, validate, read-only plan; never applies |
| `security.yml` | pull request, push to `main`, weekly, manual | CodeQL (Go, JavaScript, Rust, workflows), gitleaks (committed secrets) and zizmor (workflow mistakes). CodeQL findings are in the Security tab |
| `rust-policy.yml` | weekly, manual | advisory policy and `cargo deny` for `crypto/` and `app/rust` |
| `nightly.yml` | every night, manual | Creator Studio journey, repeated tests that catch flakiness, post video on an Android emulator, media coverage report |
| `bench.yml` | manual only | the Go benchmarks twice on one runner, compared with benchstat |

`scripts/` holds: `ci/` (change detection, sharding, coverage gates), `promotion/` (fail-closed validators for flags,
traffic, rollback and Firestore indexes, plus the dev and prod orchestration), `crypto/` (builds the MLS wasm and checks
the Rust advisory policy), `csp/` (checks the Content-Security-Policy hashes in `firebase.json`), `auth/` (Firebase Auth
settings that Terraform cannot manage), dev helpers (`dev.sh`, `e2ee-smoke.sh`, `with-private-tmp.sh`), cost reports
(`cost-*.sh`), message benchmarks (`bench-messages*.sh`) and `prepare-web-landing.sh`, which puts the landing page at `/`
of the built web app.

## Release checklist

1. Merge to `main`: CI runs and `deploy-dev.yml` deploys to dev (or performs a dry run, see above).
2. Add `releases/vX.Y.Z-readiness.md` containing the line `VERDICT: GO` (see [releases/README.md](../../releases/README.md)).
3. Run the `CI` workflow by hand on that commit of `main` and wait until it is green. CI does not run on `main` by itself, and the release workflows refuse a commit without this run.
4. Tag `vX.Y.Z` to stage a zero-traffic production candidate. Mobile builds require `PROD_API_BASE_URL` to match that service's canonical URL. Both use version `X.Y.Z` and the release workflow run number as their build number. The Android job verifies the bundle's version before the production signing job signs and verifies it. The iOS job stops while the app has no encryption engine on iOS and prod may require encryption; otherwise it produces an unsigned app for signing. See the [release workflow](../../.github/workflows/release-prod.yml).
5. A human runs the `promote-prod` workflow to move traffic, first at stage 10 and later at stage 100. The promotion
   scripts in `scripts/promotion/` validate flags, traffic shape and the rollback target, and fail closed.

Infrastructure changes go through `infra/terraform/`: plans run in CI and are applied by a human.

## When something goes wrong

| Situation | Go to |
|---|---|
| The API is down, slow or answering errors | [api-outage.md](../runbooks/api-outage.md) |
| A flood of requests, or a budget alert | [abuse-spike.md](../runbooks/abuse-spike.md) |
| A prod stage failed or has to be undone | [prod-rollback.sh](../../scripts/promotion/README.md#prod-rollbacksh-promote-prodyml) in the promotion README |
| Data was lost or damaged | [firestore-restore.md](../runbooks/firestore-restore.md) |
| A secret leaked | [secret-rotation.md](../runbooks/secret-rotation.md) |
| Everything else | the index in [docs/README.md](../README.md#runbooks) |
