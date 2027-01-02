# Put Dzeroth on Google Play

Everything from the day the developer account is still being checked to the day the app is public. Do the parts in order: each needs
something from the one before. The store text and pictures are in [releases/play-store](../../releases/play-store/README.md), the
answers to Google's forms in [console-answers.md](../../releases/play-store/console-answers.md).

Plan for four weeks or more after Google verifies the account: 14 days of closed testing cannot be shortened for a new personal
account.

## 1. While Google checks the account

- [ ] **Decide the address question.** A personal account that sells anything shows its owner's full name and **full address** on Google
      Play. Without sales it shows the name and country. If you do not want your home address there, ask about an organisation
      account before you set up Plus. [What Google shows](https://support.google.com/googleplay/android-developer/answer/13628312).
- [ ] **Decide the age question.** See "Age: decide first" in [console-answers.md](../../releases/play-store/console-answers.md).
- [ ] **Approve the public text**: the [privacy policy](../../app/web/privacy.html), [child safety](../../app/web/child-safety.html),
      [account deletion](../../app/web/delete-account.html) and the [Terms](../../app/web/terms.html). The Terms still need your legal
      name, an address and a grievance officer. What is open is in
      [privacy-policy-maintainer-notes.md](privacy-policy-maintainer-notes.md).
- [ ] **Know who you report child abuse material to**, and how, before you promise it in public. In India that is the police or the
      National Cyber Crime Reporting Portal. Ask the same lawyer. What the app does with such a report is in
      [moderation-staff-and-audit.md](moderation-staff-and-audit.md).
- [ ] **Make the upload key.** Save a long password in your password manager, then run the line below. Copy the file it makes to a second
      place.

      ```powershell
      powershell -ExecutionPolicy Bypass -File scripts\android\create-upload-key.ps1
      ```

- [ ] **Set `PROD_RECAPTCHA_SITE_KEY`** in the GitHub repository variables. A release without it is not promoted.
- [ ] **Settle prod's `terraform.tfvars`.** `feature_scheduled_posts` must be off: `flag-ceiling.json` does not allow it yet, and the
      release stops. Decide `feature_rankings` and `feature_key_prune`. The full list is in the
      [readiness record](../../releases/v1.0.0-readiness.md).
- [ ] **Find at least 15 testers** with an Android phone and a Google account. Google counts 12, and some always leave. The
      [waitlist](WAITLIST_LAUNCH.md) is a good place to ask.
- [ ] **Test Plus with pretend money** on dev: [PREMIUM_SANDBOX_CHECKLIST.md](PREMIUM_SANDBOX_CHECKLIST.md).

## 2. Build the first release, without Plus

Google needs an app file before it lets you make a subscription. So the first release has billing off.

- [ ] Finish the [readiness record](../../releases/v1.0.0-readiness.md), then tag `v1.0.0` as [releases/README.md](../../releases/README.md)
      says. Leave every `PROD_BILLING_…` variable unset.
- [ ] Download the `android-aab-v1.0.0-attempt-…` file from that run. **Only ever upload a file made by this workflow.** Google
      never accepts a lower version number later, and builds from your own computer have far higher ones than the workflow.

## 3. Create the app in Play Console

- [ ] **Create app**: name from the store text, English (India), App, Free. An app that is Free can still sell a subscription.
- [ ] **Testing → Internal testing**: add yourself, upload the file. Accept Play App Signing when it asks.
- [ ] **Copy the two fingerprints.** Open App signing and take SHA-1 and SHA-256 of the **app signing key**, not of the upload key.

  | Where it goes | What breaks without it |
  |---|---|
  | `PROD_APP_LINK_ANDROID_SHA256` in the GitHub repository variables (SHA-256) | The release is not promoted; shared links open the browser |
  | Firebase, project `dzeroth-prod`, Android app, both | Google sign-in fails for everyone who installs from Play |
  | Firebase App Check, Play Integrity (SHA-256) | Requests from the app are not trusted |
  | `android_allowed_applications` in `terraform.tfvars` (SHA-1) | The Android API key works for any app |

- [ ] In Play Console, **App integrity**: link the `dzeroth-prod` Google Cloud project for Play Integrity.
- [ ] Promote the release to 10%, then 100%: [releases/README.md](../../releases/README.md). Only 100% puts the new web pages live.
- [ ] Open all four, signed out: `dzeroth.com/privacy.html`, `/terms.html`, `/delete-account.html`, `/child-safety.html`.
- [ ] Install from the internal test on a phone. Sign up by email and with Google, send a message, open a shared link, allow
      notifications.

## 4. Fill in the store page and the forms

- [ ] Store listing: [releases/play-store](../../releases/play-store/README.md).
- [ ] Every form under App content: [console-answers.md](../../releases/play-store/console-answers.md).
- [ ] Countries: India first. Plus has a price for India only.

## 5. Closed testing for 14 days

- [ ] Create a **Closed testing** track, add the testers' addresses, send the same file. Google reviews it first.
- [ ] Each tester opens the invitation link, joins and installs. **At least 12 must stay in for 14 days in a row.** If you drop below
      12, the count stops.
- [ ] Ask them for feedback and write down what you changed. Google asks about both when you apply.

## 6. Turn Plus on, during the 14 days

The steps are in [GOOGLE_PLAY_BILLING_SETUP.md](GOOGLE_PLAY_BILLING_SETUP.md). In short:

- [ ] Payments profile, with your tax and bank details.
- [ ] Subscription `plus`, base plan `monthly`, renewing, ₹99 for India including GST. IDs cannot be changed later.
- [ ] RevenueCat: add the Play app, connect it, import `plus:monthly`, attach `plus_access` and the `default` offering.
- [ ] Your own Google account under **Settings → License testing**. License testers can buy with a test card from a debug build that
      points at dev, installed by USB. [Google's page](https://developer.android.com/google/play/billing/test).
- [ ] Set the `PROD_REVENUECAT_…` variables and the three secrets, with `PROD_BILLING_PURCHASES_ENABLED=false`, and release.
- [ ] Open sales. `flag-ceiling.json` allows `PLUS_SALES` and `VERIFIED_TICKS` only for named people in prod. Name yourself first and make
      one real purchase, a cancellation and a refund. Raise the ceiling for everyone in its own pull request.
- [ ] Add the Plus block to the store text and change the answer about digital goods.

What Plus gives on the day it opens: posts of up to 15,000 characters, and articles. Scheduled posts and the teal tick join when
their flags may be on in prod. The app lists only what is on.

## 7. Go public

- [ ] **Apply for production access** on the dashboard. Google usually answers within 7 days.
- [ ] Release to 10% of people, wait two days, look at **Android vitals** and Crashlytics, then go to 100%.
- [ ] Write to the [waitlist](WAITLIST_LAUNCH.md).

## Google's rules this follows

Checked on 2027-01-01. Rules change, so open them again before you apply.

- [Testing rules for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111)
- [Child safety standards](https://support.google.com/googleplay/android-developer/answer/14747720)
- [Photo and video permissions](https://support.google.com/googleplay/android-developer/answer/14115180)
- [Subscriptions](https://support.google.com/googleplay/android-developer/answer/9900533)
- [Store pictures](https://support.google.com/googleplay/android-developer/answer/9866151)
