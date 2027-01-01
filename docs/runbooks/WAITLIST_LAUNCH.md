# App waitlist and launch notices

The landing page (`app/web/landing.html`) collects pre-launch signups for the Android and iPhone apps. This runbook
says where they are stored, what protects the endpoint, and how to send the launch emails at no cost.

## How a signup is stored

- The form posts JSON to `/api/waitlist`. Firebase Hosting rewrites `/api/**` to the Cloud Run `api` service, which
  serves it as the public route `/waitlist` (`backend/internal/waitlist`, listed in `publicRoutes`).
- One Firestore document per email in the `waitlist` collection. The document id is `e_` + SHA-256 of the lowercased
  address, so a repeat signup never creates a duplicate. Fields: `email`, `platform` (`android`, `ios` or `both`),
  `source` (which button: `hero_play`, `hero_appstore`, `download`, `nav`, `footer`, ...), `status`
  (`subscribed` or `notified`), `createdAt`, `updatedAt`, `notifiedAndroidAt`, `notifiedIOSAt`.
- A second signup with the same email widens the platform to `both` when it differs. Nothing else changes, and the
  answer is the one a new address gets (`subscribed`), so nobody can use the form to check who is on the list.
- The entry has no uid and is not linked to an account, so it is not part of the account export or erasure. An
  unsubscribe or erasure request is served by `opsctl waitlist remove`.

## Protection

Exact `Origin` check (the public web origin, its `www.` twin, `<project>.web.app` and `<project>.firebaseapp.com`),
JSON only, 2 KB body cap, unknown fields rejected, a hidden honeypot field (answered like a success, stored nowhere),
per-IP limits (10 per 10 minutes, 60 per day), a per-instance cap of 600 signups an hour, and the existing pre-auth
per-IP flood limit in front of every route. Writes stay far inside the Firestore free tier (20,000 writes a day).

## Cost

Zero. It runs on the existing Cloud Run service (scales to zero) and Firestore free tier. No email service is used:
the launch emails are sent from the founder's mailbox (below).

## When a store listing goes live

Run against prod with Application Default Credentials (`gcloud auth application-default login`). Commands that write
ask you to type the project id.

```sh
cd backend
go run ./cmd/opsctl waitlist counts --project dzeroth-prod
go run ./cmd/opsctl waitlist export --project dzeroth-prod --store android --out android-launch.csv
```

`export` lists everyone who asked for that store (`android` or `both`) and has not had its notice yet, oldest first.
It refuses to overwrite an existing file. The CSV holds email addresses: keep it out of the repository and delete it
when you are done. An address that starts with `=`, `+`, `-` or `@` is written with an apostrophe in front, so that a
spreadsheet shows it as text instead of running it as a formula. Leave it there: `mark-notified` reads it back.

Send the email with a free mail merge from the mailbox that owns privacy@ (for example Gmail with a mail-merge add-on,
within Gmail's daily sending limit; split the CSV across days if needed). Use BCC or one message per person, never a
visible list. Include how to be removed: reply or write to privacy@dzeroth.com.

Then record who was sent the notice, so a later export does not include them again:

```sh
go run ./cmd/opsctl waitlist mark-notified --project dzeroth-prod --store android --in android-launch.csv --dry-run
go run ./cmd/opsctl waitlist mark-notified --project dzeroth-prod --store android --in android-launch.csv
```

Repeat with `--store ios` for the App Store. A `both` subscriber gets each notice once and becomes `notified` after
the second.

When the store links exist, add the official Google Play and App Store badges (each has its own badge guidelines) to
the hero of `landing.html`, linked to the listings, and change
"Android comes first" in the waitlist section.

## Removal requests

```sh
go run ./cmd/opsctl waitlist remove --project dzeroth-prod --email person@example.com
```

The audit line prints the document id, never the address.
