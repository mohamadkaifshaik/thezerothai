# Running Dzeroth Plus

For the person on duty. It answers three things: which switch does what, what an alert means, and what to tell someone
who writes in. Store and RevenueCat setup is in [Google Play billing setup](GOOGLE_PLAY_BILLING_SETUP.md); the tests
before opening are in the [sandbox checklist](PREMIUM_SANDBOX_CHECKLIST.md).

One rule covers most of it: **selling Plus and honouring Plus are separate.** Stopping sales must never touch someone who
already pays.

## Switches

Flags are Terraform values (`feature_…` in `infra/terraform/envs/<env>`), capped by
`scripts/promotion/flag-ceiling.json`. The `PROD_…` and `DEV_…` names are GitHub repository variables, read by the
release that follows. A release goes through the normal stages.

| To do this | Do this | People who pay |
| --- | --- | --- |
| Stop new sales | `PLUS_SALES` to `off` | Keep everything |
| Stop the checkout completely | `PROD_BILLING_PURCHASES_ENABLED=false`, with `PROD_BILLING_CONFIG_ENABLED` still `true`, then release | Keep everything |
| Hide every tick | `VERIFIED_TICKS` to `off` | Keep the rest |
| Stop scheduled posts | `SCHEDULED_POSTS` to `off` | Lose scheduling until it is back. Tell them |
| Go back a release | The normal rollback, never below a floor in `rollback_floors` | Keep Plus |

**Never set `PROD_BILLING_CONFIG_ENABLED=false` to pause sales.** It removes the RevenueCat keys, products and webhook
settings from the service (`scripts/promotion/billing/billing-config.sh`). Nobody can then be verified, so everyone who
paid loses Plus until the settings are back. Leaving the variable unset changes nothing on the running service.

## What to watch

| Where | What it says |
| --- | --- |
| Alert "RevenueCat webhooks failing" | Renewals, refunds and cancellations are not arriving. The alert text says what each outcome means |
| Alert "Plus checks unavailable" | Paying people are told to try again. More than 10 in 15 minutes |
| Metric `billing_verification` | Every paid check by `outcome`: `reused`, `verified`, `unavailable`. Healthy is under 1 `unavailable` in 100 |
| Metric `billing_access_changed` | `to=plus` is a new subscriber, `to=free` one who ended. Filter `environment` to `PRODUCTION` |

Both metrics come from log lines of the same name. The lines hold no user id; `billing_access_changed` has a one-way hash.

**A deleted account's RevenueCat record** goes with it: the log line `billing_customer_delete` says `deleted`, or `retry`
while RevenueCat is down. `skipped` means the server had no billing settings at the time, so that record is still at
RevenueCat. The line names nobody; search RevenueCat for customers whose account is gone, and delete them there.

**If Plus checks are unavailable:** open RevenueCat's status page, then look for Firestore errors from the `api` service.
There is nothing to switch. An answer under 5 minutes old is reused, everyone else is asked to try again, and nobody is
turned into Free. If RevenueCat is healthy, check that the pinned API key version still exists and still works.

**If a new version is going out in stages,** stop and go back a stage when a payer is still without Plus after 10
minutes, a refund leaves Plus on, a webhook alert stays open for an hour, or `unavailable` passes 1 in 100.

## What to tell people

Never ask for card details, a password or a sign-in code. A Google Play order number (it starts with `GPA.`) is enough to
find a payment. Keep order numbers and names out of this repository and its issues.

### "I paid but I'm not Plus"

1. Ask them to open **Settings, Subscription** on the phone they paid with and tap **Restore purchases**. It reads the
   store again. **Refresh status** does the same check when the page shows it.
2. If the page says the payment is pending, the bank or UPI app has not confirmed it. Plus starts by itself when it does.
   They should not buy again.
3. Still Free? Ask which Dzeroth account they were signed in to when they paid. See "Wrong account" below.
4. Find the order in Play Console, then the customer in RevenueCat. If RevenueCat shows an active `plus_access` and
   Dzeroth does not, look for `billing_webhook` warnings at that time and tell the developer.

> Thanks for writing, and sorry about this. Please open Settings, then Subscription, and tap Restore purchases. If you
> still don't see Plus, send us your Google Play order number (it starts with GPA) and we'll look into it.

### "Refund me"

Google handles refunds for what it sold. People can ask in Google Play, and we can also refund an order from Play Console.
A refund ends Plus, normally within minutes. What they already posted stays up. The Terms (section 6) keep every right
the law gives them, so do not refuse on our own policy.

> You can ask Google for a refund in Google Play under Payments and subscriptions. If that doesn't work, send us your
> order number and we'll take care of it. Your posts and articles stay as they are.

### "I deleted my account and I'm still being charged"

Deleting a Dzeroth account does not cancel a Google Play subscription, and Dzeroth cannot cancel it for them from the
app. The delete screen says so first. They cancel it in Google Play with the Google account that paid. We can also cancel
or refund the order in Play Console, with the order number.

> Sorry about that. Please open Google Play, then Payments and subscriptions, then Subscriptions, and cancel Dzeroth
> there. If you send us your order number, we can also refund the charges made since you deleted your account.

Offer that last line only if you will do it. The Dzeroth account itself cannot be brought back.

### "I bought it on the wrong account"

A purchase belongs to the Dzeroth account that was signed in when it was made, and Restore purchases never moves it. This
stops one payment from giving Plus to several accounts. Do not move it by hand in RevenueCat: the server refuses a
customer that is not the one it created for the account.

> Plus stays with the Dzeroth account you were signed in to when you paid. Sign in to that account and it will be there.
> If you'd rather have it on this one, cancel it in Google Play, send us the order number for a refund, and buy it again
> here.

## Before you change anything

- Write down what you changed, when, and what people saw, in the release record.
- Test purchases do not work in production. Production accepts only real `PRODUCTION` receipts, so a license tester's
  purchase never becomes Plus there. Do license tests in dev, and one real, refundable purchase in production.
