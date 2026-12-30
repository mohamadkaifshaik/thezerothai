# Dzeroth Seed Studio — Operator Runbook

Seed Studio (`backend/cmd/seedstudio`) is Dzeroth's **local-only (`127.0.0.1`)** founder dashboard for provisioning and operating openly disclosed, founder-run starter topic accounts, niche communities, curated lists, scheduled posts, and long-form articles from Excel (`.xlsx`) or the Quick Composer.

**Seed Studio must never be deployed.** It runs strictly on the founder's workstation, binds only to loopback (`127.0.0.1` / `localhost`), enforces cross-origin and `Host` header protection, requires a per-run session token on every `/api/*` endpoint, stores secrets in the OS keychain, and gates production writes behind explicit session unlocks and dry-run confirmations.

---

## 1. Setup & Launching

### Prerequisites
- **Go** (repo toolchain version in `backend/go.mod`)
- **OS Keychain available** (macOS Keychain, Windows Credential Manager, or Linux Secret Service)
- Optional: **`ffmpeg` and `ffprobe`** on `PATH` when uploading `.mp4` videos (used to extract dimensions and poster thumbnails)

### Launch Command
From the `backend/` directory:

```sh
cd backend
go run ./cmd/seedstudio
```

Useful flags:
- `-addr` (default `127.0.0.1:4100`): loopback listen address. Non-loopback addresses are rejected at startup.
- `-data-dir` (default `../.seedstudio` when run from `backend/`, or `.seedstudio` from repo root): git-ignored local directory holding `vault.json` and `queue.json`.
- `-secret-store` (default `os`): keep `os` for all real work. **`-secret-store=memory` is ephemeral RAM-only strictly for headless CI and local emulator smoke tests — never use it with `dev` or `prod` accounts** (Seed Studio refuses to start in or switch to `prod` when `-secret-store=memory` is active).

### Opening the Dashboard
On startup, Seed Studio prints a one-time launch URL with a random per-run session token in the URL fragment:

```text
Dzeroth Seed Studio running at http://127.0.0.1:4100/#token=<random-token>
```

1. Open that exact URL in your browser.
2. The UI stores the token in `sessionStorage`, strips `#token=...` from the address bar via `history.replaceState`, and sends `X-SeedStudio-Token` on every `/api/*` request (including template and synced workbook downloads).
3. Any `/api/*` request with a missing or invalid token is rejected with HTTP `401`.

### Secret Storage & Legacy Vault Migration
- `.seedstudio/vault.json` stores **only non-secret metadata** (environment URLs, project IDs, account UIDs/handles, sync hashes, published/scheduled ID maps). Account passwords and App Check debug tokens have `json:"-"` tags and cannot be serialized to `vault.json`.
- Account passwords and App Check debug tokens are stored in the **OS keychain** (`dzeroth-seedstudio` service). Storing secrets in the OS keychain stops leaks through copied `.seedstudio/` directories, backups, and accidental git commits; it is **not** a defense against malicious software running as the same local OS user (which can also read entries from macOS Keychain or Windows Credential Manager).
- If an older `.seedstudio/vault.json` contains plaintext passwords or debug tokens, Seed Studio automatically migrates every secret into the OS keychain on first start and wipes the plaintext file only after every keychain write succeeds.
- If the OS keychain is locked or unreadable (or a previously stored password is missing on a different machine), Seed Studio halts sync and sign-in with an error instead of generating and pushing a replacement password onto Firebase.

---

## 2. Production Credentials (`dzeroth-prod`)

Running against `dzeroth-prod` requires three credentials — none of which are committed to the repository:

1. **Google Cloud Application Default Credentials (ADC)** for Firebase Admin SDK user creation and password updates:
   ```sh
   gcloud auth application-default login
   ```
   Sign in with an account that has Firebase Authentication Admin permission on `dzeroth-prod`.
2. **Firebase Web API Key** (Firebase Console -> Project settings -> General -> Your apps):
   - Open **Settings** in Seed Studio with `Production` selected, paste the key into **Firebase Web API Key**, and click **Save Settings**.
   - `GET /api/state` never returns the raw key (only `hasWebApiKey: true/false`); leaving the input blank on later saves preserves the stored key.
