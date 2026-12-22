# Messages P0: exit pass

The code is `main` at `a2ad5ef`. The prod ceiling for groups (`GROUPS`, `GROUPS_RESET`, `GROUPS_OUTBOX` in `scripts/promotion/flag-ceiling.json`) stayed **off** for this pass. Every criterion below now passes. Raising the ceiling is a separate decision of the owner, in its own pull request.

## Criteria

| # | Criterion | State | Proof |
|---|---|---|---|
| 1 | No message lost or duplicated when the app is killed at any step, one-to-one and groups | Pass, by test and on phones | `encrypted_sender_test.dart` "the app is killed (P0.4)", `group_outbox_test.dart` "killed at every step", `groups_smoke_test.dart` airplane, kill and lost answers against the real API |
| 2 | A group with a bad commit recovers in `e2ee-smoke`, names the device, shows the notice on every device | Pass | `groups_smoke_test.dart` steps 4 to 6; `group_repair_screen_test.dart` |
| 3 | One corrupt outbox row does not stop the others | Pass | "one of five" in `encrypted_sender_test.dart` and `group_outbox_test.dart`; `outbox_quarantine_test.dart` |
| 4 | A group thread updates within one poll interval with push off | Pass, by test and on phones | `group_live_test.dart`, `group_poll_screen_test.dart`, `groups_smoke_test.dart` |
| 5 | A report verifies for an original and for each edit | Pass | `moderation/message_edits_test.go` "KeepsEveryVersion", `report_verify_test.go`, `message_edits_test.dart`, `vault_group_edits_test.dart` |
| 6 | Before and after measurements are recorded, none is worse | Pass, compiled and on a phone | `messages-speed-2026-12-22.md` and "First paint, compiled" below |
| 7 | Rust, Go and Flutter suites, `e2ee-smoke` and a two-phone pass are green | Pass | CI of pull requests 1462 (all suites, 28 jobs) and 1463 (Go and smoke). Both tested the exact files that were merged, and 1463 changed nothing in `app/` or `crypto/` |

**What the tests do not cover:** the smoke tests use a stand-in for the MLS engine and for the vault cipher. The real ones have their own tests, but a whole encrypted group on the real engine, on real phones, is covered by the pass below.

## First paint, compiled

One-to-one chats, the app compiled in profile mode as for a phone (Linux, on the cloud machine of the other measurements). Old and new code in turn, three rounds of 21 openings each, so 63 openings for every number.

| Messages in the chat | Median before P0.5 | Median after | p90 before | p90 after | Medians of the three rounds, before | after |
|---|---:|---:|---:|---:|---|---|
| 50 | 45.7 ms | 46.4 ms | 49.4 ms | 52.9 ms | 45.3, 44.9, 47.4 | 43.4, 46.4, 48.4 |
| 500 | 54.2 ms | 54.2 ms | 59.8 ms | 60.3 ms | 52.8, 54.6, 54.7 | 55.0, 52.1, 53.4 |
| 5,000 | 76.7 ms | 77.4 ms | 89.0 ms | 88.3 ms | 74.6, 73.5, 80.1 | 73.8, 76.3, 82.3 |

The two are level: the difference is under 1 ms, and rounds of the same code differ by 2 to 8 ms. The 0 to 20 ms of the debug runs do not show in compiled code. Both open the same number of rows (60, 151 and 551), so a real cipher costs both the same.

## Phone pass

About an hour. You need two Android phones (A and B) and two test accounts that follow each other. A third account in Chrome on `https://dzeroth-dev.web.app` makes the group more useful but is optional. Use dev and test accounts only.

### 0. Speed on a phone (first, because it removes the app)

Connect one phone with USB debugging. On Windows, use Git Bash.

> This replaces the Dzeroth app on that phone and removes it at the end, with the chats stored in it. Do not use a phone whose chats you want to keep.

```bash
scripts/bench-messages-phone.sh
```

Lock the screen timeout to 10 minutes or more first, and leave the phone alone while it runs. It builds the app twice, so the first round is slow. It ends with a short table.

**Pass:** at each size, the new median is no more than one frame (17 ms) above the old one.

### 1. Flags on dev

`feature_messaging`, `feature_e2ee_dm`, `feature_groups`, `feature_groups_outbox` and `feature_reports` must include all test accounts. `feature_groups_reset` may stay off: no step here can produce a bad commit. This only reads what dev runs now:

```bash
gcloud run services describe api --project dzeroth-dev --region asia-south1 --format=json | grep -A1 -E 'FEATURE_(MESSAGING|E2EE_DM|GROUPS|GROUPS_OUTBOX|REPORTS)(_ALLOWLIST)?"'
```

If one is missing, set it in your `terraform.tfvars` for **dev** (allowlist of at most 6 user ids), look at `terraform plan`, and apply it yourself.

### 2. The app

From `app/`:

```bash
flutter build apk --profile --dart-define=USE_EMULATORS=false --dart-define=FIREBASE_ENV=dev --dart-define=API_BASE_URL=https://dzeroth-dev.web.app/api
```

Install it on each phone (`DEVICE_ID` from `flutter devices`):

```bash
adb -s DEVICE_ID install -r build/app/outputs/flutter-apk/app-profile.apk
```

Sign in with email and password. If the install is refused because of a different signature, that phone has a store build: uninstall it first.

Unplug both phones now. Nothing below needs the cable.

### 3. Steps

Write pass or fail next to each. For a fail, note the time and take a screenshot.

**One-to-one (criteria 1 and 7)**

1. A writes to B, B answers. Both chats say they are encrypted, and the security codes are equal on both phones.
2. Send 10 messages each way, some at the same moment. Every one shows once, in the same order on both.
3. Reply, react, edit and unsend, from each side. The other phone shows the same. "Edited" is on the edited one.
4. A sends a photo. It opens on B.
5. Set a disappearing timer. Both phones show the change; turn it off again.
6. Type half a message, swipe the app away, open it. The text is still in the field.

**Airplane mode (criterion 1)**

7. A opens the one-to-one chat, goes back, and turns on airplane mode. Check that Wi-Fi is off too: some phones leave it on.
8. A sends 3 messages. Each shows at once as "Waiting to send".
9. Swipe the app away from the recent apps, then open it, still in airplane mode. The chat opens and the 3 messages are still waiting.
10. Turn airplane mode off. All 3 go out by themselves. B has each **once**, in order.
11. Again, but turn airplane mode off and swipe the app away within a second. Open it. B has each message once.

**Group (criteria 1, 4 and 7)**

12. A makes a group with B (and the Chrome account). All see it and can write; everyone reads everything.
13. Steps 2, 3, 5 and 6 in the group.
14. Steps 7 to 11 in the group. Open the group once before airplane mode.
15. On B, turn off the app's notifications in Android's settings, and open the group. A sends a message, waits 5 seconds, sends another. Each shows on B within about 5 seconds. (After half a minute without news B asks every 10 seconds, then more slowly, and stops after 5 minutes. A touch starts it again.)
16. B puts the app in the background. A sends a message. B comes back: it is there within about 2 seconds. Turn B's notifications on again.
17. With notifications on and the app closed on B, A sends a message. B gets a notification without the text.
18. A adds the third account, or removes and adds it again. It reads what is sent after that, not before. Someone leaves: the others can still write.

**Report (criterion 5)**

19. A sends a message and edits it twice. B reports it, one-to-one and in the group. Both are accepted. In the moderation console of the app (`/moderation`, with a staff account on dev), each report shows the original as verified and "edit 1 (verified)", "edit 2 (verified)".

**Look and feel (criterion 6)**

20. Open the longest chat 10 times, one-to-one and the group. The messages are there at once: no spinner, no jump, no empty flash. Scroll fast to the top and back: no stutter.

### 4. What the server saw

Logs Explorer, project `dzeroth-dev`, for the time of the pass:

```
resource.type="cloud_run_revision" (jsonPayload.message=~"^messaging_group_(commit_refused|bad_commit|rejoin|reset)$" OR jsonPayload.error_reason="STALE_EPOCH" OR jsonPayload.rate_limit="user")
```

**Pass:** no `messaging_group_bad_commit`, and no `messaging_group_commit_refused` with a `reason` other than `stale_epoch`. Single `stale_epoch` lines are normal when two people act at once. A `rate_limit` line on a read means that normal use meets the 30 a minute: write down which `rpc`.

## Result of the phone pass

2026-12-22: the owner ran the pass and reports that **all steps passed**. No numbers from the speed script, phone models or log output were handed over, so none are recorded here.
