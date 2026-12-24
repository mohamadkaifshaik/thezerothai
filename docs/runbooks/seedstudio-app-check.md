# Seed Studio App Check Setup & Rotation Runbook

Seed Studio (`backend/cmd/seedstudio`) runs locally on `127.0.0.1` and talks to Firebase Authentication (`identitytoolkit.googleapis.com`) and the Dzeroth Connect-RPC API (`dev` / `prod`).

Once App Check enforcement is enabled in production:

- **API enforcement**: `app_check_mode = "enforce"` in `infra/terraform/envs/prod/variables.tf` (`infra/terraform/envs/prod/main.tf`). The API rejects calls without a valid `X-Firebase-AppCheck` header with `UNAUTHENTICATED` (`ERROR_REASON_APP_CHECK_REQUIRED`).
- **Firebase Auth enforcement**: `auth_app_check_enforcement = "ENFORCED"` in `infra/terraform/modules/firebase/auth.tf` (`google_firebase_app_check_service_config.identitytoolkit`). Identity Toolkit rejects `accounts:signInWithPassword` without a valid `X-Firebase-AppCheck` header.

Because Seed Studio is a local CLI/dashboard rather than a browser running reCAPTCHA Enterprise or a mobile app running Play Integrity / App Attest, it authenticates to Firebase App Check using a **Firebase App Check debug token** stored in your OS keychain (never hardcoded, never written to `.seedstudio/vault.json`, and never committed to git).

## 1. Generate and Register a Debug Token in Firebase Console

Repeat per environment (`dzeroth-dev` and `dzeroth-prod` use separate Firebase projects and separate debug tokens).

1. Generate a fresh random UUID v4 locally (keep it in your password manager or discard it once saved into the OS keychain via Seed Studio):
   ```sh
   uuidgen   # macOS / Linux
   # or PowerShell on Windows: [guid]::NewGuid().ToString()
   ```
2. Open the **Firebase Console** for the target project (`dzeroth-dev` or `dzeroth-prod`).
3. Go to **App Check** -> **Apps**.
4. Find the Dzeroth **Web** app and copy its **App ID** (format: `1:<project_number>:web:<app_hash>`).
5. Open the app's overflow menu (`⋮`) -> **Manage debug tokens** -> **Add debug token**.
6. Give it a clear name that identifies the machine and date (for example, `seedstudio-founder-macbook-2026-12`), paste the UUID you generated, and click **Save**.
7. Also copy the project's **Web API Key** from **Project settings** -> **General** -> **Your apps** (if not already configured in Seed Studio).

> Never share a debug token between `dev` and `prod`, and never share a debug token across multiple machines. One registered debug token per machine per environment makes revocation immediate and clean.

## 2. Store the Debug Token in the OS Keychain via Seed Studio

1. Launch Seed Studio locally and open the printed `http://127.0.0.1:<port>/#token=...` URL.
2. Switch the **Environment** dropdown to `Dev` or `Production`.
3. Click **Settings** in the top bar.
4. Fill in:
   - **Firebase Project ID** (`dzeroth-dev` or `dzeroth-prod`)
   - **Firebase Web API Key**
   - **Firebase App Check App ID** (`1:...:web:...`)
   - **Firebase App Check Debug Token** (paste the UUID from step 1)
5. Click **Save Settings**.

Seed Studio writes the debug token directly to your OS keychain (macOS Keychain, Windows Credential Manager, or Linux Secret Service) under the `dzeroth-seedstudio` service and **never** writes it to `.seedstudio/vault.json`. Leaving the Web API Key or Debug Token input blank on later Settings saves preserves the existing stored values.

## 3. Test Before Syncing

Before unlocking prod writes or running any sync:

