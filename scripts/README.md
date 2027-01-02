# Scripts

Bash, two Python checks and one PowerShell script. Most run through `make` or a workflow; the header of each file says how to use it.

| Path | What it is | Called by |
|---|---|---|
| `dev.sh` | The API and the web app, inside the emulators | `make dev` |
| `with-private-tmp.sh` | Runs a command with its own temp folder, so two emulator suites cannot break each other | the `Makefile` |
| `e2ee-smoke.sh` | The encrypted-messaging smoke test | `make e2ee-smoke` |
| `prepare-web-landing.sh` | Puts the landing page at `/` of a built web app | the deploy workflows |
| `cost-firestore.sh`, `cost-vision.sh` | Usage reports | `make cost` |
| `bench-messages.sh`, `bench-messages-phone.sh` | Speed of encrypted messages, on this machine or a phone | by hand |
| `mint-app-token.sh` | A short-lived GitHub App token | by hand |
| `ci/` | Which jobs a change needs, sharding, coverage gates | `ci.yml`, `make` |
| `ci/timings/` | How long tests take, used to balance the shards. Refresh with `ci/refresh-timings.sh`. | `ci/shard.sh` |
| [promotion/](promotion/README.md) | Everything that decides if a release may go on | the deploy and release workflows |
| `crypto/` | Builds the web encryption module; checks the Rust advisory policy | `make crypto-web`, `make crypto-test` |
| `asr/` | The speech engine: `vendor-engine.sh` copies its source in, `build-web.sh` builds it for the browser, `fetch-models.sh` gets models for tests, `publish-models.sh` puts them into our bucket. They read the files and hashes from the app (`models.sh`). | `make speech-web`, CI; the owner, by hand |
| `csp/` | Checks the script hashes in the Content-Security-Policy | `make flutter-analyze` |
| `auth/` | Sign-in settings that Terraform cannot manage | the owner, by hand |
| `android/create-upload-key.ps1` | Makes the key that signs uploads to Google Play and stores it in GitHub | the owner, once |

## Rules

- Start with `set -euo pipefail` (or say why not), use LF line endings, and stay compatible with Git Bash on Windows.
- A check fails closed: if it cannot decide, it fails.
- Never print a secret or an environment value.
- A change here turns on every CI job.

Tests are in `ci/test/` and `promotion/test/`. Run them all with:

```bash
bash scripts/ci/run-fixture-tests.sh
```
