# Premium sandbox checklist

Run before opening sales in any environment (Premium audit Phase D, 2026-12-19). Store, RevenueCat and webhook setup
come first: [Google Play billing setup](GOOGLE_PLAY_BILLING_SETUP.md). Use dedicated test accounts only, never a
real user's account, and confirm the Play payment sheet says it is a test purchase before every buy.

## Automated checks (CI runs these; run them locally when the toolchain is available)

| What | Command (repository root) |
| --- | --- |
| Billing, API wiring, posts and articles unit tests | `go -C backend test ./internal/billing/... ./internal/apiserver/... ./internal/posts/... ./internal/articles/...` |
| Billing persistence, webhook durability and audit lines on the emulator | `firebase emulators:exec --only firestore --project demo-dzeroth-local 'go -C backend test -tags=integration ./internal/billing ./internal/articles -timeout 120s'` |
| Client rules refuse billing documents and a forged `plusUntil` | `make test-int` (runs `backend/e2e` with the Auth, Firestore and Storage emulators) |
| App: Premium page, purchase states, store attach at sign-in, Settings row, delete note | `cd app && flutter test test/features/premium test/features/settings test/features/account test/features/posts/presentation/post_subscription_policy_test.dart` |

## Play license testing (internal track, `SANDBOX`)

Each row: do it, then check the app and the server agree. "Server" means `GetMySubscription` in the app's Premium
page after Refresh status, plus the `billing_access_changed` and `billing_webhook` lines in Logs Explorer.

| # | Scenario | Expected |
| --- | --- | --- |
| 1 | Buy Plus from a Free test account | Page shows "Checking your subscription", then Plus; one `billing_access_changed` free to plus; long posts allowed |
| 2 | Kill the app as soon as the payment sheet confirms; wait 2 minutes; reopen without opening Premium | Purchase acknowledged in Play Console; Plus arrives on its own |
| 3 | Buy with the "slow test card, approves after a few minutes" | Page shows "Payment is pending approval"; after approval Plus arrives without reopening Premium |
| 4 | Buy with the "slow test card, declines" | Pending clears to Free after the decline; Restore purchases stays available throughout |
| 5 | Cancel in Play's subscription center | Plus stays until the period ends; then Free; published long posts and articles stay readable |
| 6 | Let the test subscription renew a few times (Play test renewals are minutes apart) | Plus throughout; no `billing_webhook` WARN lines |
| 7 | Put the test card into a billing issue with grace on | Plus during grace; Free on account hold; Plus again after fixing the card |
| 8 | Refund from Play Console | Teal Plus tick gone within a minute of the webhook; long posts refused |
| 9 | Uninstall, reinstall, sign in to the same account, tap Restore purchases | Plus |
| 10 | Sign in to a second account on the same phone, tap Restore purchases | Still Free (purchases stay with the original account) |
| 11 | Open the same account on web and on another phone | Both show Plus (status only on web) |
| 12 | Settings with `shells` off | Subscription row opens the Plus page with Restore and Manage |
| 13 | Delete account screen | Says deleting does not cancel a store subscription |
| 14 | Turn the phone clock an hour wrong | Plus still shown; composer still allows long posts |
| 15 | Block egress to RevenueCat briefly, write a long post | Unavailable error, no Free downgrade; works again once restored |
| 16 | RevenueCat dashboard: send a test event with a wrong Authorization value | `billing_webhook` outcome unauthorized; the prod alert fires after more than 3 in 30 minutes |

## StoreKit sandbox (once iOS products exist)

Repeat rows 1, 2, 5, 6, 8, 9, 10, 11 and 13 with a sandbox Apple ID. Ask-to-Buy replaces the slow test cards for
rows 3 and 4.

## Before real sales

- `PRODUCTION` receipt environment in the backend and the webhook filter, `PROD_BILLING_PURCHASES_ENABLED=true`
  through the normal staged release.
- The operator's legal name, address and grievance contact in `app/web/terms.html`, and the privacy policy's draft
  note 4a settled.
- Decide what happens to a store subscription when its account is deleted (support path), and whether RevenueCat's
  customer record is deleted too.