1. In **Environment Settings** (or on the **Excel Sync** tab), click **Test App Check**.
2. Seed Studio calls `POST /api/appcheck/test`, which forces a live `firebaseappcheck.googleapis.com/v1/projects/<projectId>/apps/<appId>:exchangeDebugToken` request using your keychain-stored debug token and reports the resulting token's **TTL** and **expiry timestamp** (neither the debug token nor the exchanged App Check JWT is ever returned to the browser or logged).
3. Confirm you see `App Check OK for PROD (TTL ..., expires ...)`.

### How Seed Studio Uses the Token at Runtime

- `AuthManager.GetIDToken` attaches `X-Firebase-AppCheck` to `accounts:signInWithPassword` and refreshes it once if Identity Toolkit rejects a stale token.
- `AuthManager.ClientFor` attaches `X-Firebase-AppCheck` dynamically on every Connect-RPC call. If the API returns `ERROR_REASON_APP_CHECK_REQUIRED`, Seed Studio preserves the account's cached Firebase ID token (unlike a password-changed `UNAUTHENTICATED`), drops and refreshes the App Check token once, and retries the RPC once.

### Common Errors

| Symptom | Likely Cause | Fix |
|---|---|---|
| `App Check is not configured for prod — missing: ...` | App ID, Web API Key, or keychain debug token not saved yet | Open **Settings**, enter missing fields, click **Save Settings**, then **Test App Check** |
| `exchangeDebugToken HTTP 403` / `PERMISSION_DENIED` | Debug token not registered in this project's Firebase Console, revoked, or App ID belongs to another project | Verify Project ID + App ID match Firebase Console and re-register the token |
| `ERROR_REASON_APP_CHECK_REQUIRED` after refresh | API enforces App Check (`app_check_mode = "enforce"`) and token exchange succeeded for the wrong project/app | Check `projectId` and `appCheckAppId` in Settings match the API's `FIREBASE_PROJECT_ID` |
| `Firebase Auth enforces App Check in prod` | `auth_app_check_enforcement = "ENFORCED"` is active and Seed Studio has no App Check config | Complete Sections 1–3 above before retrying sign-in |

## 4. Rotating or Revoking a Debug Token

Rotate tokens on a regular cadence (for example, quarterly) or immediately if a workstation is lost or replaced.

### Zero-Downtime Rotation

1. Generate a new UUID and register it in **Firebase Console** -> **App Check** -> **Apps** -> **Manage debug tokens** alongside the existing token.
2. In Seed Studio **Settings**, paste the new UUID into **Firebase App Check Debug Token** and click **Save Settings** (this overwrites the OS keychain entry and immediately clears Seed Studio's in-memory App Check JWT cache).
3. Click **Test App Check** and confirm the new token exchanges cleanly.
4. Return to **Firebase Console** -> **Manage debug tokens** and delete the old debug token.

### Emergency Revocation

1. Open **Firebase Console** -> **App Check** -> **Apps** -> **Manage debug tokens**.
2. Delete the compromised machine's debug token immediately. Existing short-lived App Check JWTs expire at the end of their TTL (default 1 hour), and no new tokens can be minted from that debug token.
3. On your workstation, open Seed Studio **Settings**, tick **Clear stored App Check debug token from OS keychain**, and click **Save Settings** to delete the revoked token from the keychain and clear any cached App Check JWT.

## 5. Checklist Before Enabling Prod Enforcement

Before flipping `app_check_mode = "enforce"` in `infra/terraform/envs/prod/` or `auth_app_check_enforcement = "ENFORCED"` in `infra/terraform/modules/firebase/auth.tf` (see also [auth-hardening-rollout.md](auth-hardening-rollout.md)):

1. Register a prod debug token for your workstation in `dzeroth-prod` Firebase Console and save it in Seed Studio **Settings** (`prod` profile).
2. Run **Test App Check** against `prod` and confirm `App Check OK`.
3. Run a non-destructive read or dry-run / single test flow against `dev` with `app_check_mode = "enforce"` first, confirming API logs show `app_check_failed` is absent/false for Seed Studio calls.
4. Keep this runbook handy for rotating tokens whenever you switch laptops.
