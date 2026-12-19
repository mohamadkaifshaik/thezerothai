# Phase 0 · Repository map and baseline

**14 December 2026 · [main at ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2)** · 4,801 tracked paths. Line ranges refer to this snapshot. Checks use an isolated Linux copy. Inventory decisions are recommendations for review. No behavior changes or Phase 1 defect claims.

## Architecture and ownership

| Boundary | Execution path and evidence |
|---|---|
| Web | Firebase Hosting serves the Flutter build (`firebase.json:9-12`). `app/web/index.html:77-79` loads FlutterFire configuration before the asynchronous loader. Path URLs are selected before bootstrap in `app/lib/main.dart:5-11`. |
| Android | `app/android/app/src/main/AndroidManifest.xml:19-40` launches `app/android/app/src/main/kotlin/com/dzeroth/dzeroth/MainActivity.kt:19-44`. This FlutterFragmentActivity owns engine wiring and handles cleanup and picture-in-picture lifecycle at lines 103-149. |
| iOS | `app/ios/Runner/AppDelegate.swift:4-21` forwards launch to Flutter and registers plugins and the video transcoder on implicit engine creation. Check native media behavior separately on each platform. |
| Shared Flutter client | All three enter `app/lib/main.dart:5-11`. `app/lib/app/bootstrap.dart:136-223` resolves configuration, Firebase, restored identity and local cache. Lines 268-304 coordinate telemetry and graph priming before the widget tree at 890-912. `app/lib/app/app_widget.dart:481-519` owns feature sessions and lines 1439-1456 attach routing and theme. Trace screens in app/lib/features through shared widgets, core/session, storage and network. |
| Contracts | proto/ is the source for both clients and handlers. `proto/buf.gen.yaml:13-27` pins protobuf and Connect outputs under backend/gen and app/lib/gen. Regenerate from schemas when changing contracts. |
| Go API | `backend/cmd/api/main.go:27-89` loads configuration, builds App Check and hands the handler to HTTP. `backend/internal/apiserver/apiserver.go:98-132` unifies production and test construction and opens Firestore. Domain implementations live in backend/internal and cross-cutting dependencies in backend/pkg/platform. |
| Other processes | `backend/cmd/media-screen/main.go:43-78` starts the screening service. `backend/cmd/opsctl/main.go:171-189` and lines 319-342 dispatch operator commands. `backend/cmd/seedrankings/main.go:20-39` starts the ranking seed utility. Keep these outside read-only test runs. |
| MLS | `crypto/dzmls/src/lib.rs:1-21` takes opaque state and requires callers to serialize mutations. Follow persistence through the app, with native bridge in `app/rust/src/lib.rs:1-16` and WASM worker boundary in `crypto/dzmls_web/src/lib.rs:1-13`. |
| Delivery and verification | `firebase.json:2-12` maps rules, indexes and hosting. infra/terraform separates modules from environments. `Makefile:119-159` defines fast checks, lines 162-187 emulator checks, 249-260 k6 scenarios and crypto tests. scripts/ci and scripts/promotion have isolated fixtures (`scripts/ci/run-fixture-tests.sh:12-33`). docs/ and releases/ contain supporting records. |

## Heavy files

Physical lines include comments and blanks. The first table ranks all tracked non-NUL files by line count. D counts occurrences of if, for, while, case, catch, except, elif, && and || in source after dropping comment lines and // tails. This lexical proxy can count strings, miss language constructs and overstate long files. It measures review effort, not cyclomatic complexity or observed failure rates. A dash means outside the source metric.