3. **Firebase App Check App ID + OS Keychain Debug Token**:
   - Required once `app_check_mode = "enforce"` (`infra/terraform/envs/prod/`) or `auth_app_check_enforcement = "ENFORCED"` (`infra/terraform/modules/firebase/auth.tf`) is enabled.
   - Follow [docs/runbooks/seedstudio-app-check.md](../../../docs/runbooks/seedstudio-app-check.md) to register a per-machine debug token in Firebase Console, save the App ID and debug token into the OS keychain via **Settings**, verify it with **Test App Check**, and rotate it regularly.
   - When you revoke a debug token in Firebase Console, open **Settings**, tick **Clear stored App Check debug token from OS keychain**, and click **Save Settings** to remove it locally and drop any cached App Check JWT.

---

## 3. Safe Workflow for a Production Sync

1. **Test on Emulators or Dev first.** Validate new Excel rows, Markdown articles, and local media paths against `Local Emulators` or `Dev` before touching `Production`.
2. **Switch to `Production` (`dzeroth-prod`).** Production starts **locked** on every launch (and re-locks automatically whenever you switch away from `prod`).
3. **Click `Test App Check`.** In **Settings** or the **Excel Sync** tab, run **Test App Check** (`POST /api/appcheck/test`) and verify `App Check OK` with a valid TTL/expiry before unlocking writes.
4. **Upload & validate the Excel workbook.** Drop your `.xlsx` file in **Excel Sync** and verify `0 errors`. Seed Studio blocks real syncs whenever validation errors are present.
5. **Run `Dry Run Preview` while still locked.** Dry runs never mutate production and let you verify which rows will be skipped vs. synced.
6. **Unlock Production.** Type `dzeroth-prod` in the locked banner and click **Unlock Prod Writes**.
   - A sticky high-contrast red **PRODUCTION UNLOCKED — LIVE WRITES ENABLED** banner stays visible across every tab with a **Lock Prod** button.
   - Viewing account sign-in details (`POST /api/accounts/signin`), Quick Composer writes, syncs, and running prod drip-queue items all require prod to be unlocked.
