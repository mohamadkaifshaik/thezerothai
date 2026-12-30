# Promotion scripts

Fail-closed scripts that decide whether a Cloud Run revision may take traffic, and that move it. The validators read JSON
that a caller fetched with gcloud, so their logic is testable with no credentials.

**Layout.** Entrypoints and shared code stay at this level (`promote-dev.sh`, `prod-canary.sh`, `resolve-rollback.sh`, `validate-revision.sh`,
`wait-firestore-indexes.sh`, `deploy-media-screen.sh`, `prod-rollback.sh`, `rollback-floors.sh`, `lib.sh`, `flag-ceiling.json`). `checks/` holds the `check-*.sh` gates, `smoke/` the `*-smoke.sh` scripts,
`billing/` the billing-config scripts, `test/` the fixture tests. Script names below are given without their folder.

## Where each script runs

| Workflow | Scripts, in order |
|---|---|
| `ci.yml`, job `promotion-scripts` | the fixture tests, `check-field-overrides.sh`, `check-flag-registry.sh`, `check-until-dates.sh` |
| `deploy-dev.yml` | `check-field-overrides.sh`, `check-ttl-before-flag.sh`, `check-stale-commit.sh`, `wait-firestore-indexes.sh`, `deploy-media-screen.sh`, `promote-dev.sh` (and again with `RECOVER=true`), `deploy-media-screen.sh rollback` when that failed, `hosting-smoke.sh` |
| `release-prod.yml` | `check-release-commit.sh`, `check-field-overrides.sh`, `billing-config.sh`, `check-mobile-origin.sh`, `validate-revision.sh`; `mobile-billing-defines.sh` in the mobile builds; `check-ios-crypto.sh` before the iOS build |
| `promote-prod.yml` | `check-release-commit.sh`, `check-field-overrides.sh`, `check-ttl-before-flag.sh`, `check-candidate-image.sh`, `validate-revision.sh`, `wait-firestore-indexes.sh`, `prod-canary.sh`, `prod-rollback.sh`; at stage 10 also `deploy-media-screen.sh`, at stage 100 also `check-recaptcha-site-key.sh` and `hosting-smoke.sh` |
| By hand | `prod-smoke.sh` |

`promote-dev.sh` runs `validate-revision.sh`, `check-traffic.sh`, `resolve-rollback.sh`, `authenticated-smoke.sh` and
`bookmarks-smoke.sh` itself.

## The validators

| Script | Input | Fails when |
|---|---|---|
| `validate-revision.sh <revision.json> <ceiling> <env>` | `gcloud run revisions describe --format=json` | unknown `FEATURE_*` name, `FEATURE_*` from `valueFrom`, duplicate var, bad mode/percent, effective mode above the ceiling, allowlist or percent above the ceiling, minScale differs, maxScale is not an integer in 1..ceiling (0 means unlimited), a flag stage breaks an E2EE coupling (section 2b: `DM_SHARE_CHECK` covers `E2EE_DM` and `E2EE_REQUIRED`; `E2EE_REQUIRED`, `DEVICE_SIGN_OUT` and `MESSAGING` cover `E2EE_CLAIM`; `E2EE_REQUIRED` covers `MESSAGING`, which in dev is only a `WARN` and does not fail; `DEVICE_HOLD` covers `E2EE_DM`, only a `WARN` everywhere) |
| `check-traffic.sh <service.json> <ceiling> <env> serving` | `gcloud run services describe --format=json` | not exactly one named revision at 100%, `latestRevision` routing, any other revision with a percent, tag outside the allow-list |
| `check-traffic.sh ... staged <candidate> <serving>` | same | serving revision differs from the expected one, or the candidate lacks the 0% `candidate` tag |
| `resolve-rollback.sh <service> <last-good-rev.json> <images.json> <ceiling> <env>` | + `gcloud artifacts docker images list --format=json` | no `last-good` tag, wrong revision JSON, image not pinned by digest, digest gone from Artifact Registry, a `rollback_floors` flag (see below) not `off` on the target, or whose floor is `sticky` in any mode, with an image that has no 40-hex commit tag or any commit tag not at or after the floor commit (the floor is inclusive: an image built from the floor commit itself passes; a tag missing from the repo refuses), `rollback_floors` present but not an object, an underscore key other than a string `_comment`, a malformed floor entry, or the target fails `validate-revision.sh` |
| `check-flag-registry.sh <config.go> <ceiling> [main.tf...]` | repo files | ceiling flag set differs from `flags.LoadSpec` names, a code default differs from `unset_default`, Terraform mentions an unknown `FEATURE_*` name, `rollback_floors` is present but not an object (`false` and `null` included; only a missing key means no floors), an underscore key other than a string `_comment`, a `rollback_floors` entry is malformed (not an object, unregistered flag name, `commit` not 40-hex, `sticky` not a JSON boolean) |