| Rank | File and inclusive lines | D | Decision | Reason, impact and action |
|---:|---|---:|---|---|
| 1 | `app/web/drift_worker.js:1-13440` | 4222 | Keep | Compiled worker. Local edits break reproducibility. Rebuild with the pinned Drift version (Makefile:275-279). |
| 2 | `app/lib/core/storage/app_database.g.dart:1-11916` | 605 | Keep | Generated Drift mapping. Change table definitions and regenerate to preserve schema alignment. |
| 3 | `app/lib/gen/dzeroth/messaging/v1/messaging.pb.dart:1-9975` | 348 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 4 | `backend/gen/dzeroth/messaging/v1/messaging.pb.go:1-8479` | 549 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 5 | `app/lib/core/vault/db/vault_database.g.dart:1-7638` | 418 | Keep | Generated Drift mapping. Change table definitions and regenerate to preserve schema alignment. |
| 6 | `app/test/features/messages/domain/e2ee/receiver/message_receiver_test.dart:1-7046` | 204 | Split by Responsibility | Replay and durable walks share setup. Split by receiver scenario with a shared fixture. |
| 7 | `app/test/features/messages/domain/e2ee/group_starter/group_starter_init_test.dart:1-4980` | 110 | Split by Responsibility | Device alerts and provisional starts share setup. Separate by transition to isolate failures. |
| 8 | `scripts/ci/timings/go-test-costs.tsv:1-4877` | — | Keep | Machine-readable shard input. Keep ordering reproducible through scripts/ci/refresh-timings.sh. |
| 9 | `app/lib/gen/google/protobuf/descriptor.pb.dart:1-4289` | 176 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 10 | `app/lib/gen/dzeroth/posts/v1/posts.pb.dart:1-4057` | 160 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 11 | `scripts/ci/timings/go-names.tsv:1-3960` | — | Keep | Machine-readable shard input. Keep ordering reproducible through scripts/ci/refresh-timings.sh. |
| 12 | `app/lib/gen/dzeroth/communities/v1/communities.pb.dart:1-3901` | 123 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 13 | `backend/gen/dzeroth/communities/v1/communities.pb.go:1-3817` | 210 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 14 | `backend/gen/dzeroth/posts/v1/posts.pb.go:1-3752` | 232 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 15 | `backend/gen/dzeroth/beacons/v1/beacons.pb.go:1-3688` | 210 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 16 | `app/lib/gen/dzeroth/beacons/v1/beacons.pb.dart:1-3546` | 121 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 17 | `app/lib/gen/dzeroth/identity/v1/identity.pb.dart:1-3345` | 113 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 18 | `backend/gen/dzeroth/moderation/v1/moderation.pb.go:1-3216` | 189 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 19 | `app/lib/gen/dzeroth/moderation/v1/moderation.pb.dart:1-3124` | 120 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |
| 20 | `app/lib/gen/dzeroth/messaging/v1/messaging.pbjson.dart:1-3045` | 0 | Keep | Generated wire representation. Manual changes would drift from the schema. Regenerate via Buf. |

### Application and tooling source

Two independent top twenties from 1858 candidates, shown once per file. L and C give physical line and D ranks respectively, with tracked path order breaking ties. Scope includes Go, Dart, Rust, Swift, Kotlin/KTS, shell, Python, JS/TS, Java, Objective-C .m, C++ .cpp and Ruby extensions. Excludes generated paths and headers, Drift worker, minified JS, test directories and suffixes, drivers, fixtures under testdata, e2e and loadtest. Review ranges span the complete file. The last column describes the structural reason, maintenance risk and proposed boundary.