7. **Check the per-run row cap (default `50` rows).**
   - `SyncWorkbook` caps each run at **50** non-skipped rows by default (`maxRows`). Keeping the cap on whole rows avoids stopping a run halfway through one row (for example, halfway through adding a community's members).
   - Unchanged existing accounts, communities, and lists, disabled accounts, and already published/scheduled/queued rows are skipped and do **not** count against the 50-row cap.
   - If you intentionally need more than 50 rows in one run, enter the new row cap and type the exact cap number into the confirmation box (`maxRowsConfirm`, enforced server-side).
8. **Click `Sync Selected Now` and review the dry-run confirmation modal.**
   - Before every real prod sync, Seed Studio calls `POST /api/excel/sync/plan` and opens a confirmation modal listing exact planned rows per tab (Accounts, Communities, Lists, Posts, Articles, Interactions), skipped rows, **estimated API calls** (`estimatedApiCalls`) so you can see the real size of the run, and cap warnings.
   - Confirming sends a single-use server-bound `planToken`. Direct calls to `POST /api/excel/sync` against prod without a matching fresh plan token are rejected with `400`.
9. **Export Synced Excel.** After the run completes, click **Export Synced Excel** to download the updated `.xlsx` with UIDs, Post IDs, Scheduled IDs, Article IDs, and statuses written back.
10. **Click `Lock Prod` immediately when done.** Keep prod locked whenever you are not actively writing.

---

## 4. Scheduled Posts & Local Drip Queue

### Native `SchedulePost` (Preferred)
- In Excel, any `Posts` row with a `scheduled_at` timestamp and a **blank `mode`** defaults to `"auto_schedule"` (never `"now"`).
- Seed Studio prefers Dzeroth's server-side `PostService.SchedulePost` wherever the API supports it:
  - **Eligible**: root text posts, up to **20 photos**, or **1 MP4 video**, scheduled between `now + 3m` and `now + 60d - 1h`.
  - **Not eligible (automatically routed to the local drip queue)**: GIFs (`post_type="gif"`, `.gif` filenames in `media_files`, or GIFs uploaded via Quick Composer), polls, replies, quotes, community posts, articles, delayed interactions, and items outside the native time window.
- **Graceful fallback**: if `SchedulePost` returns `FEATURE_DISABLED` or `SUBSCRIPTION_REQUIRED` for `scheduled_posts` (scheduling needs Plus, and starter accounts are Free), `LIMIT_REACHED`, or GIF rejection, Seed Studio falls back to the local drip queue automatically and logs the reason. Other disabled-feature errors (such as `media` or `posts`) surface immediately instead of being queued.

### Local Drip Queue (`.seedstudio/queue.json`)
- Runs every 30 seconds **only while Seed Studio is open**, **only for the active environment**, and for `prod` **only while prod writes are unlocked**.
- **Overdue banner & badges**: whenever you open the dashboard, `GET /api/state` inspects pending items across **all environments** and displays a top banner (plus badges in the Drip Queue tab) explaining **why** overdue items haven't run:
  - `app was closed` — became due before this Seed Studio session started
  - `prod locked` — prod item waiting for prod unlock
  - `another environment active` — item belongs to a different environment than the selected one
  - `queue paused` / `account paused` — worker or account is paused
  - Tick **Show all environments** in the Drip Queue tab to view and manage overdue items across `emulator`, `dev`, and `prod`.
- **7-day pre-uploaded media orphan expiry**: `MediaService` deletes unattached uploaded media after **7 days** (`internal/media.OrphanAfter`). Quick Composer rejects scheduling pre-uploaded media more than 6 days out, tracks the exact upload timestamp on queued items, and warns in both the top banner and Drip Queue badges when queued media is within 24 hours of — or already past — the 7-day expiry. For posts scheduled more than 6 days ahead, use Excel `media_files` (uploaded just-in-time at publish) or native `SchedulePost`.

---

## 5. Recovering from a Failed or Interrupted Run

- **Re-running after a crash, cancel, network blip, or 50-row cap**:
  - Every published post, natively scheduled post, published article, and synced community/list row hash is recorded in `.seedstudio/vault.json` keyed by `(env, row_id/key)`.
  - Re-running the same workbook automatically skips completed and unchanged rows (with status `"already published"`, `"already scheduled"`, or `"already synced"` — without creating duplicates and without consuming the 50-row cap) and continues from the first unfinished row.
- **Interrupted article publish**:
  - Articles use a deterministic client-generated `ArticleId` derived from `(env, row_id)`. If `SaveArticle` succeeded before a crash, a retry recovers the draft (or already-published post ID) via `GetArticle` instead of creating a duplicate article.
- **Quick Composer double-click or network retry**:
  - Each post and article compose form generates a `clientId` that is disabled while in flight, serialized per `(env, kind, clientId)` on the server, and reused on unchanged retries after a transient network/5xx error (rotating automatically after success, on a 4xx rejection, or when you edit the form).
- **Interrupted local drip queue item**:
  - If Seed Studio shuts down mid-execution, any item left `"running"` is marked `"failed"` on next startup with a prompt to verify the account and click **Retry** (deterministic idempotency keys make retrying a call that already landed a no-op) or **Cancel**.
- **Locked/unreadable keychain or missing password**:
  - If your OS keychain is locked or a previously stored password is missing on another machine, Seed Studio stops the sync with an error rather than generating and pushing a new password to Firebase. Unlock your keychain (or use **Set password** in the Accounts tab if you intentionally want to reset it in both Firebase and the keychain).
- **Password changed inside the Dzeroth app**:
  - Starter accounts are real accounts you also sign into in the app. Seed Studio never resets an existing account's password on sync and never overwrites an existing account's profile unless **Overwrite profiles of existing accounts** is explicitly ticked.
  - If you changed a password in the app, click **Set password** on that account in the **Accounts** tab to update Firebase Auth and your OS keychain together.
- **App Check errors (`ERROR_REASON_APP_CHECK_REQUIRED`)**:
  - Seed Studio automatically preserves the cached Firebase ID token and refreshes the App Check token once on rejection. If it still fails, run **Test App Check** and consult [docs/runbooks/seedstudio-app-check.md](../../../docs/runbooks/seedstudio-app-check.md).

---

## 6. What NEVER to Do

- **Never deploy Seed Studio** to Cloud Run, a VM, or any remote host. It is strictly local-only (`127.0.0.1`).
- **Never bind a non-loopback address** or expose Seed Studio through a tunnel or reverse proxy.
- **Never run `-secret-store=memory` with `dev` or `prod` accounts** (passwords would be lost on exit; `prod` is refused outright under `-secret-store=memory`).
- **Never commit `.seedstudio/`**, exported synced workbooks, Firebase Web API keys, or App Check debug tokens to git.
- **Never reset production.** Seed Studio permanently refuses `POST /api/reset` against `prod` or any profile pointing at `dzeroth-prod` / `dzeroth.com`.
- **Never take over existing Firebase emails.** Seed Studio refuses to adopt, verify, or change the password of any Firebase Auth account whose UID was not created by this vault.
- **Never leave Production unlocked** when stepping away or switching tasks — click **Lock Prod** as soon as your sync or compose session finishes.
- **Never disguise starter accounts as independent real users** or hide that they are operated by the Dzeroth team. Keep the template's `"Run by the Dzeroth team"` disclosure (or equivalent clear disclosure) in every starter account bio.
