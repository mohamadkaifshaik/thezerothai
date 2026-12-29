# Auth hardening rollout (auth audit Phase 1)

This runbook covers the parts of the Phase 1 auth hardening that need an operator. The API changes ship with the
normal release. Nothing here runs automatically. Once these steps are done, confirm them with
[auth-production-signoff.md](auth-production-signoff.md), which also has the compromised-account runbook.

## 1. Firebase Auth / Identity Platform config (Terraform)

`infra/terraform/modules/firebase/auth.tf` now manages the project's Auth config:

- authorized domains
- email/password sign-in, with phone and anonymous sign-in off
- one account per email
- request logging (off)
- App Check on `identitytoolkit.googleapis.com` (unenforced)

Each env imports the existing config (`envs/<env>/import_identity_platform.tf`). The first apply upgrades the project
to Firebase Authentication with Identity Platform. That upgrade is free up to 50k MAU for email and social sign-in, and
it cannot easily be undone.

1. Run `terraform plan` in `envs/dev`.
2. Compare `authorized_domains` in the plan with Authentication > Settings > Authorized domains in the console. The list
   is replaced, and it is the OAuth redirect allowlist for web sign-in. A missing domain breaks Google and Apple sign-in
   on that domain. Add any extra domain through `auth_extra_authorized_domains`.
3. Apply dev. Check Google, Apple and email sign-in on web, Android and iOS, plus a password reset.
4. Repeat for prod.

## 2. Password policy and enumeration protection (script)

google-beta 8.12 cannot set these, so `scripts/auth/auth-policy.sh` sets them through the Identity Toolkit admin API.

```sh
bash scripts/auth/auth-policy.sh check dzeroth-dev    # shows the drift
bash scripts/auth/auth-policy.sh apply dzeroth-dev
bash scripts/auth/auth-policy.sh check dzeroth-prod
bash scripts/auth/auth-policy.sh apply dzeroth-prod
```

**Policy:** enumeration protection is on, and the password policy is ENFORCE with a 15-character minimum for new passwords.
Password sign-in can be used alone. Keep the provider maximum at 4096 and allow at least 64 characters.
Leave forced upgrades off so existing shorter passwords still work. Roll out the client guidance first,
then verify registration, password changes and the hosted reset flow with synthetic 14-, 15- and
64-character values in dev. Check production policy separately and record the result before sign-off.

**Effect:** with enumeration protection on, a wrong email and a wrong password give the same error. Sign-up still
reports an address already in use, because Firebase cannot hide that from the sign-up call.

## 3. App Check on Auth

Leave `auth_app_check_enforcement = "UNENFORCED"` until the App Check console shows verified requests from web, Android
and iOS on Identity Toolkit. Then set it to `ENFORCED` per env. Enforcing early locks out every client without a valid
token.

## 4. Revocation check on every request (optional)

The API always checks the sensitive procedures (account deletion and export with its download link, handle and sign-in
method changes, encryption device and key uploads, device removal, EndOtherSessions, moderation decisions) against
Firebase's revocation state, failing closed.

One exception: DeleteAccount lets a revoked token through while the account is already DELETING. The deletion job
disables the user and revokes its tokens, and a retried DeleteAccount must still get its original answer. The handler
treats that call as a replay and starts nothing new. The request line carries `revocation_deletion_replay=true`.

EndOtherSessions is gated by `device_sign_out`, the flag that enforces the session cut it writes. With the flag off,
it answers FEATURE_DISABLED.

Setting `AUTH_REVOCATION_CHECK=all` on the Cloud Run service also checks every other RPC:

- It uses a 60 s per-uid cache, so it costs at most one Auth read per active user per minute per instance.
- It fails open on an Auth error.
- A password change or reset, or an admin revoke or disable, then ends other sessions within about a minute, instead of
  when their ID token expires (up to an hour).

Roll it out in dev first. Watch these request-log fields:

- `revocation_refused`
- `revocation_check_error`

Also watch the `auth_admin_op` lines with `account_job=revocation_check`.

## 5. Audit lines

**`auth_event=session_started`:** written once per instance per new sign-in. It carries `uid_hash`, `provider` and
`auth_time`.

**`auth_event=sessions_ended`:** written by EndOtherSessions. It carries `uid_hash`, `reason` and `wrote`.

Neither line carries an email or a raw uid.

## 6. Web sign-in on the app's own domain (Phase 2, optional)

The prod web build serves Firebase Auth's sign-in pages from `dzeroth-prod.firebaseapp.com` unless the
`PROD_WEB_AUTH_DOMAIN` repository variable is set. Serving them from `dzeroth.com` keeps popup and redirect sign-in
first-party, which Safari and Chrome storage partitioning otherwise break. Do these steps in this order. Setting the
variable first breaks web Google and Apple sign-in.

1. In Google Cloud Console > APIs & Services > Credentials, open the web OAuth client that Firebase uses. Add
   `https://dzeroth.com/__/auth/handler` to its authorized redirect URIs.
2. In the Apple Developer portal, open the Sign in with Apple service id. Add `dzeroth.com` to its domains, and add
   `https://dzeroth.com/__/auth/handler` to its return URLs.
3. Check that `dzeroth.com` is in Firebase Auth's authorized domains. The Terraform from section 1 adds every custom
   hosting domain.
4. Set the repository variable `PROD_WEB_AUTH_DOMAIN=dzeroth.com`. The next promote-prod web build uses it. Try it in
   dev first: do steps 1 to 3 for dev's clients and `dev.dzeroth.com`, set `DEV_WEB_AUTH_DOMAIN=dev.dzeroth.com`, and
   run deploy-dev.
5. Sign in on the web with Google and with Apple in Safari and Chrome.

To roll back, clear the variable and promote again.

## 7. Client lifecycle (Phase 2)

- **Password change:** after a password change, the app calls EndOtherSessions. If the call can't go out, the app
  keeps a record (`auth.pendingSessionEnd.<hash>` in device settings) and retries it at the next start-up, for up to
  an hour. EndOtherSessions follows `device_sign_out`, so it does nothing while that flag is off.
- **Offline sign-out:** if a sign-out's RemoveKeyDevice isn't confirmed, the app keeps a record
  (`keys.pendingRemoval.<hash>`) and sends it as a SIGN_OUT removal the next time the same account signs in on this
  device, for up to 30 days. The record holds the device id. It never holds the uid or an email.
