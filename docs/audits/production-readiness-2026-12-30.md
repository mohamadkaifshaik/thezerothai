# Production readiness, 30 December 2026

**The code is close to production grade. What holds v1.0.0 back is mostly release work and settings, not code.** The
interface and the API had small defects, which are fixed. The architecture suits a launch in one city or a few. Six items
should be settled before the release; the rest depend on growth.

How this was checked: the app was built and run in Chromium against the real API on the Firebase emulators, with the flags
production may turn on. Seven accounts were seeded through the API. About 75 screenshots of some 30 pages were looked at:
phone (320 and 390 px), tablet (820 px) and desktop (1440 px), light and dark, and eight pages with the API unreachable. The
backend was scanned (govulncheck: nothing found; 17 linters beyond the ones CI runs), its riskiest paths were read, and so was
the API's own log of the session. It is a sample, not a line-by-line review.

## 1. Interface

It holds up. The eight pages tried without a connection each said so and offered Retry, or showed what they had saved. Long
names fit at 320 px, most tap areas are 48 px and controls have names for screen readers.

| Fixed | What people saw |
| --- | --- |
| Reposts had no counts | A reposted post showed no likes or reposts for up to 30 seconds |
| Delete account | "The plans you host" never said how many: the app sent an id the server refuses |
| Screen reader | A quoted post said "with 1 photos", for a video too |
| Public pages | "1 Reposts", "0 Replies", the minute someone joined, and no heading on post and profile pages |

Left for you to decide, all small:

- **Two reply counts on one page.** A post can say "1 reply" above the heading "2 replies". The first counts direct replies,
  the second everything listed. Pick one meaning.
- **Two looks for one error.** Plans and Rankings show a teal icon with a filled Retry; other screens a red one with an outline.
- **A profile opened from a link has no Back button** on a phone. A post has one.
- **The 404 page drops the navigation** on desktop.

## 2. Backend

No serious defect was found. Routes are closed by default, the queries that were read have limits, swallowed errors turned out to
be deliberate and explained, and shutdown is orderly. In the session the API logged no warning or error.

| Fixed | Effect |
| --- | --- |
| Sixth device | An account at its limit of 5 devices sent a refused request at every start, and the app reported each one as an unexpected error |
| Link cards | The same wrong plurals as on the public pages, in the text WhatsApp and Google show |
| Dev deploys (#1633) | #1627 made scheduling a Plus ability, and the deploy's own check schedules a post as a Free account. Every dev deploy stopped there; the version before kept serving. Production's release check uses the same script |

**Unfinished: the "Calm digest".** The server keeps a daily or weekly choice and counts who chose it, but nothing sends a digest
(`backend/internal/notifications/digest.go`). No screen offers it today. Build it or remove it before
`ETHICAL_ENGAGEMENT` is turned on.

## 3. Architecture

One Go service, Firestore, Pub/Sub and a Flutter client is the right shape for this stage. Module boundaries are real and
tested. **Do not split it into services now.** The improvements needed, in order:

### Before v1.0.0

| # | Improve | Why | What to do |
| --- | --- | --- | --- |
| 1 | **Release size** | Production runs v0.5.0, more than 470 commits behind `main`. A failure would be hard to trace, and v0.5.0 is below two rollback floors | Release with new features off, then turn them on one at a time. After that, release every week or two |
| 2 | **App Check is only watching** | The default is `monitor`, so a script can call the API as if it were the app | Follow the sign-off runbook: dev first, 7 clean days, then `enforce` |
| 3 | **Infrastructure changes merge unseen** | The Terraform `plan` jobs pass by skipping: their login is not set up. Production's values live only in a file outside the repository | Add the read-only plan login. Keep the non-secret values in a private, reviewed place |
| 4 | **No test on real infrastructure under load** | Load tests run on emulators only, and their guide says the timings are indicative | Run the existing scenarios once against dev, up to the 6-instance ceiling, and write down the breaking point |
| 5 | **Restoring data has not been rehearsed** | The runbook is good, but it records no practice run or duration | Rehearse it on dev and note how long it takes |
| 6 | **Nobody has to review a change** | The rules for `main` ask for 0 approvals, and code owners are not enforced | Require your approval at least for workflows, Terraform, flag ceilings, `privacy.html` and `terms.html` |

### As you grow

| # | Improve | Sign that it is time | What to do |
| --- | --- | --- | --- |
| 7 | **Search** | People cannot find each other by name, or posts by a word. Search knows handle prefixes and exact hashtags only | Add a search index fed from the existing outbox. This is the gap people will notice first |
| 8 | **Home feed** | It is built when read: someone following 5,000 people costs up to 167 queries on a cold open | Keep it while most people follow a few hundred. Later, store a ready-made feed for heavy followers |
| 9 | **Rate limits** | They live in each instance's memory, so 6 instances allow up to 6 times the limit, and a restart resets the daily caps kept there | Move the costly ones (sign-up, search, media, key claims) to a shared store |
| 10 | **Message delivery** | Chats use push and polling. The realtime socket is built but off, and lacks delivery across instances | Finish it or delete it. Until then it is code to maintain for nothing |
| 11 | **One region, one project** | Everything, backups included, is in one Google Cloud project; the API runs only in Mumbai | Copy a regular export to a second project, so losing the account does not lose the data |
| 12 | **Traffic floods** | The API is public, with limits inside the app only. A flood still starts instances and costs money | Put a load balancer with Cloud Armor in front once there is something to protect |
| 13 | **iPhone** | There is no encryption engine on iOS, so it cannot be released, while the landing page says it is coming soon | Decide whether to build it, or say "Android first" |

### Keeping the code easy to change

| # | Improve | Why |
| --- | --- | --- |
| 14 | **Retire old flags** | 96 flags, each in config, Terraform (twice) and the ceilings. Give each an owner and a removal date once it is on for everyone |
| 15 | **Split the wiring** | `build()` in `apiserver.go` is over 800 lines and `config.go` almost 2,000. Let each module build itself |
| 16 | **One owner for `users`** | Billing writes fields of `users/{uid}` directly. Send it through the identity module |
| 17 | **First load on the web** | About 5.4 MB compressed (2.9 app, 2.1 drawing engine, 0.4 fonts). Slow on a weak phone connection; the landing page is light, so this matters after sign-in |
| 18 | **Profile builds** | A FlutterFire bug stops web *profile* builds at "We couldn't confirm your session yet". Release builds are fine (checked). Do not measure speed in profile mode on the web until it is fixed upstream |

## 4. Not checked

- The real Google Cloud projects, production's settings, and a Terraform plan.
- A phone. The Android build runs in CI; nothing here was tried on a device.
- An encrypted chat between two people by hand. CI runs that journey on every relevant change.
- Buying Plus. It needs the store and a real receipt.
