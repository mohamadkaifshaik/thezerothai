# Auth production sign-off (auth audit Phase 4)

Run this list once per environment before calling sign-in production-ready, and again after any change to
`infra/terraform/modules/firebase/`, the OAuth clients or the auth flags. Each line names how to check it. Nothing here
is applied by CI: the owner runs the plans, applies and console steps.

The setup steps themselves are in [auth-hardening-rollout.md](auth-hardening-rollout.md). This file is the check that
they were done, plus what to do when an account is taken over.

## 1. Sign-in configuration

| Check | How | Expected |
| --- | --- | --- |
| Identity Platform config matches Terraform | `terraform plan` in `infra/terraform/envs/<env>` | No changes to `module.firebase.google_identity_platform_config.default` |
| Providers | Firebase console > Authentication > Sign-in method | Email/Password (no email link), Google, Apple on. Phone and Anonymous off. |
| One account per email | Authentication > Settings > User account linking | "Link accounts that use the same email" |
| Password policy and enumeration protection | `bash scripts/auth/auth-policy.sh check <project>` | `auth policy ok` with a minimum of at least 15 and a maximum of at least 64 |
| Password-only flows | Synthetic registration, change and hosted reset in dev, plus a production configuration check | Reject 14, accept 15 and 64. Verify older credentials still sign in. |
| Authorized domains | Authentication > Settings > Authorized domains | Only the project's own domains and custom domains. No `localhost` in prod. |
| Request logging | `auth_request_logging` in `envs/<env>/main.tf` | Unset or `false` (its lines carry email addresses) |

`TestAuthTerraform_SignInProviders` and `TestAuthTerraform_PIIAndAllowlistDefaults`
(`backend/pkg/platform/authn/auth_infra_guard_test.go`) fail CI if the Terraform for the rows above drifts. They cannot
see console-only settings, so the console checks still matter.

## 2. OAuth redirect URIs

| Client | Where | Expected |
| --- | --- | --- |
| Web OAuth client used by Firebase | Google Cloud console > APIs & Services > Credentials | Redirect URIs are `https://<project>.firebaseapp.com/__/auth/handler` and, only if `PROD_WEB_AUTH_DOMAIN` is set, `https://<that domain>/__/auth/handler`. Nothing else. |
| Sign in with Apple service id | Apple Developer > Identifiers > Services IDs | The same domains and return URLs as the row above |
| Android | Firebase console > Project settings > Android app | Release and Play signing SHA-256 fingerprints present, no debug fingerprint in prod |
| iOS | Firebase console > Project settings > iOS app | Bundle id matches the release build, URL scheme (reversed client id) in `Info.plist` |

Remove any redirect URI that points at a preview channel, a personal domain or `localhost`.

## 3. App Check

Do all of it on dev first, then on prod.

1. The web API key may call App Check: `module.apikeys` is applied with `firebaseappcheck.googleapis.com` in
   `browser_api_targets`. Without it the web app gets no token, and enforcing locks every web user out.
2. The deploy smokes send a token. Firebase console > App Check > Apps > the web app > Manage debug tokens: add a new random
   UUID named `ci-smoke-<date>`. Save the same value as a secret of the GitHub **Environment**, not of the repository:
   `SMOKE_APP_CHECK_DEBUG_TOKEN` in `dev`, `PROD_SMOKE_APP_CHECK_DEBUG_TOKEN` in `prod`. For `prod-smoke.sh` from a terminal, add
   `SMOKE_APP_CHECK_DEBUG_TOKEN` to `~/.dzeroth-smoke/prod.env`, with a debug token of its own.
3. A deploy ran with it: its log shows `== App Check token` and `HTTP 200`, and no `App Check: not sent`. Skip this and the first
   deploy after enforcing fails.
4. App Check console > APIs > Identity Toolkit: verified requests from web, Android and iOS for at least 7 days, and
   unverified requests near zero.
5. Then set `auth_app_check_enforcement = "ENFORCED"` in `envs/<env>/main.tf` and, for the API, `app_check_mode = "enforce"`; plan,
   apply.
6. After applying, sign up, sign in and reset a password on each platform.

Whoever holds a debug token passes as the web app, so it counts as a password: one per use, never in the repository, never
shared between dev and prod. To revoke one, delete it in the same console page; tokens made from it end within an hour. Rotate by adding the
new one, saving the secret, then deleting the old one.

Until step 4 holds, leave it `UNENFORCED`. Enforcing early locks out every client without a valid token.

## 4. Flags and settings