`flag-ceiling.json` holds names, modes and **counts** only. Allowlist uids are never stored, printed or logged: the
scripts print flag names and entry counts, and `test/run.sh` fails if any fixture uid appears in stdout/stderr.

## Design decisions
- **In dev the rollback target is the `last-good` tag only**, never "previous revision by number" (a Terraform-made
  revision was never smoke-tested). It goes through the same validator as a candidate. Prod does not use the tag: see
  "prod-canary.sh" below.
- **An unset `FEATURE_<N>` is evaluated as its code default, not assumed off.** `GRAPH` and `POSTS` default to **on** in dev
  (`graphDefaultMode`, `config.go`); everything else defaults to off. `unset_default` records this and
  `check-flag-registry.sh` re-derives it from `config.go`, so a changed default fails CI.
- Cloud Run omits `value` for empty strings (seen on the real dev revision), so "plain value" means "no
  `valueFrom`/`valueSource`", not "has `value`".
- **Rollback floors (W3-42, W3-36 M-1(b)).** `flag-ceiling.json` `rollback_floors.<FLAG>.commit` is the oldest `main` commit whose
  image may be restored while that flag is not `off` on the rollback target (unset counts as the code default). There are seven:
  `PRIVATE_ACCOUNTS`, at e94014c6 (#418; first set to 061395a0, #395), `LOCATION`, at 18e514af (#956), `E2EE_DM`, at
  011e8d83 (#1089), `DEVICE_HOLD`, at 370d1486 (#1314), `DEVICE_SIGN_OUT`, at fc17df3f (#1097), `GROUPS`, at 4f329b53 (#1460), and `REPLY_AUDIENCE`, at e2ddd81a (#248). The check is `rollback-floors.sh`, shared with `prod-rollback.sh`. `resolve-rollback.sh` takes the image's commit from its
  40-hex Artifact Registry tag (`IMAGE_TAG` = `github.sha` in `deploy-dev.yml`; in prod from `vX.Y.Z-<sha>`, `release-prod.yml`) and runs
  `git merge-base --is-ancestor <floor> <commit>` in `ROLLBACK_REPO` (default: this repo). Fails closed on no commit tag, a malformed floor, a floor
  or commit missing from the checkout. **The checkout needs full history**: `deploy-dev.yml` and `promote-prod.yml` set `fetch-depth: 0` on their checkouts. In a shallow clone the floor is
  absent and the script refuses. `promote-dev.sh` runs the same check in its step 5/8 preflight, before any tag or traffic
  change. Raise a floor only to a commit already on `last-good` wherever the flag is not `off`.
- **Sticky rollback floors (E2EE Plan 6 Task 7.A, fact F15).** A floor may carry `"sticky": true`. A sticky floor applies
  whatever the flag's mode is on the rollback target, `off` and unset included: it is for a flag whose data outlives the
  flag (an encrypted conversation, a removed-device mark, a session cut), where an older image would mishandle what is
  already stored even with the flag off. Without `sticky`, or with `"sticky": false`, a floor behaves as described above.
  Anything else (`"true"`, `1`, `null`, an array, a floor entry that is not an object) is malformed and
  `resolve-rollback.sh` refuses in every mode; `check-flag-registry.sh` refuses the same shapes in CI (and a floor whose
  name is not a registered flag, or whose `commit` is not 40-hex), so a typo is caught in the PR and not at the next
  rollback. Two consequences of marking a floor sticky: (1) every rollback target in that env must carry a 40-hex commit
  tag at or after the floor even where the flag is `off`, so mark a floor sticky only once `last-good` is at or after it
  in every env that runs `resolve-rollback.sh`; (2) turning the flag off no longer makes a rollback pass, the way out is a
  roll-forward fix. `sticky` is accepted on any floor; which floors carry it is a reviewed change to `flag-ceiling.json`.
  **No committed floor is sticky yet**, and `E2EE_REQUIRED` and `MESSAGING` have no floor. Marking floors sticky is an owner
  PR (`flag-ceiling.json` is a code-owned gate file), and only once `last-good` is at or after each floor in every env.
  Tests: `test/rollback-floors-test.sh` (run by `test/run.sh`); `test/run.sh` and `test/promote-test.sh` use the committed
  ceiling without its `rollback_floors`, because their fixture images carry no commit tag and a sticky floor would refuse them.
- jq output is passed through `tr -d '\r'` (the Windows jq build can emit CRLF); `.gitattributes` forces LF here.

## Run
`bash scripts/ci/run-fixture-tests.sh` runs every suite side by side, as CI does; `bash scripts/promotion/test/run.sh` runs the
validators' suite alone. They need no network and no credentials, print their result at the end, and take minutes: each
case starts new processes. CI job `promotion-scripts` also runs shellcheck 0.10.0 (`-S warning`: the info-level SC2016 fires on every jq
`$var`), actionlint 1.7.7 and the registry check. shellcheck is not installed on the founder's machine: CI is the only
shellcheck gate.

**Fail-open paths that are closed on purpose, each with a fixture:** an unknown mode in the ceiling, a `LoadSpec` line the
registry parser cannot read, a stale service status (`observedGeneration == generation` and `Ready=True` are required), an
images list from another repository, and `last-good` being the revision already serving.
**Known limits:** only `containers[0]` is inspected (the service has one container); shellcheck's sha256 is
trust-on-first-use; field names of live gcloud JSON were checked against the dev service and revision, not against every gcloud version.

## Scaling ceiling
`max_instances` is a cost cap, so it is checked as `1 <= maxScale <= ceiling`, not equality. The ceiling is per env in
`flag-ceiling.json`: dev `max_instances` 3, prod 6 (matching `envs/dev/main.tf` `max_instance_count = 3` and the module default
of 6). Changing either ceiling is a reviewed PR.

## promote-dev.sh (deploy-dev.yml)
`deploy-dev.yml` runs it on every push to `main`. It promotes only when the repository variable `DEV_PROMOTE` is exactly
`true` (a manual run: when its `promote` input is on), and is a dry run otherwise.

Orchestrates one dev promotion from validated pieces: validate serving state and that the previous image still exists in Artifact
Registry, deploy a 0% `candidate`, validate it (traffic shape, flag and scaling ceiling, image digest), smoke it (`/health` 200 and an
unauthenticated `GetMe` refused with 401, both checked live on dev 2026-10-19), check Firestore indexes are READY, then either stop
(`DRY_RUN=true`: candidate tag removed, traffic untouched, no `last-good` change) or **prove the rollback target is usable on a
simulated copy of the state before touching any tag**, tag the previously serving revision/image `last-good`, promote, re-assert state
(repairing a lost `last-good` tag once), soak without retries, and roll back to `last-good` only.

**Rollback coverage.** Failures the script itself sees (errors, a failed check or smoke) roll back from an EXIT trap armed just before
traffic moves. A **cancellation or job timeout is different**: the Actions runner signals only the step's own shell, so a trap inside
the script cannot be relied on. The script therefore writes a marker file (`PROMOTE_MARKER`) *before* traffic moves and deletes it only
after final verification; the workflow runs `RECOVER=true bash promote-dev.sh` in an `if: always()` step after the promote step, which
rolls back when the marker still exists and does nothing otherwise. The promote step has its own timeout shorter than the job's so this
step is never cut off. The rollback always re-issues the (idempotent) `update-traffic` and re-checks, because a status read right
after a failed `update-traffic` can be stale. Verified only against the fake gcloud (including a SIGKILL of the script followed by the
recover step); the real runner's cancellation sequence (SIGINT, then SIGTERM about 7.5 s later, then SIGKILL) is from memory.
A failure before traffic moves removes the leftover `candidate` tag. `test/promote-test.sh` runs everything against a stateful fake
gcloud/curl (155 checks); sabotaged copies (rollback removed, candidate ceiling check removed, rollback trap not armed) were confirmed
to fail the suite.

**Not verified against real gcloud:** whether `update-traffic` keeps tags (re-asserted). `tags add` moves an existing tag (Artifact
Registry docs) and the CI identity cannot delete tags, so there is no delete fallback. Known limits: a dry run leaves the service
template pointing at the unpromoted image (Terraform ignores `image`; a later Terraform apply makes a 0% revision from it); the soak
checks `/health` and the 401 probe only, not Cloud Logging 5xx rates; the `serving` tag (KEEP policy from #174) is moved to the new image after each verified promotion (a failure only warns), and a
promote run re-tags a serving image that lost it before deploying; dry runs never touch it.

## prod-canary.sh (promote-prod.yml)
Guards the two manual traffic shifts to prod. Each subcommand refuses a service status that is stale or not Ready and runs
`authenticated-smoke.sh` against the `candidate` URL.

| Subcommand | When | What it does |
|---|---|---|
| `capture` | stage 10, before the shift | Records the one other revision that serves traffic as the rollback **baseline** |
| `record` | stage 10, after the shift | Requires a split of exactly 10% candidate and 90% baseline, then stamps the time. The file becomes the run's `prod-canary` artifact |
| `verify` | stage 100, before the shift | Requires that artifact (the stage-10 run id is an input) for the same revision, image, commit and tag, between 15 minutes and 24 hours old, and the same split (or all traffic on the candidate, when stage 100 is run again) |
| `confirm` | stage 100, after the shift | Requires all traffic on the candidate, `/health` and a signed-in read on the service's own URL |

## prod-rollback.sh (promote-prod.yml)
Both stages run `arm` just before the traffic moves, `disarm` once `prod-canary.sh` has verified it, and `recover` in an
`if: always()` step. A failure, a cancel or a timeout between the two sends all traffic back to the baseline. Every step in between
has its own timeout, so the job's never cuts off the recover step.

`arm` checks that the baseline's image still exists and that no rollback floor refuses it. In prod a floor also applies when its
flag is off on the baseline but on in the new revision, because people have used it by then. At stage 10 a refusal is a warning:
the baseline still serves 90%. At stage 100 it stops the promotion before any traffic moves, unless the run was started with
`allow_no_rollback`; then a failure is reported for a fix forward and never rolled back.

Not rolled back: Firestore rules and indexes (deployed before stage 10) and Hosting. When only the Hosting deploy fails, the API is
already verified and stays; start stage 100 again.

## deploy-media-screen.sh
Runs before the API moves: a new API may send media-screen a request the old one cannot serve. So **a new media-screen must accept the
request of the API that serves today**. The new revision starts without traffic and gets it once it is Ready, which its startup
probe allows only after ffmpeg is compiled. `rollback` returns to the previous revision when the API's own shift fails in the
same run (dev, and prod stage 10). There is no request smoke: only the API's service account may call the service.

## check-release-commit.sh (release-prod, promote-prod)
Refuses a commit that is not on `main` or has no green `ci.yml` run started by hand on exactly that commit. A pull request's run does
not count: `main` squash-merges, so it tested another commit, and it skips the job groups the change does not need.

## check-field-overrides.sh (CI gate)
`firebase deploy --only firestore:indexes` (used by the deploy, release and promote workflows) also applies `fieldOverrides`: single-field index
exemptions. Composite indexes are additive, but a new or changed override can remove single-field indexing and break queries the serving
backend or the rollback target still needs. `firebase/field-overrides.ack` holds the sha256 of the canonicalised overrides (sorted,
key-ordered); CI fails when `firebase/firestore.indexes.json` overrides stop matching it, so any such change must come with a visible,
deliberate edit of the ack file in a reviewed PR. Adding or changing composite `indexes` needs no ack. This is a review gate, not a
proof of safety: it cannot tell whether a given exemption is safe.

## check-stale-commit.sh (deploy-dev, promote mode)
`check-stale-commit.sh <run-sha> <main-head-sha> [compare.json]` is deploy-dev.yml's "Refuse to promote a stale commit" step. A run whose
commit is main's head promotes. A run that main has moved past refuses, because the newer push starts its own run, **unless** every path
changed since (the net `compare/<run-sha>...<head>` diff, renames' old paths included) matches the workflow's `paths-ignore` list: such a
push starts no run, so refusing would leave dev a commit behind with nothing coming (2026-11-01: run 517 for #609 refused after the
docs-only #610 merged, and dev stayed on #608 until a manual dispatch). It fails closed when head is not strictly ahead (`diverged`,
`behind`), the compare data is missing or unreadable, or the API lists 300 files or more (its cap). `PATTERNS` in the script must equal
`on.push.paths-ignore`; `test/run.sh` compares them and covers each case above.

## features-smoke.sh (promote-dev, prod stage 10)
`features-smoke.sh <base_url>` runs once on the 0% candidate, after the authenticated smoke: the timeline, notifications, messages, billing,
a signed upload address, and a post that is scheduled for a month later and cancelled at once. Nobody but the smoke account sees any of it. A
feature that is off passes as "off". If the smoke account itself may not post (email not verified, restricted, over a limit) that step is a
warning, and so is a post refused because scheduling needs Plus, unless billing says the account has Plus. To check the post on dev too, list
the smoke account's uid in `billing_dev_plus_uids`. Try the prod account before a release: `prod-smoke.sh <base_url> 1 features`.

## Rules: no rollback, but a check
Clients never read or write Firestore or Storage, and the API's identity is not subject to rules, so a rules deploy cannot break a release and
has nothing to roll back. What it could do is open the data: `check-rules-closed.sh` refuses any rule but `if false` before each deploy.
`firebase/storage.rules` is not deployed, because no bucket is linked to Firebase Storage and the deploy would fail.
`storage-closed-smoke.sh <project>` checks from outside that this is still so and that no bucket can be listed.

## authenticated-smoke.sh and prod-smoke.sh
`authenticated-smoke.sh <base_url>` signs in as a smoke account and calls GetMe (unauthenticated: must be 401; authenticated: 200 with a
handle) and GetProfile, printing only step names, HTTP codes and the handle, and ending with `authenticated smoke: PASS` or
`authenticated smoke: FAIL at <step>`. `prod-smoke.sh` is the founder's terminal wrapper for prod (credentials from
`~/.dzeroth-smoke/prod.env`). The web API key is referrer-restricted, so sign-in sends `Referer: $SMOKE_REFERER` (`prod-smoke.sh` defaults it to `https://dzeroth.com/`). The header of `authenticated-smoke.sh` says why it exists and how to run it.
**In deploy-dev:** `promote-dev.sh` runs `authenticated-smoke.sh` (then the dev-only `bookmarks-smoke.sh`, below) as step `4b/8` against the 0% candidate (dev smoke account A, secrets `SMOKE_A_EMAIL`/`SMOKE_A_PASSWORD` passed as `SMOKE_EMAIL`/`SMOKE_PASSWORD` to that one workflow step), once, before any traffic moves, never in the soak. Missing secrets: a dry run skips it with a notice; promote mode fails closed. `FIREBASE_API_KEY` comes from `app/lib/firebase_options.dart` (`firebase_web_api_key` in `lib.sh`, shared with `prod-smoke.sh`), `SMOKE_REFERER` defaults to `https://dzeroth-dev.web.app/`.
Tests: `test/smoke-test.sh` (run by `test/run.sh`, so by the required CI check), against a fake curl in `test/fakebin-smoke/`.
**Dev-only bookmarks smoke (W2-16).** `bookmarks-smoke.sh <base_url>` has the same env contract (`SMOKE_EMAIL`, `SMOKE_PASSWORD`, `FIREBASE_API_KEY`, optional `SMOKE_REFERER`) and exit codes (0 pass, 1 failure, 2 usage). It is a separate script because `prod-smoke.sh` execs `authenticated-smoke.sh` and that script stays read-only. It is strict and fail-closed, as smoke account A: sign-in, `ListBookmarks` must be 200 with 0 rows, and `AddBookmark` (a fixed dummy post id) must be either 404 `not_found` (the flag is on for the account, as in dev today) or 400 `failed_precondition` with the `ErrorDetail` reason `FEATURE_DISABLED` and `feature=bookmarks` (the account is outside the allowlist; read from the `debug` field connect-go adds to JSON error details). Three calls, never a write; any other answer fails. It prints only step names, HTTP codes, the Connect code, the reason and feature (fixed alphabets) and a row count, ending with `bookmarks smoke: PASS` or `bookmarks smoke: FAIL at <step>` (`sign-in`, `list-bookmarks`, `add-bookmark`). `promote-dev.sh` runs it right after `authenticated-smoke.sh` (same candidate URL) and a failure fails the promotion the same way; without the smoke secrets a dry run skips both with a notice and promote mode fails closed. Turning the dev flag globally off fails it, so that needs the script and its test updated in the same PR. Tests: `test/bookmarks-smoke-test.sh` (run by `test/run.sh`) and the (g) block of `test/promote-test.sh`.

## check-until-dates.sh (CI gate, ADR-0022)
Usage: `check-until-dates.sh [dir]` (default `infra/terraform`). Fails when a time-boxed marker `until:` followed directly by a YYYY-MM-DD date, in a `*.tf` or `*.tfvars.example` file under the directory, is earlier than today (UTC), or is not a real calendar date. `until:` followed by a space is prose and is ignored. Today comes from `UNTIL_TODAY` (YYYY-MM-DD) when set, else `date -u`; the fixture tests set it. Wired in `ci.yml` (job `promotion-scripts`) after the flag registry check; like the other promotion gates, it is not part of `make ci`. Red from the day after a date: revert the credit-mode line (or renew it by a new ADR decision); do not delete the step.

## smoke-lib.sh (the smokes' shared sign-in)
`authenticated-smoke.sh` and `bookmarks-smoke.sh` source it. With `SMOKE_APP_CHECK_DEBUG_TOKEN` set they first exchange that debug
token for an App Check token and send it on every call, sign-in included; a refused debug token fails the smoke. Without it they
print `App Check: not sent`, and a project that enforces App Check refuses them. Set-up and rotation:
`docs/runbooks/auth-production-signoff.md`, section 3.

## hosting-smoke.sh (deploy-dev, promote-prod)
`hosting-smoke.sh <origin> [<web-out-dir>]` reads the site as a browser would, after the Hosting deploy: the landing page and an app route
with their security header, the exact build that was deployed, the encryption wasm, the rewrites to the API and the app-link file. It is
read only. Hosting has no automatic rollback; the workflow's message says how to go back.

## billing-config.sh as a kill switch
`BILLING_CONFIG_ENABLED=false` removes every billing setting from the next candidate. Leaving the variable unset changes nothing. Terraform
carries through what the service has (`preserve_deployed_billing_env`), so it does not bring them back.
