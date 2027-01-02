# Documentation

| Folder | What is in it | Kept up to date? |
|---|---|---|
| [guides/](guides/) | How the system works and how to work on it | Yes. Update them with the code. |
| [design/](design/) | Why a feature works the way it does: rules, scoring, consent | Yes, while the feature exists |
| [runbooks/](runbooks/) | What to do when something happens, step by step | Yes. Alerts link to these files, so keep their names. |
| [audits/](audits/) | Dated reports: what was true on that day | No. Do not edit them; write a new one. |

Everything else you put in `docs/` stays on your machine: `.gitignore` leaves out all but these folders and this file.

The README in each code folder explains that folder. The header comment of each `.proto` file is the spec of its service.

## Guides

| Guide | Read it to |
|---|---|
| [architecture.md](guides/architecture.md) | understand how a request travels and which module owns what |
| [development.md](guides/development.md) | add an RPC, a flag, a collection or a screen; run the tests; know the rules |
| [debugging.md](guides/debugging.md) | find out why something does not work |
| [releasing.md](guides/releasing.md) | ship to dev and prod |

## Design notes

| Note | About |
|---|---|
| [ARTICLES.md](design/ARTICLES.md) | long-form articles |
| [AUTHENTICATION_DESIGN.md](design/AUTHENTICATION_DESIGN.md) | the welcome, sign-in and sign-up screens |
| [BEACONS.md](design/BEACONS.md) | plans (called beacons in the code) |
| [FULL_STORY.md](design/FULL_STORY.md) | context that people add to a post |
| [LOCATION.md](design/LOCATION.md) | the chosen area, and the consent behind it |
| [ON_DEVICE_SPEECH.md](design/ON_DEVICE_SPEECH.md) | speech to text on the device: voice messages, captions, dictation |
| [ON_DEVICE_TRANSLATION.md](design/ON_DEVICE_TRANSLATION.md) | the translation of what was said, with Google ML Kit |
| [RANKINGS.md](design/RANKINGS.md) | how a creator earns a place, and what stops cheating |
| [SUBSCRIPTIONS.md](design/SUBSCRIPTIONS.md) | what Plus gives, and how a purchase becomes a subscription |
| [creator-studio-follow-ups.md](design/creator-studio-follow-ups.md) | what Creator Studio still lacks |

## Runbooks

| When | Runbook |
|---|---|
| **Something is wrong now** | |
| The API is down, slow or answering errors | [api-outage.md](runbooks/api-outage.md) |
| A flood of traffic, or an unexpected budget email | [abuse-spike.md](runbooks/abuse-spike.md) |
| Background jobs fail or wait | [pubsub-dead-letters.md](runbooks/pubsub-dead-letters.md) |
| An encrypted group stops working | [group-encryption.md](runbooks/group-encryption.md) |
| Data has to come back | [firestore-restore.md](runbooks/firestore-restore.md) |
| A secret leaked or is due for a change | [secret-rotation.md](runbooks/secret-rotation.md) |
| A like, repost or share count is wrong | [engagement-counter-repair.md](runbooks/engagement-counter-repair.md) |
| A very popular account's counts lag | [hot-social-counters.md](runbooks/hot-social-counters.md) |
| **Running the product** | |
| Reports, staff roles and appeals | [moderation-staff-and-audit.md](runbooks/moderation-staff-and-audit.md) |
| Plus: switches, alerts and support | [PLUS_OPERATIONS.md](runbooks/PLUS_OPERATIONS.md) |
| Someone asks by email to delete their account | [account-deletion-requests.md](runbooks/account-deletion-requests.md) |
| The app waitlist | [WAITLIST_LAUNCH.md](runbooks/WAITLIST_LAUNCH.md) |
| App Check for Seed Studio | [seedstudio-app-check.md](runbooks/seedstudio-app-check.md) |
| The privacy policy page | [privacy-policy-maintainer-notes.md](runbooks/privacy-policy-maintainer-notes.md) |
| **Turning something on** | |
| The app on Google Play, from the first upload to the public release | [play-store-launch.md](runbooks/play-store-launch.md) |
| Sign-in hardening, then the sign-off | [auth-hardening-rollout.md](runbooks/auth-hardening-rollout.md), [auth-production-signoff.md](runbooks/auth-production-signoff.md) |
| Creator Insights | [creator-insights-rollout.md](runbooks/creator-insights-rollout.md) |
| Rankings | [rankings-release.md](runbooks/rankings-release.md) |
| Speech to text on the device, and its translation | [on-device-speech-rollout.md](runbooks/on-device-speech-rollout.md) |
| Deleting media nobody can see | [media-gc-rollout.md](runbooks/media-gc-rollout.md) |
| Subscriptions | [GOOGLE_PLAY_BILLING_SETUP.md](runbooks/GOOGLE_PLAY_BILLING_SETUP.md), [REVENUECAT_FLUTTER_SETUP.md](runbooks/REVENUECAT_FLUTTER_SETUP.md), [PREMIUM_SANDBOX_CHECKLIST.md](runbooks/PREMIUM_SANDBOX_CHECKLIST.md); the earlier rollout is in [REVENUECAT_DEV_ROLLOUT.md](runbooks/REVENUECAT_DEV_ROLLOUT.md) |
| Checks on real phones, with real people | [phone-and-people-test.md](runbooks/phone-and-people-test.md) |

## Audits

Each report describes one commit. Its paths and line numbers are right for that commit only.

| Report | Date |
|---|---|
| [Production readiness](audits/production-readiness-2026-12-30.md) | 2026-12-30 |
| [OWASP security review](audits/owasp-security-review-2026-12-28.md) | 2026-12-28 |
| [Full review of 25 areas](audits/2026-12-14-full-review/01-audit-index.md), with a [repository map](audits/2026-12-14-full-review/00-repo-map.md) and a [remediation roadmap](audits/2026-12-14-full-review/02-roadmap.md) | 2026-12-14 |
| [Client production roadmap](audits/production-roadmap-2026-12-10.md) (every item done) | 2026-12-10 |
| Repository audits: [first](audits/REPOSITORY_AUDIT_2026-11-23.md), [second](audits/REPOSITORY_AUDIT_2026-11-24.md) | 2026-11-23, 24 |

The other files in [audits/](audits/) cover one subject each: speed, encryption, location consent and screens. Raw benchmark
output is in [audits/data/](audits/data/).