| L | C | File and inclusive lines | D | Decision | Review rationale |
|---:|---:|---|---:|---|---|
| 1 | 10 | `app/lib/features/messages/groups/domain/group_crypto.dart:1-1786` | 199 | Split by Responsibility | Device addition, edits and welcome processing share state. Isolate welcome decoding and edit application behind one serialized owner. |
| 2 | 7 | `backend/pkg/platform/config/config.go:1-1705` | 221 | Split by Responsibility | One environment loader covers deployment and feature policy. Group validators by domain and retain final cross-field checks. |
| 3 | — | `app/lib/features/messages/data/messaging_repository.dart:1-1693` | 125 | Split by Responsibility | Thread refresh and deletion share request state. Separate pagination from mutations with shared invalidation. |
| 4 | — | `app/lib/features/posts/presentation/media_viewer/post_photo_screen.dart:1-1630` | 113 | Extract Shared Primitive | Zoom, paging and sheet navigation compete for gestures. Share dismissal and overlay behavior with the video viewer. |
| 5 | — | `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:1-1620` | 136 | Extract Shared Primitive | Feed movement, hold handling and controls interact. Reuse the viewer shell while keeping playback ownership local. |
| 6 | — | `app/lib/app/app_widget.dart:1-1559` | 126 | Split by Responsibility | Vault events, push routing and lifecycle all reach the root. Move subscriptions to session-scoped coordinators with one teardown. |
| 7 | 5 | `app/lib/features/messages/domain/e2ee/receiver/message_receiver_failures.dart:1-1522` | 234 | Split by Responsibility | Tombstones and retries share failure transitions. Separate classification from durable writes and test each transition. |
| 8 | 3 | `app/lib/features/posts/presentation/composer/post_sender.dart:1-1514` | 249 | Split by Responsibility | Attempt, storage and byte loading share job lifetime. Isolate persistence and media reads behind a single retry owner. |
| 9 | 19 | `app/lib/features/posts/presentation/composer/composer_screen.dart:1-1497` | 164 | Split by Responsibility | Draft loading, scheduling and text input share the screen. Move scheduling to a controller with explicit draft snapshots. |
| 10 | — | `app/lib/features/auth/presentation/widgets/auth_page_layout.dart:1-1426` | 25 | Keep | Sign-in and sign-up share a frame and desktop hero. Keep the common layout together and test both widths before splitting. |
| 11 | — | `app/lib/features/messages/presentation/widgets/message_bubble.dart:1-1377` | 117 | Split by Responsibility | Quotes, reporting and interactive text span multiple widgets. Separate text rendering from bubble actions to localize gesture tests. |
| 12 | 2 | `app/lib/features/messages/domain/e2ee/receiver/message_receiver_walks.dart:1-1357` | 259 | Split by Responsibility | Probe, release and page application mutate walk state. Extract page validation before the locked commit. |
| 13 | — | `app/lib/shared/widgets/post/media/post_media.dart:1-1355` | 88 | Split by Responsibility | Thumbnail selection and GIF lifecycle differ. Isolate animated tiles so static layouts need no playback state. |
| 14 | 8 | `app/lib/core/vault/vault_session.dart:1-1306` | 208 | Split by Responsibility | Startup, explicit wipe and cipher close are order-sensitive. Extract wipe policy while keeping session transitions serialized. |
| 15 | — | `app/lib/shared/widgets/post/card/post_card.dart:1-1281` | 123 | Extract Shared Primitive | Layout, media slots and impression tracking interact. Reuse an impression wrapper across card variants with stable identity. |
| 16 | — | `app/lib/features/media/presentation/widgets/video_editor.dart:1-1272` | 138 | Split by Responsibility | Range editing and caption controls depend on playback. Move panels into views driven by one edit model. |
| 17 | — | `app/lib/features/messages/presentation/recipient_picker_screen.dart:1-1225` | 74 | Split by Responsibility | Resolution errors and share results sit beside selection. Separate lookup state from result presentation. |
| 18 | — | `app/lib/features/profile/presentation/widgets/profile_header.dart:1-1200` | 68 | Extract Shared Primitive | Counts, links and metadata repeat header styling. Share accessible count links across header variants. |
| 19 | 15 | `app/lib/features/media/presentation/bloc/attachments_cubit.dart:1-1185` | 180 | Split by Responsibility | Photo and video rendering compete with reorder and retention. Extract render jobs keyed by attachment identity. |
| 20 | 4 | `app/lib/core/storage/session_memory_executor.dart:1-1160` | 242 | Split by Responsibility | SQL parsing, transactions and row operations share the fallback executor. Separate grammar from execution and compare with SQLite. |
| — | 1 | `backend/cmd/opsctl/main.go:1-979` | 274 | Split by Responsibility | Command dispatch, purge and export share a large switch. Group subcommands behind a common invocation context. |
| — | 6 | `app/lib/features/messages/presentation/bloc/thread_cubit.dart:1-1089` | 221 | Split by Responsibility | Loading, editing and request acceptance share thread state. Extract request actions with explicit refresh semantics. |
| — | 9 | `backend/internal/identity/service.go:1-1071` | 204 | Split by Responsibility | Profile caching, badges and account status share the service. Separate read assembly from account policy. |
| — | 11 | `backend/internal/posts/service_thread.go:1-965` | 196 | Split by Responsibility | Pagination and reply permissions intersect. Isolate visibility decisions and exercise them across pages. |
| — | 12 | `backend/internal/messaging/groups_service.go:1-798` | 193 | Extract Shared Primitive | Group administration and unsend share membership rules. Centralize authorization decisions across commands. |
| — | 13 | `app/lib/shared/widgets/post/media/feed_autoplay.dart:1-996` | 187 | Split by Responsibility | Background release and playback selection interact. Separate eligibility scoring from player leases. |
| — | 14 | `app/lib/features/messages/domain/e2ee/membership/membership_upkeep_reconcile.dart:1-903` | 186 | Split by Responsibility | Retry scheduling and membership comparison share reconciliation. Extract a deterministic desired-device diff. |
| — | 16 | `app/lib/shared/widgets/post/media/post_video.dart:1-939` | 180 | Extract Shared Primitive | Route following and player callbacks share disposal. Reuse a visibility listener with explicit unsubscribe. |
| — | 17 | `app/lib/features/posts/presentation/thread/thread_cubit.dart:1-892` | 175 | Split by Responsibility | Refresh, load-more and removals share reply state. Extract a deterministic page merge with removal tests. |
| — | 18 | `app/lib/features/messages/domain/e2ee/pipeline/e2ee_pipeline.dart:1-1116` | 171 | Split by Responsibility | Device readiness, pushes and shutdown converge. Separate event intake from session teardown. |
| — | 20 | `backend/internal/rankings/repo_firestore.go:1-779` | 163 | Split by Responsibility | Score streaming, snapshot removal and leases share one adapter. Separate rollup operations from profile reads. |