| Setting | Where | Prod value at sign-off |
| --- | --- | --- |
| `FEATURE_DEVICE_SIGN_OUT` | `feature_device_sign_out` in `envs/prod` | `on` (it enforces the session cut and gates EndOtherSessions; without it a password change does not end other sessions) |
| `AUTH_REVOCATION_CHECK` | Cloud Run env of the `api` service | `sensitive` (default). `all` is optional: see rollout section 4. It is not in Terraform yet, so a value set by hand is lost on the next apply. |
| `FIREBASE_AUTH_EMULATOR_HOST` and the other emulator variables | Cloud Run env | Unset. The API refuses to start in a deployed env with any of them set (`config.Load`). |
| `PROD_WEB_AUTH_DOMAIN` | Repository variables | Unset, or set only after section 2's redirect URIs exist |
| `enable_auth_failure_alert` | `envs/prod/main.tf` | `true` once the cost is approved (section 5) |

## 5. Alerts and counters

Free log-based counters (`infra/terraform/modules/monitoring/main.tf`), present in every env:

- `auth_token_rejected` (label `reason`), `reauth_required`, `session_cut_refused`
- `auth_revocation_refused`: a revoked token refused on a sensitive call
- `auth_sessions_started` (label `provider`): new sessions seen by the API

Billable alerts, created only with `enable_auth_failure_alert = true`:

- `auth_token_rejected_spike`: more than `auth_token_rejected_per_10min` refused tokens in 10 minutes
- `auth_session_anomaly`: more than `auth_sessions_started_per_hour` new sessions, or more than
  `auth_revocation_refused_per_hour` revoked tokens, in an hour

Together they reference three metrics, about $1.05 a month. Before turning them on, look at a week of the
`auth_sessions_started` chart in Metrics Explorer and set `auth_sessions_started_per_hour` to about three times the
busiest hour. `TestAuthMetrics_MatchLogFields` fails CI if a log field these counters read is renamed.

Sign-off: send a test alert (Monitoring > Alerting > the policy > Send test notification) and confirm the email arrives.

## 6. End-to-end checks on the deployed env

1. Sign up with email, verify, sign out, sign in. Sign in with Google and with Apple on each platform.
2. Sign in on two devices, with `device_sign_out` on for the account. Change the password on one. The other is
   signed out on its next request (SESSION_ENDED).
3. Sign in on two devices. On one, remove the other in Settings > Manage devices. With `device_sign_out` on, the removed device is signed out
   and no longer listed.
4. Delete a test account. Its sign-in fails afterwards and Logs Explorer shows the deletion lines with `uid_hash` only.
5. Search Logs Explorer for a test account's email address over the test window: no results.

## 7. Compromised account

Signs: a user reports an unknown device or a changed profile; `auth_session_anomaly` fires with repeated
`revocation_refused` for one `uid_hash`; a sign-in method the user does not recognise.

Work from the uid and `uid_hash`. Do not paste the user's email into tickets, chats or alert notes.

**Contain (minutes):**

1. Firebase console > Authentication > Users > the account > Disable account. From then on:
   - its refresh tokens stop working, so no new ID tokens;
   - every sensitive call (deletion, export, sign-in method changes, device removal, EndOtherSessions, moderation
     decisions) is refused at once, because those calls read the revocation state fresh;
   - other calls are refused when the current ID token expires (at most an hour), or within about a minute if
     `AUTH_REVOCATION_CHECK=all`.
2. If the account is also being used to harm others, suspend it in the app as well:
   `opsctl suspend-user` (see [moderation-staff-and-audit.md](moderation-staff-and-audit.md)).

**Investigate:**

1. Logs Explorer, `jsonPayload.uid_hash="<hash>"`: the `auth_event=session_started` lines show when new sessions
   started and with which provider; `revocation_refused=true` shows a revoked token still being tried.
2. Firebase console, the account's providers: note any provider the owner did not add.
3. The account's devices (`users/{uid}/keyDevices`, the list in Settings > Manage devices): note devices the owner does not recognise.

**Recover (with the owner, after confirming it is them through a channel the attacker does not control):**

1. Enable the account again.
2. The owner resets the password from the sign-in screen. The app then calls EndOtherSessions, which writes the
   session cut: every other session is refused on its next request.
3. The owner removes each unknown device in Settings > Manage devices. A remote removal writes the cut, revokes every refresh
   token and tears down that device's MLS keys, so the device can no longer read new messages.
4. The owner removes any sign-in method they did not add (Settings > Sign-in methods).
5. Check Logs Explorer again a day later for new `session_started` lines from unexpected providers.

**Record:** the uid hash, the times, what was found and what was done. `opsctl identity sessions clear-cut` exists only
for a confirmed lockout bug; never use it on a compromised account, because it lets the attacker's old sessions back in.