### How to trace a request

Start from a feature controller and its repository. Match the generated client imported by `app/lib/core/network/api_client.dart:1-25` to its proto service. Follow that RPC through `backend/internal/apiserver/chain.go:53-76` into the domain handler, service and repository. Check the reverse path through local stores and session reset wiring (`app/lib/app/session_wiring.dart:5-25`). This keeps server authorization, local visibility and UI recovery in the same review.

## Baseline health

**No failing tests reported by CI.** The clearest baseline risk is false confidence in passing widget tests. Two routing fixtures emit exceptions and six files report missed gestures. These observations concern test execution only.

### Evidence and reproducibility

- Ran checks against a disposable copy on Linux with Go 1.26.12, Buf 1.47.2, Rust 1.100.0 and Flutter 3.50.0. Writable temporary caches were necessary because the default home was read-only. Local passes with **0 warnings and 0 errors each** were `make fmt`, `make buf-check`, `cd backend && go mod download && go mod verify`, the ShellCheck command at `.github/workflows/ci.yml:873-875`, `actionlint`, `python3 scripts/crypto/check-advisory-policy.py` and `cd crypto && cargo fmt --check`. Local Buf compared main with itself. Actionlint was rerun after the ShellCheck binary finished extracting.
- `bash scripts/ci/run-fixture-tests.sh` produced **180 passed, 0 failed** for its CI suite and a passing production canary fixture. I stopped the remaining duplicate runs on the two-core host after verifying identical CI inputs. Local Go test and vet, Clippy, the complete fixture wrapper and Flutter dependency resolution did not finish. Initial Flutter analyze/test and race-test attempts failed before execution on the read-only home. No local pass is inferred for those checks.
- Full results below come from [CI run 49245100726](https://github.com/mohamadkaifshaik/thezerothai/actions/runs/49245100726). Verified with Git that the runner checkout `f72612fd88615b6d604d73467548f61674cccea2`, [PR #1371](https://github.com/mohamadkaifshaik/thezerothai/pull/1371) head `424adb84` and audited main all have tree `9f16b8e54227da84cbb2cefb633ce3f3b9f4e373`. This preserves the exact tracked inputs. External databases, caches and host conditions can change. Inspected 27 successful job logs, with 0 failed jobs and 1 skipped Android build. CI uses change groups (`.github/workflows/ci.yml:6-22`).

| CI check | Observed result |
|---|---|
| Go formatting, vet, golangci-lint, Buf lint and breaking checks | 0 reported code diagnostics. govulncheck reported 0 vulnerabilities and OSV reported 0 issues (`.github/workflows/ci.yml:102-170`). |
| Go race tests and Firebase emulator suite | 3/3 unit and 6/6 integration shards passed, 0 failures. Statement coverage was 90.0% for pkg/platform, 88.0% for internal and 88.4% for internal/media. The logs give package and shard results, so no individual test count is inferred. The two-user, three-device encrypted messaging smoke passed. |
| Flutter analysis and Firebase loader policy | Analyzer reported 0 issues. CSP loader hash check passed (`Makefile:143-149`). |
| Flutter tests | **23,103 passed, 320 skipped, 0 failed**. Passed/skipped in shard order 0–5 were 3,894/64, 3,798/62, 4,063/0, 3,845/44, 3,757/78 and 3,746/72. Skipped cases remain unverified. |
| Rust and browser | rustfmt and Clippy passed. cargo-deny passed advisory, ban, license and source checks for both graphs. Host dzmls summaries total 123 passed, Chrome binding summaries 6 passed, 0 failed or ignored. Web worker integration and vault JS/WASM jobs passed (`.github/workflows/ci.yml:331-342`). |
| CI and release fixtures | ShellCheck and actionlint passed. Promotion 150, promote-dev 155 and CI 180 passed, 0 failed. Production canary fixture and flag registry passed. |
| Unmeasured | No native iOS build, Android device run, physical device UX assessment or k6 load run is claimed. The Android build was skipped. Browser crypto checks cover specific integrations only. |

### Diagnostics behind the green run

After removing the runner timestamp, 13 lines begin with Warning: (case insensitive), 2 with Error:, 11 with the GitHub warning annotation prefix and 0 with the GitHub error annotation prefix. Another 64 lines contain DeprecationWarning:. These are log occurrence counts, including repeats. Flutter also printed 13 caught-exception banners. The 2 Error lines belong to the provider reports below.

| Source and count | Cause and impact | Concrete follow-up |
|---|---|---|
| `app/test/core/router/routes/app_router_follow_requests_test.dart:82-110` · 10 TypeErrors | The mock stubs the list call but returns null for the boolean read at `app/lib/core/widgets/shell/app_drawer.dart:650-656`. The fixture consumes exceptions, allowing a route assertion despite a broken account chip. | Stub followRequestsUnavailable for both outcomes, provide landing dependencies and assert no exception after pumping. |
| `app/test/core/router/routes/app_router_drafts_test.dart:118-130` and `app/test/core/router/routes/app_router_drafts_test.dart:423-441` · 2 provider exceptions and 1 scheduler error | The redirect builds Home without TimelineRepository. The read at `app/lib/features/home/presentation/home_screen.dart:133-142` fails during TimelineCubit creation. Draining exceptions masks a broken destination. | Supply a fake timeline and required Home dependencies, assert the destination builds and remove blanket drains. |
| `app/test/features/profile/presentation/screens/profile_edit_screens_test.dart:440-451` · 1 missed tap | Cancel misses its target during a pending save. An unchanged screen cannot establish that cancellation is disabled. | Assert the disabled button state directly and verify completion. |
| `app/test/features/notifications/presentation/notifications_screen_test.dart:902-910` · 2 missed taps | Plans is outside the test viewport at enlarged text size. Selection can go untested. | Scroll the tab into view and verify the selected tab changed. |
| `app/test/features/communities/presentation/screens/communities_inner_restyle_test.dart:600-607` · 1 missed tap | Add a rule falls below the RTL viewport. Checking for exceptions alone can pass without opening the editor. | Reveal the control, tap its hit-testable finder and assert editor visibility. |
| `app/test/features/messages/presentation/e2ee/encrypted_report_test.dart:345-353` · 2 missed long presses | Bubble and system row gestures miss. Negative report assertions can pass without a gesture reaching the row. | Bring each row into view and use a positive control for the menu path. |
| `app/test/features/auth/presentation/auth_screens_layout_test.dart:695-703` · 1 missed tap | Light text misses hit testing. The saved value alone does not establish the intended gesture target. | Start from another mode and tap the visible menu control, then verify the transition. |
| `app/test/features/messages/presentation/screens/share_post_picker_test.dart:401-412` · 4 missed taps | The User 1 label misses the intended target across variants. Subsequent checks may exercise unchanged state. | Locate the enabled recipient row, reveal it and assert selection after tapping. |
| `crypto/Cargo.toml:7-12` and `.github/workflows/ci.yml:334-342` · 2 wasm-bindgen warnings | Binding generation reports missing target_features metadata, limiting feature detection. Release stripping is a candidate cause only. | Compare emitted sections before and after stripping. Preserve metadata through binding generation and rerun browser checks. |
| `.github/actions/setup-flutter/action.yml:18-20`, `.github/actions/setup-flutter/action.yml:48-50`, `.github/workflows/ci.yml:119-121` · 11 Node 20 annotations | Runner forces older actions onto Node 24. Compatibility depends on runner behavior. | Update affected pins to tested Node 24 versions and check cold and warm cache runs. Trace the separate repeated deprecation messages to their upstream actions before assigning fixes. |

## Proposed Phase 1 queue

Order follows prerequisites, then concentration of state transitions, then individual product flows. Each row is a separate review gate. The scope includes the matching contract, client, server, tests and platform adapters where applicable. For each row check reliability, Web/iOS/Android behavior, UX and maintainability. Record observed issues with narrow line ranges, root cause, effect and a verifiable fix.

| Order | Module | First scenario to trace |
|---:|---|---|
| 1 | Startup and session ownership | Cold launch → restore → account switch during startup → sign-out. Begin with bootstrap, app_widget and session_wiring. |
| 2 | Authentication, onboarding and identity | Expired credentials, interrupted signup, reauthentication and waitlist routing. |
| 3 | API transport and platform middleware | Compare token refresh, errors, rate limits, idempotency and cancellation across Connect transports. |
| 4 | Storage and offline recovery | Compare Drift, web worker and last-resort memory queries through migration and account changes. |
| 5 | Vault, device keys and crypto adapters | Unlock, loss, revocation and serialized state commits on native and WASM. |
| 6 | Encrypted send and receive | Trace one delayed message through retry, replay, durable walks and restart. |
| 7 | Group membership | Join, change devices and leave during reconciliation. |
| 8 | Inbox, threads and realtime | Reconcile pagination, push, unread state, edits, requests and reconnect. |
| 9 | Navigation and shared UI | Deep links, browser history, back gestures, focus, text scale, safe areas and shell breakpoints. |
| 10 | Media capture and processing | Interrupt editing, upload, screening, transcoding and cleanup. |
| 11 | Media presentation | Scroll autoplay into fullscreen, background, PiP and back on constrained networks. |
| 12 | Composition and publishing | Restart drafts, schedule, cancel and retry a send without duplicating posts. |
| 13 | Posts, threads and engagement | Refresh replies during optimistic reactions, polls and bookmark changes. |
| 14 | Timeline and home | Merge refresh, paging and removals while offline. |
| 15 | Profile, graph and lists | Verify public IDs, follow requests and visibility after blocking. |
| 16 | Communities | Change roles or membership while viewing private content. |
| 17 | Notifications | Reconcile permissions, device tokens, badge counts and tap routing. |
| 18 | Search and web previews | Compare index freshness, restricted results and shared links. |
| 19 | Articles and stories | Resume long-form drafts and expire stories while visible. |
| 20 | Location and beacons | Deny or revoke location access during discovery and cancellation. |
| 21 | Rankings and creator surfaces | Compare snapshots, rollups and insights across date boundaries. |
| 22 | Premium and billing | Restore purchases and reconcile delayed entitlement changes. |
| 23 | Moderation and reporting | Check report state and restricted content after a policy change. |
| 24 | Settings, privacy and account lifecycle | Trace consent, telemetry, export, deletion and interrupted cleanup. |
| 25 | Operations and delivery | Review configuration, outbox, scheduled work, opsctl, Firebase, Terraform, CI and performance gates. |

**Approval required.** Confirm or reorder the queue before starting module 1. No remediation is authorized by this inventory.
