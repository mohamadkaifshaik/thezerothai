# Phase 2 · Master remediation roadmap

**Start with [T01](#t01).** When authentication is slow, the app must preserve pending work while preventing reads under an uncertain identity. Prove that invariant before changing account transitions. The first four tasks address every critical finding.

[Audit index](01-audit-index.md) · [Repository map and baseline](00-repo-map.md) · [Audited tree](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · 14 December 2026

## Priorities and sequencing

| Priority | Findings | Planned PRs | Scope |
|---|---:|---:|---|
| P0 | 4 | 4 | Data loss, account isolation and durable publishing |
| P1 | 37 | 36 | Core flows, visible state, responsiveness and platform parity |
| P2 | 15 | 36 | Narrower correctness issues, file splits and shared UI |
| P3 | 3 | 5 | Observability, CI and performance budgets |
| **Total** | **59** | **81** | **25 modules** |

The 57 primary fixes cover all findings. T33 and T34 each combine two findings with the same state owner. T39 checks a billing prerequisite. T56–T76 isolate 21 structural changes from the behavior fixes. T78 and T80 follow up on monitoring and CI. These are proposed changes. No implementation or platform verification is claimed here.

**Order matters.** T38 is a P2 prerequisite brought forward for billing. Preserve old clients through T39–T40. If a provider cannot identify a terminal unpaid attempt, retain the guard and provide recheck and support. T21 covers the existing iOS limitation. Enabling native iOS MLS remains contingent on a working adapter, storage parity and device tests. T56–T76 follow the hand-maintained and test inventories. Keep generated files, timings and the shared auth page layout intact except for explicit generator output in T39.

## Execution batches

Each row below is a sequence of individually reviewable PRs. Select a task ID to open its file list and acceptance checks.

| Batch | Tasks |
|---|---|
| Critical ownership and publication | [T01](#t01) · [T02](#t02) · [T03](#t03) · [T04](#t04) |
| Session transitions and launch | [T05](#t05) · [T06](#t06) · [T07](#t07) · [T08](#t08) · [T09](#t09) · [T10](#t10) · [T11](#t11) · [T12](#t12) · [T13](#t13) · [T14](#t14) |
| Persistence and account recovery | [T15](#t15) · [T16](#t16) · [T17](#t17) · [T18](#t18) · [T19](#t19) |
| Messaging and device capabilities | [T20](#t20) · [T21](#t21) · [T22](#t22) · [T23](#t23) · [T24](#t24) |
| Navigation, media and social state | [T25](#t25) · [T26](#t26) · [T27](#t27) · [T28](#t28) · [T29](#t29) · [T30](#t30) · [T31](#t31) · [T32](#t32) |
| Search, location, billing and moderation | [T33](#t33) · [T34](#t34) · [T35](#t35) · [T36](#t36) · [T37](#t37) · [T38](#t38) · [T39](#t39) · [T40](#t40) · [T41](#t41) |
| Lifecycle, retry and state consistency | [T42](#t42) · [T43](#t43) · [T44](#t44) · [T45](#t45) · [T46](#t46) · [T47](#t47) · [T48](#t48) · [T49](#t49) · [T50](#t50) · [T51](#t51) · [T52](#t52) · [T53](#t53) · [T54](#t54) · [T55](#t55) |
| Test fixtures and structural changes | [T56](#t56) · [T57](#t57) · [T58](#t58) · [T59](#t59) · [T60](#t60) · [T61](#t61) · [T62](#t62) · [T63](#t63) · [T64](#t64) · [T65](#t65) · [T66](#t66) |
| Shared controls and storage boundaries | [T67](#t67) · [T68](#t68) · [T69](#t69) · [T70](#t70) · [T71](#t71) · [T72](#t72) · [T73](#t73) · [T74](#t74) · [T75](#t75) · [T76](#t76) |
| Delivery, observability and test quality | [T77](#t77) · [T78](#t78) · [T79](#t79) · [T80](#t80) · [T81](#t81) |

## Working agreement for Phase 3

- **One task per approval.** Announce the task and files, reproduce the issue with a failing regression test or a characterization test for refactors, make the smallest change, run the listed checks and report results before the next sign-off. A task referencing a previous finding depends on that fix.
- **Risk** describes change impact. High touches identity, durable state, access or critical lifecycle. Medium changes shared behavior. Low is bounded presentation, fixtures or measurement. Each task names its affected surface. The finding link supplies the original cause and detailed trace. Source ranges refer to the audited tree.
- **Paths and commands** are relative to the repository root. New files are marked on their first introduction. Use the pinned toolchain and run `(cd app && flutter pub get --enforce-lockfile)` before Flutter checks. For every Flutter change also run `(cd app && dart analyze lib test)`. For Go run `make fmt && make vet`. Finish with `git diff --check`. Require zero new diagnostics, unexpected skips or failures. Regenerate bindings only through the repository generator.
- **Manual acceptance** applies the stated pass condition to each platform scenario. Use test accounts A and B and controllable delays or failures in a disposable environment. Use a narrow and wide Web window, iOS with safe areas and Android with system navigation. Check focus, back behavior and visible retry state at enlarged text. Record browser or device, build, observed result and any untested path. Server and test-only work uses the platform steps as smoke checks. No production data, charges or deployments.
- **Rollback** keeps each numbered change in a separate commit. Revert dependent changes first and rerun the affected checks. For P0, stop rollout and isolate unverified caches or suspend retries before rolling back. Never wipe queued work as a rollback. Keep billing fields additive, roll clients back first and retain server compatibility. Apply no monitoring changes during validation. A failed refactor must leave the earlier regression tests in place.

## Finding lookup

| Module | Finding → task |
|---|---|
| [1 · Startup and session ownership](01-audit-startup-session.md) | S1 → [T01](#t01) · S2 → [T02](#t02) · S3 → [T03](#t03) · S4 → [T06](#t06) · S5 → [T08](#t08) · S6 → [T07](#t07) · S7 → [T05](#t05) · S8 → [T12](#t12) · S9 → [T43](#t43) · S10 → [T44](#t44) · S11 → [T13](#t13) · S12 → [T45](#t45) |
| [2 · Authentication, onboarding and identity](01-audit-authentication.md) | 2.1 → [T11](#t11) · 2.2 → [T10](#t10) |
| [3 · API transport and platform middleware](01-audit-api-transport.md) | 3.1 → [T14](#t14) · 3.2 → [T46](#t46) |
| [4 · Storage and offline recovery](01-audit-storage.md) | 4.1 → [T16](#t16) · 4.2 → [T15](#t15) |
| [5 · Vault, device keys and crypto adapters](01-audit-vault-keys.md) | 5.1 → [T20](#t20) · 5.2 → [T21](#t21) |
| [6 · Encrypted send and receive](01-audit-encrypted-messaging.md) | 6.1 → [T22](#t22) |
| [7 · Group membership](01-audit-group-membership.md) | 7.1 → [T23](#t23) · 7.2 → [T42](#t42) |
| [8 · Inbox, threads and realtime](01-audit-inbox-realtime.md) | 8.1 → [T24](#t24) · 8.2 → [T47](#t47) |
| [9 · Navigation and shared UI](01-audit-navigation.md) | 9.1 → [T25](#t25) |
| [10 · Media capture and processing](01-audit-media-processing.md) | 10.1 → [T26](#t26) |
| [11 · Media presentation](01-audit-media-presentation.md) | 11.1 → [T27](#t27) · 11.2 → [T48](#t48) |
| [12 · Composition and publishing](01-audit-composition.md) | 12.1 → [T04](#t04) · 12.2 → [T17](#t17) |
| [13 · Posts, threads and engagement](01-audit-threads-engagement.md) | 13.1 → [T28](#t28) |
| [14 · Timeline and home](01-audit-timeline-home.md) | 14.1 → [T29](#t29) · 14.2 → [T49](#t49) |
| [15 · Profile, graph and lists](01-audit-profile-graph-lists.md) | 15.1 → [T30](#t30) · 15.2 → [T50](#t50) |
| [16 · Communities](01-audit-communities.md) | 16.1 → [T31](#t31) · 16.2 → [T51](#t51) |
| [17 · Notifications](01-audit-notifications.md) | 17.1 → [T09](#t09) · 17.2 → [T32](#t32) |
| [18 · Search and web previews](01-audit-search-previews.md) | 18.1 → [T33](#t33) · 18.2 → [T33](#t33) |
| [19 · Articles and stories](01-audit-articles-stories.md) | 19.1 → [T34](#t34) · 19.2 → [T52](#t52) · 19.3 → [T34](#t34) |
| [20 · Location and beacons](01-audit-location-beacons.md) | 20.1 → [T35](#t35) · 20.2 → [T36](#t36) |
| [21 · Rankings and creator surfaces](01-audit-rankings-creator.md) | 21.1 → [T37](#t37) · 21.2 → [T53](#t53) |
| [22 · Premium and billing](01-audit-premium-billing.md) | 22.1 → [T40](#t40) · 22.2 → [T38](#t38) |
| [23 · Moderation and reporting](01-audit-moderation-reporting.md) | 23.1 → [T41](#t41) · 23.2 → [T54](#t54) |
| [24 · Settings, privacy and account lifecycle](01-audit-privacy-account.md) | 24.1 → [T19](#t19) · 24.2 → [T18](#t18) · 24.3 → [T55](#t55) |
| [25 · Operations and delivery](01-audit-operations-delivery.md) | 25.1 → [T77](#t77) · 25.2 → [T79](#t79) · 25.3 → [T81](#t81) |

## Critical ownership and publication

<a id="t01"></a>

### T01 · P0 · Preserve queued work during uncertain restore

**High risk** · Cold launch, every disk-backed draft and cached owner

[S1](01-audit-startup-session.md) `app/lib/app/restored_session.dart:3-23`

Keep persistent reads and writes closed on timeout or error. Retry the authoritative lookup. Seed A with a queued photo, delay beyond five seconds, then return A, B or confirmed null. Only A can resume that queue. Confirm B and definitive sign-out clear the previous owner’s rows while an unresolved lookup never triggers a wipe.

- **Change** `app/lib/app/restored_session.dart`, `app/lib/app/bootstrap.dart`, `app/lib/core/storage/cache_database_open.dart`
- **Tests** `app/test/app/restored_session_test.dart`, `app/test/core/storage/cache_database_open_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/restored_session_test.dart test/core/storage/cache_database_open_test.dart)`
- **Web** Reload offline and reconnect as A.
- **iOS** Cold launch with delayed auth, then resume.
- **Android** Kill and reopen with a queued photo, then switch to B.

<a id="t02"></a>

### T02 · P0 · Require a successful cache claim before onboarding

**High risk** · Live switches, verification and onboarding reads

[S2](01-audit-startup-session.md) `app/lib/app/session_wiring.dart:435-454`

Separate queue recovery from each claim result. Fail both claim and fallback wipe with readable A rows. B must see a retry screen, zero rows and zero onboarding events until one successful stamped claim. Include verification upgrades.

- **Change** `app/lib/app/session_wiring.dart`, `app/lib/core/storage/app_database.dart`, `app/lib/app/app_widget.dart`
- **Tests** `app/test/app/auth_session_bridge_test.dart`, `app/test/app/session_wiring_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/auth_session_bridge_test.dart test/app/session_wiring_test.dart)`
- **Web** Switch tabs while writes fail.
- **iOS** Resume mid-switch with storage unavailable.
- **Android** Repeat switch under low storage and retry.

<a id="t03"></a>

### T03 · P0 · Bind primed relationships to the live owner

**High risk** · Profile and feed relationship badges

[S3](01-audit-startup-session.md) `app/lib/app/bootstrap.dart:292-304`

After S2, key priming by owner and transition. Delay A’s prime through first live B or null. Fetch overlapping IDs for B before display. Preserve the warm hit only for unchanged A.

- **Change** `app/lib/app/bootstrap.dart`, `app/lib/app/app_widget.dart`, `app/lib/features/graph/data/graph_repository.dart`, `app/lib/app/session_wiring.dart`
- **Tests** `app/test/features/graph/data/graph_repository_test.dart`, `app/test/app/auth_session_bridge_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/graph/data/graph_repository_test.dart test/app/auth_session_bridge_test.dart)`
- **Web** Change account in another tab during launch.
- **iOS** Resume into B’s profile.
- **Android** Cold launch after account replacement.

<a id="t04"></a>

### T04 · P0 · Stop durable retries when the attempt marker fails

**High risk** · Saved, scheduled and retried posts

[12.1](01-audit-composition.md) `app/lib/features/posts/presentation/composer/post_sender.dart:883-912`

Propagate the individual persistence error while keeping the queue usable. Fail the marker write, assert zero CreatePost calls, recover and retry with one stable key. Restart after acceptance and reconcile without a second post.

- **Change** `app/lib/features/posts/presentation/composer/post_sender.dart`, `app/lib/features/posts/data/unsent_posts_store.dart`
- **Tests** `app/test/features/posts/presentation/composer/post_sender_offline_test.dart`, `app/test/features/posts/presentation/composer/post_sender_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/composer/post_sender_offline_test.dart test/features/posts/presentation/composer/post_sender_test.dart)`
- **Web** Reload immediately after acceptance.
- **iOS** Force quit during a scheduled retry.
- **Android** Fill storage, retry, free space and reopen.

## Session transitions and launch

<a id="t05"></a>

### T05 · P1 · Reject late work even when the UID repeats

**High risk** · Onboarding and message banners across sessions

[S7](01-audit-startup-session.md) `app/lib/app/session_wiring.dart:448-454`

After S2, stamp auth dispatch, onboarding and banner lookups with a transition number. Complete A1 after logout and A2 sign-in. Require one A2 onboarding and no A1 banner. Keep same-user verification transitions.

- **Change** `app/lib/app/session_wiring.dart`, `app/lib/app/app_widget.dart`, `app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart`
- **Tests** `app/test/app/auth_session_bridge_test.dart`, `app/test/features/onboarding/presentation/bloc/onboarding_bloc_test.dart`, `app/test/app/app_widget_messages_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/auth_session_bridge_test.dart test/features/onboarding/presentation/bloc/onboarding_bloc_test.dart test/app/app_widget_messages_test.dart)`
- **Web** Sign out and back in from a second tab.
- **iOS** Resume a delayed notification lookup.
- **Android** Back out and reauthenticate as A.

<a id="t06"></a>

### T06 · P1 · Reconnect billing for a returning profile

**Medium risk** · Paid features after same-profile reentry

[S4](01-audit-startup-session.md) `app/lib/app/app_widget.dart:852-860`

After S7, clear the ready marker on reset and bind billing once per live Firebase UID and generation. A → logout → A restores the plan once. Late A readiness cannot initialize B.

- **Change** `app/lib/app/app_widget.dart`, `app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart`
- **Tests** `app/test/app/app_widget_test.dart`, `app/test/app/subscription_profile_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/app_widget_test.dart test/app/subscription_profile_refresh_test.dart)`
- **Web** Reload the plan page after reentry.
- **iOS** Reopen the plan sheet after logout.
- **Android** Background between logout and login.

<a id="t07"></a>

### T07 · P1 · Order token deletion before new registration

**High risk** · Device registration for every account on the device

[S6](01-audit-startup-session.md) `app/lib/app/app_widget.dart:771-774`

Serialize token operations, invalidate callbacks immediately and hold A’s delete open. B must finish registered once, including when old cleanup fails. Never emit A state over B.

- **Change** `app/lib/app/app_widget.dart`, `app/lib/features/notifications/presentation/bloc/push_cubit.dart`
- **Tests** `app/test/features/notifications/presentation/push_cubit_test.dart`, `app/test/app/app_widget_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/notifications/presentation/push_cubit_test.dart test/app/app_widget_test.dart)`
- **Web** Use two sessions with permission granted.
- **iOS** Resume while token removal is delayed.
- **Android** Rotate token during switch.

<a id="t08"></a>

### T08 · P1 · Restore push after an unsuccessful sign-out

**High risk** · Sign-out and notification recovery

[S5](01-audit-startup-session.md) `app/lib/app/bootstrap.dart:365-377`

After S6, fail Firebase sign-out after unregister. Re-register once only for the same opted-in live session. A later provider cleanup error after confirmed logout must keep push off.

- **Change** `app/lib/app/bootstrap.dart`, `app/lib/features/auth/presentation/bloc/auth_bloc.dart`, `app/lib/features/notifications/presentation/bloc/push_cubit.dart`
- **Tests** `app/test/features/auth/presentation/bloc/auth_bloc_test.dart`, `app/test/features/notifications/presentation/push_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/auth/presentation/bloc/auth_bloc_test.dart test/features/notifications/presentation/push_cubit_test.dart)`
- **Web** Reject sign-out while the tab stays active.
- **iOS** Resume during provider cleanup.
- **Android** Retry sign-out after a token refresh.

<a id="t09"></a>

### T09 · P1 · Bind permission callbacks to the requesting session

**High risk** · Notification consent and settings

[17.1](01-audit-notifications.md) `app/lib/features/notifications/presentation/bloc/push_cubit.dart:196-213`

After S6, resolve permission or feature denial after A changes to B. Discard A’s result and recheck B’s own opt-in before registration. Assert one active listener set.

- **Change** `app/lib/features/notifications/presentation/bloc/push_cubit.dart`, `app/lib/features/notifications/presentation/bloc/notification_prefs_cubit.dart`
- **Tests** `app/test/features/notifications/presentation/push_cubit_test.dart`, `app/test/features/notifications/presentation/bloc/notification_prefs_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/notifications/presentation/push_cubit_test.dart test/features/notifications/presentation/bloc/notification_prefs_cubit_test.dart)`
- **Web** Change tabs during the permission prompt.
- **iOS** Resolve the system prompt after switching.
- **Android** Toggle notifications in settings during resume.

<a id="t10"></a>

### T10 · P1 · Scope reauthentication freshness to one session

**High risk** · Sensitive actions relying on provider reconfirmation

[2.2](01-audit-authentication.md) `app/lib/features/auth/data/auth_repository.dart:458-476`

Capture generation and UID before provider work, reset freshness on replacement and reject late success or error. A1 cannot authorize an A2 or B action.

- **Change** `app/lib/features/auth/data/auth_repository.dart`
- **Tests** `app/test/features/auth/data/auth_repository_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/auth/data/auth_repository_test.dart)`
- **Web** Switch tabs during provider confirmation.
- **iOS** Dismiss and reopen the provider sheet.
- **Android** Resume after switching accounts.

<a id="t11"></a>

### T11 · P1 · Make verification delivery feedback accurate

**Medium risk** · Email signup, verification and resend

[2.1](01-audit-authentication.md) `app/lib/features/auth/data/auth_repository.dart:202-225`

Preserve account creation on mail failure. Track delivery separately from authentication and announce resend outcome without promising inbox delivery. Assert one account and one send per user action.

- **Change** `app/lib/features/auth/data/auth_repository.dart`, `app/lib/features/auth/presentation/widgets/verify_email_view.dart`, `app/lib/features/auth/presentation/bloc/auth_bloc.dart`, new `app/lib/features/auth/presentation/bloc/verification_delivery_cubit.dart`
- **Tests** `app/test/features/auth/data/auth_repository_test.dart`, `app/test/features/auth/presentation/widgets/verify_email_view_test.dart`, `app/test/features/auth/presentation/bloc/auth_bloc_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/auth/data/auth_repository_test.dart test/features/auth/presentation/widgets/verify_email_view_test.dart test/features/auth/presentation/bloc/auth_bloc_test.dart)`
- **Web** Submit by keyboard then resend.
- **iOS** Use VoiceOver during a failed send.
- **Android** Rotate while resending with TalkBack.

<a id="t12"></a>

### T12 · P1 · Render a bounded startup recovery shell

**High risk** · Every cold launch and retry

[S8](01-audit-startup-session.md) `app/lib/main.dart:5-11`

After S1 and S2, mount progress before optional work. Time out each dependency independently, retry once and reject stale completions. Verify one Firebase initialization and listener set, no early analytics or account reads. Record first shell and usable route times.

- **Change** `app/lib/main.dart`, `app/lib/app/bootstrap.dart`, new `app/lib/app/startup_shell.dart`
- **Tests** `app/test/app/app_widget_test.dart`, new `app/test/app/startup_shell_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/app_widget_test.dart test/app/startup_shell_test.dart)`
- **Web** Throttle startup, reload and retry.
- **iOS** Background while a dependency stalls.
- **Android** Cold start offline then double-tap retry.

<a id="t13"></a>

### T13 · P1 · Suspend hidden routes while service is paused

**Medium risk** · All paused routes, active media and keyboard focus

[S11](01-audit-startup-session.md) `app/lib/app/app_widget.dart:1541-1556`

Exclude hidden focus and tickers, pause the active player and focus recovery. During pause assert no editor input or playback. Restore focus only to the same live route and session.

- **Change** `app/lib/app/app_widget.dart`, `app/lib/core/widgets/states/service_paused_view.dart`, `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart`
- **Tests** `app/test/app/app_widget_test.dart`, `app/test/core/widgets/states/service_paused_view_test.dart`, `app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/app_widget_test.dart test/core/widgets/states/service_paused_view_test.dart test/features/posts/presentation/media_viewer/post_video_viewer_test.dart)`
- **Web** Tab through the paused shell over an editor.
- **iOS** Pause during video with VoiceOver.
- **Android** Use hardware Back and a physical keyboard.

<a id="t14"></a>

### T14 · P1 · Prevent stale probes from dismissing a pause

**Medium risk** · Global API availability screen

[3.1](01-audit-api-transport.md) `app/lib/core/network/interceptors.dart:54-60`

Advance a refusal counter, coalesce probes and clear only on success after the latest refusal. An older success and an unrelated authorization failure cannot dismiss the screen.

- **Change** `app/lib/core/network/interceptors.dart`, `app/lib/core/network/service_paused_cubit.dart`
- **Tests** `app/test/core/network/service_paused_test.dart`, `app/test/core/network/interceptors_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/network/service_paused_test.dart test/core/network/interceptors_test.dart)`
- **Web** Overlap retry and a second blocked request.
- **iOS** Resume during probe.
- **Android** Reconnect twice during retry.

## Persistence and account recovery

<a id="t15"></a>

### T15 · P1 · Make fallback statement application atomic

**High risk** · All last-resort SQL mutations

[4.2](01-audit-storage.md) `app/lib/core/storage/session_memory_executor.dart:197-201`

Stage mutations until the parser consumes the complete statement. Compare before and after rows with SQLite for malformed trailing syntax, nested rollback and rejected batches.

- **Change** `app/lib/core/storage/session_memory_executor.dart`
- **Tests** `app/test/core/storage/session_memory_executor_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/storage/session_memory_executor_test.dart)`
- **Web** Disable the SQLite worker in a test build and edit a draft.
- **iOS** Inject failed disk and memory opens before saving.
- **Android** Repeat after activity recreation.

<a id="t16"></a>

### T16 · P1 · Reject unsupported fallback writes consistently

**High risk** · Fallback writes and draft retention

[4.1](01-audit-storage.md) `app/lib/core/storage/session_memory_executor.dart:88-100`

After 4.2, replace assertion-only rejection with a typed error in all modes. Reject an unsupported write mid-batch, roll back all changes and distinguish a valid zero-row update. Repeat on release builds with the fallback forced.

- **Change** `app/lib/core/storage/session_memory_executor.dart`, `app/lib/core/storage/cache_database_open.dart`
- **Tests** `app/test/core/storage/session_memory_executor_test.dart`, `app/test/core/storage/cache_database_open_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/storage/session_memory_executor_test.dart test/core/storage/cache_database_open_test.dart)`
- **Web** Try an offline save without WASM.
- **iOS** Save in a release fixture with failed opens.
- **Android** Repeat with a release APK and reopen.

<a id="t17"></a>

### T17 · P1 · Show whether an unsent post can survive restart

**Medium risk** · Pending post status, copying and local retry

[12.2](01-audit-composition.md) `app/lib/features/posts/presentation/composer/post_sender.dart:1400-1417`

After 12.1, distinguish full, text-only and memory-only saves. Fail the whole write and assert an accessible warning, copy action and storage retry that does not publish. Clear only after persistence succeeds.

- **Change** `app/lib/features/posts/presentation/composer/post_sender.dart`, `app/lib/features/posts/presentation/drafts/pending_posts_cubit.dart`, `app/lib/shared/widgets/post/pending/pending_post_status_row.dart`
- **Tests** `app/test/features/posts/presentation/composer/post_sender_offline_test.dart`, `app/test/features/posts/presentation/drafts/drafts_screen_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/composer/post_sender_offline_test.dart test/features/posts/presentation/drafts/drafts_screen_test.dart)`
- **Web** Copy text with keyboard before closing.
- **iOS** Read warning with VoiceOver before leaving.
- **Android** Retry after restoring storage.

<a id="t18"></a>

### T18 · P1 · Protect the active export from obsolete poll results

**High risk** · Account export metadata and timers

[24.2](01-audit-privacy-account.md) `app/lib/features/account/presentation/bloc/data_export_cubit.dart:321-357`

Bind every poll and timer to UID, epoch, request generation and job ID. Compare ownership inside write and delete transactions. Complete old ready, expired and not-found responses after B saves. Only B’s job remains.

- **Change** `app/lib/features/account/presentation/bloc/data_export_cubit.dart`, `app/lib/core/storage/app_database.dart`
- **Tests** `app/test/features/account/presentation/bloc/data_export_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/account/presentation/bloc/data_export_cubit_test.dart)`
- **Web** Change accounts during polling.
- **iOS** Suspend on the old export then resume.
- **Android** Open a replacement job and press Back.

<a id="t19"></a>

### T19 · P1 · Keep an accepted export usable after storage failure

**Medium risk** · Export polling after acceptance

[24.1](01-audit-privacy-account.md) `app/lib/features/account/presentation/bloc/data_export_cubit.dart:222-271`

After 24.2, adopt the ID before saving. On failure show a restart warning and continue polling. Assert local retry saves the same ID with one server request and disposal stops timers.

- **Change** `app/lib/features/account/presentation/bloc/data_export_cubit.dart`
- **Tests** `app/test/features/account/presentation/bloc/data_export_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/account/presentation/bloc/data_export_cubit_test.dart)`
- **Web** Block storage and retry without reload.
- **iOS** Resume after link expiry.
- **Android** Retry on low storage and download.

## Messaging and device capabilities

<a id="t20"></a>

### T20 · P1 · Recover safely from native initialization failure

**High risk** · Native encrypted messaging initialization

[5.1](01-audit-vault-keys.md) `app/lib/core/crypto/native_crypto_engine.dart:12-21`

Inject a transient loader failure and two retry callers. Permit one reload only if safe for the binding, otherwise require restart. Missing libraries remain unavailable. No enrollment or wipe on failure.

- **Change** `app/lib/core/crypto/native_crypto_engine.dart`, `app/lib/core/crypto/guarded_crypto_engine.dart`, `app/lib/features/messages/presentation/e2ee/encryption_status.dart`, `app/lib/features/messages/presentation/e2ee/encryption_error_messages.dart`
- **Tests** `app/test/core/crypto/guarded_crypto_engine_test.dart`, `app/test/core/crypto/crypto_engine_factory_test.dart`, `app/test/features/messages/presentation/e2ee/encryption_status_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/crypto/guarded_crypto_engine_test.dart test/core/crypto/crypto_engine_factory_test.dart test/features/messages/presentation/e2ee/encryption_status_test.dart)`
- **Web** Kill the worker and check separate Web recovery.
- **iOS** Confirm unsupported status never starts a load.
- **Android** Fail the native loader then resume twice.

<a id="t21"></a>

### T21 · P1 · Explain the iOS encryption capability boundary

**Medium risk** · Encryption setup, recovery and settings

[5.2](01-audit-vault-keys.md) `app/lib/core/crypto/crypto_engine_factory_io.dart:7-17`

Keep enrollment gated by capability. Show the unsupported explanation and existing recovery routes before setup. Assert no enrollment call on iOS and distinct temporary and lost-key states. Native iOS MLS delivery needs separate platform validation.

- **Change** `app/lib/features/messages/domain/e2ee/device/encryption_access.dart`, `app/lib/features/messages/presentation/e2ee/encryption_status.dart`, `app/lib/features/messages/presentation/e2ee/encryption_copy.dart`, `app/lib/features/settings/presentation/encryption_settings_screen.dart`
- **Tests** `app/test/features/messages/domain/e2ee/device/encryption_access_test.dart`, `app/test/features/messages/presentation/e2ee/encryption_status_test.dart`, `app/test/features/messages/presentation/e2ee/connected_encryption_status_card_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/domain/e2ee/device/encryption_access_test.dart test/features/messages/presentation/e2ee/encryption_status_test.dart test/features/messages/presentation/e2ee/connected_encryption_status_card_test.dart)`
- **Web** Check setup on a supported browser.
- **iOS** Open an encrypted chat and settings on unsupported iOS.
- **Android** Verify supported enrollment still works.

<a id="t22"></a>

### T22 · P1 · Persist encrypted retry holds across restart

**High risk** · Encrypted outgoing queue across restarts

[6.1](01-audit-encrypted-messaging.md) `app/lib/features/messages/domain/e2ee/sender/encrypted_sender_send.dart:64-82`

Use a bounded, versioned map inside a sealed vault setting with a constant key. Update inside the outbox transaction, prune resolved keys and ignore orphan entries. Restart before and after expiry with clock skew. Assert no early send, stable bytes and key, and one retry. Preserve existing vault schema.

- **Change** `app/lib/features/messages/domain/e2ee/sender/encrypted_sender_send.dart`, `app/lib/features/messages/domain/e2ee/sender/encrypted_sender.dart`, new `app/lib/features/messages/domain/e2ee/sender/retry_holds.dart`, `app/lib/core/vault/secure_vault.dart`, `app/lib/core/vault/db/drift_vault_tx.dart`, `app/test/support/fakes/fake_vault_world.dart`
- **Tests** `app/test/features/messages/domain/e2ee/sender/encrypted_sender_test.dart`, `app/test/core/vault/secure_vault_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/domain/e2ee/sender/encrypted_sender_test.dart test/core/vault/secure_vault_test.dart)`
- **Web** Reload after a retry delay.
- **iOS** Confirm unsupported devices never drain the queue.
- **Android** Force stop before retry and resume offline.

<a id="t23"></a>

### T23 · P1 · Separate group join completion from acknowledgement

**High risk** · New device joins and group synchronization

[7.1](01-audit-group-membership.md) `app/lib/features/messages/groups/domain/group_crypto.dart:1571-1592`

Fail acknowledgement after durable join. Sync that group once while retrying temporary acknowledgement failures with a bound. Never sync an uncommitted group or repeat permanent failures.

- **Change** `app/lib/features/messages/groups/domain/group_crypto.dart`, `app/lib/features/messages/groups/domain/group_chats.dart`
- **Tests** `app/test/features/messages/groups/group_crypto_test.dart`, `app/test/features/messages/groups/group_chats_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/groups/group_crypto_test.dart test/features/messages/groups/group_chats_refresh_test.dart)`
- **Web** Reload with acknowledgement pending.
- **iOS** Verify unsupported state cannot confirm a join.
- **Android** Switch networks just after join.

<a id="t24"></a>

### T24 · P1 · Recover the inbox footer on unexpected errors

**Medium risk** · Inbox paging and recovery

[8.1](01-audit-inbox-realtime.md) `app/lib/features/messages/presentation/bloc/conversations_cubit.dart:528-544`

Force a non-API page failure. Release the live busy flag in finally, keep existing rows, report once without message content and allow a successful single retry.

- **Change** `app/lib/features/messages/presentation/bloc/conversations_cubit.dart`
- **Tests** `app/test/features/messages/presentation/bloc/conversations_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/presentation/bloc/conversations_cubit_test.dart)`
- **Web** Scroll to the end and retry by keyboard.
- **iOS** Swipe away while loading.
- **Android** Reconnect and tap Retry twice.

## Navigation, media and social state

<a id="t25"></a>

### T25 · P1 · Consume a fresh login destination exactly once

**High risk** · All protected links across authentication

[9.1](01-audit-navigation.md) `app/lib/core/router/app_router.dart:399-410`

Distinguish a newly requested validated route from the private page left at logout. Test login, logout, another valid link and an invalid target. Consume once and never reopen the old private page.

- **Change** `app/lib/core/router/app_router.dart`
- **Tests** `app/test/core/router/routes/app_router_deep_link_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/router/routes/app_router_deep_link_test.dart)`
- **Web** Open a fresh URL and use browser Back.
- **iOS** Open a universal link then swipe back.
- **Android** Open an app link then use system Back.

<a id="t26"></a>

### T26 · P1 · Cancel attachment editing at every asynchronous boundary

**Medium risk** · Video attachments and editor lifetime

[10.1](01-audit-media-processing.md) `app/lib/features/media/presentation/bloc/attachments_cubit.dart:331-354`

Hold keep and editor results separately, cancel or replace the attachment and then resolve. Require no obsolete editor or error banner and exactly one resource release.

- **Change** `app/lib/features/media/presentation/bloc/attachments_cubit.dart`
- **Tests** `app/test/features/media/presentation/bloc/attachments_cubit_video_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/media/presentation/bloc/attachments_cubit_video_test.dart)`
- **Web** Cancel after selecting a large video.
- **iOS** Dismiss during media preparation.
- **Android** Press Back during retention.

<a id="t27"></a>

### T27 · P1 · Restore orientation and bars after late fullscreen work

**Medium risk** · Fullscreen media and device orientation

[11.1](01-audit-media-presentation.md) `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:579-588`

Serialize platform changes by current viewer. Resolve entry after exit, docking and disposal. Assert the last valid mode wins even after a rejected request.

- **Change** `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart`
- **Tests** `app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/media_viewer/post_video_viewer_test.dart)`
- **Web** Exit fullscreen with Escape during entry.
- **iOS** Rotate while dismissing fullscreen.
- **Android** Enter PiP during rotation and return.

<a id="t28"></a>

### T28 · P1 · Keep thread sorting and pagination consistent

**Medium risk** · Post reply order, replies and pagination

[13.1](01-audit-threads-engagement.md) `app/lib/features/posts/presentation/thread/thread_cubit.dart:374-385`

Stamp sort and page requests at dispatch. Reverse two first-page replies and fail an older page. Keep the chosen order and exactly one copy of each optimistic reply.

- **Change** `app/lib/features/posts/presentation/thread/thread_cubit.dart`
- **Tests** `app/test/features/posts/presentation/thread/thread_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/thread/thread_cubit_test.dart)`
- **Web** Rapidly change sort with the keyboard.
- **iOS** Pull to refresh while sorting.
- **Android** Scroll during a slow sort switch.

<a id="t29"></a>

### T29 · P1 · Refresh Home once after overlapping follow changes

**Medium risk** · Home feed freshness after graph changes

[14.1](01-audit-timeline-home.md) `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:95-100`

Remember changes while refreshing. Finish a slow page after multiple follows and require one trailing refresh for the active feed, deferred under rate limiting. No refresh for a closed feed.

- **Change** `app/lib/features/timeline/presentation/bloc/timeline_cubit.dart`
- **Tests** `app/test/features/timeline/presentation/bloc/timeline_cubit_follow_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/timeline/presentation/bloc/timeline_cubit_follow_refresh_test.dart)`
- **Web** Change follows in another panel.
- **iOS** Return from a profile during refresh.
- **Android** Reconnect with Home open.

<a id="t30"></a>

### T30 · P1 · Preserve newer block and follow decisions

**High risk** · Profile visibility and relationship counters

[15.1](01-audit-profile-graph-lists.md) `app/lib/features/profile/presentation/bloc/profile_cubit.dart:82-118`

After S3, record a relationship revision per user. Resolve a profile read after a block and after a follow. Preserve the latest confirmed status, hide restricted actions and count each delta once.

- **Change** `app/lib/features/profile/presentation/bloc/profile_cubit.dart`, `app/lib/features/graph/data/graph_repository.dart`
- **Tests** `app/test/features/profile/presentation/bloc/profile_cubit_test.dart`, `app/test/features/graph/data/graph_repository_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/profile/presentation/bloc/profile_cubit_test.dart test/features/graph/data/graph_repository_test.dart)`
- **Web** Block in a split pane while refreshing.
- **iOS** Swipe back after following.
- **Android** Resume on a stale profile.

<a id="t31"></a>

### T31 · P1 · Remove private community state on membership change

**High risk** · Community detail and role controls

[16.1](01-audit-communities.md) `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:69-89`

Invalidate old reads on membership changes and clear member-only presentation on leave. Finish an old response after leave or role removal. Require no restored private content or privileged buttons.

- **Change** `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart`
- **Tests** `app/test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart)`
- **Web** Leave from a second panel during refresh.
- **iOS** Resume after a role change.
- **Android** Use Back to revisit after leaving.

<a id="t32"></a>

### T32 · P1 · Clear only notifications covered by the server watermark

**Medium risk** · Notification badges on every surface

[17.2](01-audit-notifications.md) `app/lib/features/notifications/presentation/bloc/notifications_cubit.dart:395-409`

Return an older or null mark-seen time while a new notification arrives. Preserve uncovered counts and issue at most one deferred reconciliation. Verify no loop inside the minimum interval.

- **Change** `app/lib/features/notifications/presentation/bloc/notifications_cubit.dart`
- **Tests** `app/test/features/notifications/presentation/notifications_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/notifications/presentation/notifications_cubit_test.dart)`
- **Web** Open alerts in two tabs.
- **iOS** Receive an alert while dismissing the list.
- **Android** Background and tap a new notification.

## Search, location, billing and moderation

<a id="t33"></a>

### T33 · P1 · Order recent searches and discard disposed reads

**Medium risk** · Local query history and suggestion state

[18.1](01-audit-search-previews.md) `app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart:179-186` · [18.2](01-audit-search-previews.md) `app/lib/features/search/data/recent_searches_store.dart:45-59`

Serialize add, remove and Clear by account. Check closure and revision after each read. Resolve an initial read and pending add after Clear, then close during another read. Assert empty history after reopen and no late emit.

- **Change** `app/lib/features/search/presentation/bloc/search_suggestions_cubit.dart`, `app/lib/features/search/data/recent_searches_store.dart`, new `app/lib/features/search/data/recent_search_queue.dart`
- **Tests** `app/test/features/search/data/recent_searches_store_test.dart`, `app/test/features/search/presentation/bloc/search_directory_cubits_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/search/data/recent_searches_store_test.dart test/features/search/presentation/bloc/search_directory_cubits_test.dart)`
- **Web** Clear with keyboard then navigate.
- **iOS** Swipe away during a history read.
- **Android** Press Back then relaunch offline.

<a id="t34"></a>

### T34 · P1 · Reconcile story actions and feature recovery

**Medium risk** · Story votes, reporting and availability

[19.1](01-audit-articles-stories.md) `app/lib/features/stories/presentation/bloc/full_story_cubit.dart:123-152` · [19.3](01-audit-articles-stories.md) `app/lib/features/stories/presentation/bloc/full_story_cubit.dart:53-60`

Merge pending actions by field, guard refresh generations and clear disabled state on success. Fail a vote after a successful report and fail the repair read. Keep the report marked. Re-enable and retry once.

- **Change** `app/lib/features/stories/presentation/bloc/full_story_cubit.dart`
- **Tests** `app/test/features/stories/full_story_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/stories/full_story_cubit_test.dart)`
- **Web** Vote and report from keyboard.
- **iOS** Resume after a feature change.
- **Android** Report during a slow vote and reopen.

<a id="t35"></a>

### T35 · P1 · Keep location revocation visible across panels

**High risk** · Consent display and nearby discovery

[20.1](01-audit-location-beacons.md) `app/lib/features/location/data/location_repository.dart:68-85`

Invalidate reads and errors when settings change or a write completes. Complete a blocked refresh in two holders after clear. Both must retain the cleared state and require fresh consent.

- **Change** `app/lib/features/location/data/location_repository.dart`, `app/lib/features/location/presentation/bloc/location_settings_cubit.dart`
- **Tests** `app/test/features/location/presentation/bloc/location_settings_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/location/presentation/bloc/location_settings_cubit_test.dart)`
- **Web** Clear while another panel loads.
- **iOS** Resume after revoking consent.
- **Android** Return from the area picker during refresh.

<a id="t36"></a>

### T36 · P1 · Prevent repeated beacon writes while refreshing

**Medium risk** · Join request and membership controls

[20.2](01-audit-location-beacons.md) `app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart:98-126`

Hold request, withdraw and leave controls until acknowledgement is projected. Fail refresh after success. A repeated action must retry the read only and keep the accepted outcome.

- **Change** `app/lib/features/beacons/presentation/bloc/beacon_detail_cubit.dart`
- **Tests** `app/test/features/beacons/presentation/bloc/beacon_detail_cubit_actions_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/beacons/presentation/bloc/beacon_detail_cubit_actions_test.dart)`
- **Web** Activate twice by keyboard.
- **iOS** Dismiss during join refresh.
- **Android** Reopen after leaving offline.

<a id="t37"></a>

### T37 · P1 · Release region submission independently of reads

**Medium risk** · Ranking region, active filters and cache

[21.1](01-audit-rankings-creator.md) `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:233-258`

Use a write token scoped to the account. Let a cache hit and filter switch interrupt save. Clear busy on success and failure, invalidate snapshots only on success and keep the latest selection.

- **Change** `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart`
- **Tests** `app/test/features/rankings/rankings_v2_test.dart`, `app/test/features/rankings/rankings_screen_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/rankings/rankings_v2_test.dart test/features/rankings/rankings_screen_test.dart)`
- **Web** Change filters while saving.
- **iOS** Resume during a region update.
- **Android** Rotate and retry after failure.

<a id="t38"></a>

### T38 · P2 · Coalesce subscription refreshes per session

**Medium risk** · Billing access refresh on account changes

[22.2](01-audit-premium-billing.md) `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:63-76`

Detach stale futures on account change and clear only the matching operation. Stall A, fail B’s first access fetch and retry B. B must issue a fresh call before A finishes.

- **Change** `app/lib/features/premium/presentation/bloc/subscription_cubit.dart`
- **Tests** `app/test/features/premium/presentation/bloc/subscription_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/premium/presentation/bloc/subscription_cubit_test.dart)`
- **Web** Switch accounts while plans load.
- **iOS** Reopen the plan sheet after login.
- **Android** Retry after a slow account switch.

<a id="t39"></a>

### T39 · P1 · Establish authoritative billing resolution evidence

**High risk** · Billing RPC compatibility and store verification

[Billing prerequisite](01-audit-premium-billing.md) `proto/dzeroth/billing/v1/billing.proto:41-50` and `backend/internal/billing/server.go:110-166`

Before 22.1, validate whether store evidence can bind a final cancellation to a specific request and account. Use additive optional request and response fields for a matched reference only. Generate bindings, keep old clients compatible and return unknown for stale, unmatched or unavailable proof. Test independent attempts and late events. If no reliable reference exists, defer automatic release and ship only the guarded recheck and support UI.

- **Change** `proto/dzeroth/billing/v1/billing.proto`, `backend/gen/dzeroth/billing/v1/billing.pb.go`, `app/lib/gen/dzeroth/billing/v1/billing.pb.dart`, `app/lib/gen/dzeroth/billing/v1/billing.pbjson.dart`, `backend/internal/billing/server.go`, `backend/internal/billing/provider_revenuecat.go`, `backend/internal/billing/reconcile.go`, `backend/internal/billing/api.go`
- **Tests** `backend/internal/billing/server_test.go`, `backend/internal/billing/provider_revenuecat_test.go`, `backend/internal/billing/reconcile_test.go`
- **Run** `make proto && (cd backend && go test -race ./internal/billing) && (cd app && dart analyze lib/gen/dzeroth/billing)`
- **Web** Verify old Web clients can still restore.
- **iOS** Compare sandbox restore and cancellation.
- **Android** Check delayed approval against a different attempt.

<a id="t40"></a>

### T40 · P1 · Resolve store verification without enabling duplicate charges

**High risk** · Restore, checkout and entitlement display

[22.1](01-audit-premium-billing.md) `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:263-300`

After 22.2 and the billing evidence check, share one pending attempt state. Require authoritative attempt-specific finality before releasing an unpaid guard. While ambiguous, show last check, support and recheck. Test delayed paid, confirmed cancellation and repeated free results. Never grant from client time or treat a free snapshot as final.

- **Change** `app/lib/features/premium/presentation/bloc/subscription_cubit.dart`, `app/lib/features/premium/data/server_subscription_repository.dart`, `app/lib/features/premium/domain/subscription_models.dart`, `app/lib/features/premium/presentation/subscription_view.dart`, `app/lib/features/premium/data/connect_subscription_status_source.dart`, `app/lib/features/premium/data/subscription_sources.dart`, `app/lib/features/premium/data/revenuecat_purchase_gateway.dart`
- **Tests** `app/test/features/premium/presentation/bloc/subscription_cubit_test.dart`, `app/test/features/premium/data/server_subscription_repository_test.dart`, `app/test/features/premium/presentation/premium_dialog_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/premium/presentation/bloc/subscription_cubit_test.dart test/features/premium/data/server_subscription_repository_test.dart test/features/premium/presentation/premium_dialog_test.dart)`
- **Web** Refresh customer info while server data lags.
- **iOS** Restore in sandbox with delayed reconciliation.
- **Android** Simulate pending approval then cancellation.

<a id="t41"></a>

### T41 · P1 · Keep the latest appeal decision on screen

**Medium risk** · Appeals and restricted account actions

[23.1](01-audit-moderation-reporting.md) `app/lib/features/moderation/presentation/bloc/account_status_cubit.dart:36-51`

Invalidate outstanding reads on enforcement replacement. Return an older active list after a successful appeal. Keep the updated row and refresh before allowing further actions.

- **Change** `app/lib/features/moderation/presentation/bloc/account_status_cubit.dart`
- **Tests** `app/test/features/moderation/account_status_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/moderation/account_status_test.dart)`
- **Web** Open status in a second panel.
- **iOS** Return from an appeal by swipe.
- **Android** Background during an appeal decision.

## Lifecycle, retry and state consistency

<a id="t42"></a>

### T42 · P2 · Contain background group refresh errors

**Medium risk** · Background group reconciliation

[7.2](01-audit-group-membership.md) `app/lib/app/groups_wiring.dart:118-125`

After 7.1, inject an unexpected push callback error. Record a sanitized operation, preserve the listener and schedule one reconciliation on the next valid session. No uncaught error or stale-account work.

- **Change** `app/lib/app/groups_wiring.dart`, `app/lib/features/messages/groups/domain/group_chats.dart`
- **Tests** `app/test/app/e2ee_wiring_test.dart`, `app/test/features/messages/groups/group_chats_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/e2ee_wiring_test.dart test/features/messages/groups/group_chats_refresh_test.dart)`
- **Web** Wake a background tab with a group update.
- **iOS** Tap a group alert while access is unavailable.
- **Android** Resume from push twice.

<a id="t43"></a>

### T43 · P2 · Dispose temporary auth and push bindings

**Medium risk** · Root replacement and push navigation

[S9](01-audit-startup-session.md) `app/lib/app/restored_session.dart:18-23`

Cancel restore listeners on success, timeout and failure. Detach push routing before disposal using a binding identity. Replace the root twice and assert one live callback and no navigation from the old root.

- **Change** `app/lib/app/restored_session.dart`, `app/lib/app/app_widget.dart`, `app/lib/features/notifications/presentation/bloc/push_cubit.dart`
- **Tests** `app/test/app/restored_session_test.dart`, `app/test/features/notifications/presentation/push_cubit_test.dart`, `app/test/app/app_widget_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/restored_session_test.dart test/features/notifications/presentation/push_cubit_test.dart test/app/app_widget_test.dart)`
- **Web** Reload while auth is delayed.
- **iOS** Reopen via push after root replacement.
- **Android** Tap a notification during sign-out.

<a id="t44"></a>

### T44 · P2 · Make launch errors readable at large text sizes

**Low risk** · Startup and service error layouts

[S10](01-audit-startup-session.md) `app/lib/app/bootstrap.dart:1054-1082`

After S8, share scrollable safe-area and status semantics. Test 200% text, long localized errors and transient versus permanent failure. All actions must stay reachable with no sensitive configuration text.

- **Change** `app/lib/app/bootstrap.dart`, `app/lib/core/widgets/states/service_paused_view.dart`, `app/lib/app/startup_shell.dart`
- **Tests** `app/test/core/widgets/states/service_paused_view_test.dart`, `app/test/app/startup_shell_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/widgets/states/service_paused_view_test.dart test/app/startup_shell_test.dart)`
- **Web** Shrink to a short window and zoom.
- **iOS** Rotate a notched device with Dynamic Type.
- **Android** Use largest font and landscape.

<a id="t45"></a>

### T45 · P2 · Preserve router identity under the sign-out overlay

**Medium risk** · Sign-out barrier and underlying navigation

[S12](01-audit-startup-session.md) `app/lib/features/auth/presentation/widgets/signing_out_overlay.dart:17-33`

Keep the content in a stable Stack slot with focus and pointer exclusion. Count one mount and no extra listeners when sign-out fails. Restore the previous focus without replacing the route.

- **Change** `app/lib/features/auth/presentation/widgets/signing_out_overlay.dart`, `app/lib/app/app_widget.dart`
- **Tests** `app/test/features/auth/presentation/widgets/signing_out_overlay_test.dart`, `app/test/app/app_widget_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/auth/presentation/widgets/signing_out_overlay_test.dart test/app/app_widget_test.dart)`
- **Web** Tab during logout and retry.
- **iOS** Check VoiceOver focus after failure.
- **Android** Press Back while logout is pending.

<a id="t46"></a>

### T46 · P2 · Cancel transport backoff promptly

**Medium risk** · Retriable reads across Connect transports

[3.2](01-audit-api-transport.md) `app/lib/core/network/interceptors.dart:208-222`

Race delay with cancellation, dispose timers and check deadline again before dispatch. Cancel a sleeping read and count zero retries. Verify mutations still use their original retry policy.

- **Change** `app/lib/core/network/interceptors.dart`
- **Tests** `app/test/core/network/interceptors_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/network/interceptors_test.dart)`
- **Web** Navigate away during retry delay.
- **iOS** Dismiss a view while offline.
- **Android** Toggle airplane mode and leave the page.

<a id="t47"></a>

### T47 · P2 · Unify paging admission for retry and scroll

**Medium risk** · Inbox and conversation history

[8.2](01-audit-inbox-realtime.md) `app/lib/features/messages/presentation/bloc/conversations_cubit.dart:514-526`

After 8.1, use the same cursor, refresh and exhaustion guard in both paths. Retry may bypass only a previous failure. Assert no extra call during refresh or after the final page.

- **Change** `app/lib/features/messages/presentation/bloc/conversations_cubit.dart`, `app/lib/features/messages/presentation/bloc/thread_cubit.dart`
- **Tests** `app/test/features/messages/presentation/bloc/conversations_cubit_test.dart`, `app/test/features/messages/presentation/bloc/thread_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/presentation/bloc/conversations_cubit_test.dart test/features/messages/presentation/bloc/thread_cubit_test.dart)`
- **Web** Click a stale footer while refreshing.
- **iOS** Pull down and tap Retry.
- **Android** Scroll rapidly after reconnect.

<a id="t48"></a>

### T48 · P2 · Respect pause and player replacement during seek

**Medium risk** · Video pause and resume state

[11.2](01-audit-media-presentation.md) `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart:1442-1459`

After 11.1, check player identity and playback intent after seek. Resolve the seek after pause or replacement and assert zero unintended resume calls.

- **Change** `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart`
- **Tests** `app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/media_viewer/post_video_viewer_test.dart)`
- **Web** Drag and press Space to pause.
- **iOS** Scrub then swipe away.
- **Android** Scrub then enter PiP.

<a id="t49"></a>

### T49 · P2 · Retry missing tab labels without reviving removed tabs

**Low risk** · Home list and community tab titles

[14.2](01-audit-timeline-home.md) `app/lib/features/lists/presentation/bloc/home_tabs_cubit.dart:42-53`

Separate successful and pending labels. Fail once then reconnect, allow one bounded retry and discard a delayed result for a removed or inaccessible tab.

- **Change** `app/lib/features/lists/presentation/bloc/home_tabs_cubit.dart`
- **Tests** `app/test/features/lists/presentation/bloc/home_tabs_cubit_community_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/lists/presentation/bloc/home_tabs_cubit_community_test.dart)`
- **Web** Refresh while changing tabs.
- **iOS** Resume with a renamed list.
- **Android** Reconnect after deleting a tab.

<a id="t50"></a>

### T50 · P2 · Limit list follow rollback to the changed field

**Medium risk** · List header metadata and follow counts

[15.2](01-audit-profile-graph-lists.md) `app/lib/features/lists/presentation/bloc/list_detail_cubit.dart:63-72`

Project follow state over the latest header. Fail the write after a rename and count refresh. Retain new metadata and remove only the speculative follow delta.

- **Change** `app/lib/features/lists/presentation/bloc/list_detail_cubit.dart`
- **Tests** `app/test/features/lists/presentation/bloc/list_detail_follow_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/lists/presentation/bloc/list_detail_follow_cubit_test.dart)`
- **Web** Rename in another pane during follow.
- **iOS** Swipe back and reopen after failure.
- **Android** Toggle follow during reconnect.

<a id="t51"></a>

### T51 · P2 · Discard obsolete member previews

**Medium risk** · Private member previews

[16.2](01-audit-communities.md) `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart:106-124`

After 16.1, tie previews to the membership revision. Revoke access with a preview in flight and require a neutral placeholder even after late success or error.

- **Change** `app/lib/features/communities/presentation/bloc/community_detail_cubit.dart`
- **Tests** `app/test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart)`
- **Web** Change roles in another panel.
- **iOS** Resume on a demoted account.
- **Android** Return to details after leaving.

<a id="t52"></a>

### T52 · P2 · Preserve unreadable local article drafts

**High risk** · Device-only long-form edits

[19.2](01-audit-articles-stories.md) `app/lib/features/articles/data/article_local_drafts.dart:48-61`

Distinguish absent, valid and unreadable local records. Block replacement or clearing of malformed bytes until recovery or deliberate discard. Test wrong IDs, damaged JSON and account cleanup. Never export another owner’s data.

- **Change** `app/lib/features/articles/data/article_local_drafts.dart`, `app/lib/features/articles/presentation/articles_leave.dart`, `app/lib/features/articles/presentation/articles_editor.dart`, `app/lib/features/articles/presentation/articles_persistence.dart`
- **Tests** `app/test/features/articles/presentation/articles_data_safety_test.dart`, `app/test/features/articles/presentation/articles_editor_ux_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/articles/presentation/articles_data_safety_test.dart test/features/articles/presentation/articles_editor_ux_test.dart)`
- **Web** Reload on a corrupted record and tab to recovery.
- **iOS** Swipe away during recovery.
- **Android** Use Back then reopen offline.

<a id="t53"></a>

### T53 · P2 · Carry original freshness across cache tiers

**Medium risk** · Leaderboard and creator insight freshness

[21.2](01-audit-rankings-creator.md) `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart:80-90`

After 21.1, keep the original expiry and reject negative ages. Promote a snapshot just before expiry, cross the boundary and roll the clock back. Require a bounded refresh without moving the selected window.

- **Change** `app/lib/features/rankings/presentation/bloc/rankings_cubit.dart`, `app/lib/features/creator_insights/presentation/bloc/creator_insights_cubit.dart`
- **Tests** `app/test/features/rankings/rankings_board_store_test.dart`, `app/test/features/rankings/rankings_v2_test.dart`, `app/test/features/creator_insights/presentation/bloc/creator_insights_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/rankings/rankings_board_store_test.dart test/features/rankings/rankings_v2_test.dart test/features/creator_insights/presentation/bloc/creator_insights_cubit_test.dart)`
- **Web** Switch windows around midnight.
- **iOS** Resume after a timezone change.
- **Android** Change the clock then reopen rankings.

<a id="t54"></a>

### T54 · P2 · Bind report and appeal retries to normalized input

**Medium risk** · Report and appeal retry receipts

[23.2](01-audit-moderation-reporting.md) `app/lib/features/moderation/presentation/bloc/report_cubit.dart:94-118`

Compare the last normalized target, reason and text on submit. Keep the key for identical choices and whitespace-only changes after timeout. Rotate for meaningful edits. Test Unicode limits without logging evidence.

- **Change** `app/lib/features/moderation/presentation/bloc/report_cubit.dart`, `app/lib/features/moderation/presentation/bloc/appeal_cubit.dart`, new `app/lib/features/moderation/presentation/moderation_submission_intent.dart`
- **Tests** `app/test/features/moderation/report_cubit_test.dart`, `app/test/features/moderation/account_status_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/moderation/report_cubit_test.dart test/features/moderation/account_status_test.dart)`
- **Web** Paste CRLF and resend.
- **iOS** Use composed accents and repeat a reason.
- **Android** Edit trailing spaces with the IME.

<a id="t55"></a>

### T55 · P2 · Return partial device cleanup outcomes

**Medium risk** · Telemetry consent cleanup on sign-out

[24.3](01-audit-privacy-account.md) `app/lib/core/telemetry/telemetry_controller.dart:191-198`

Let each cleanup stage report success independently while preserving order. Retry failed stages only while their ownership remains valid. Fail each adapter in turn, verify subsequent work runs and no identifiers are logged or new session data erased.

- **Change** `app/lib/core/telemetry/telemetry_controller.dart`
- **Tests** `app/test/core/telemetry/telemetry_controller_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/telemetry/telemetry_controller_test.dart)`
- **Web** Clear local state while another tab opens.
- **iOS** Sign out offline then resume.
- **Android** Change accounts during cleanup retry.

## Test fixtures and structural changes

<a id="t56"></a>

### T56 · P2 · Move durable walk cases into a separate suite and share the fixture

**Medium risk** · Receiver test discovery and shared setup

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:30-30`

Compare discovered case names and counts before and after, including replay.

- **Change** new `app/test/features/messages/domain/e2ee/receiver/receiver_fixture.dart`
- **Tests** `app/test/features/messages/domain/e2ee/receiver/message_receiver_test.dart`, new `app/test/features/messages/domain/e2ee/receiver/receiver_walk_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/domain/e2ee/receiver/message_receiver_test.dart test/features/messages/domain/e2ee/receiver/receiver_walk_test.dart)`
- **Web** Reload during catch-up.
- **iOS** Check unsupported-device messaging.
- **Android** Resume a long thread.

<a id="t57"></a>

### T57 · P2 · Separate device alert cases from provisional starts

**Medium risk** · Group starter test discovery

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:31-31`

Require the same cases under shuffled execution and fresh state per test.

- **Change** new `app/test/features/messages/domain/e2ee/group_starter/group_starter_fixture.dart`
- **Tests** `app/test/features/messages/domain/e2ee/group_starter/group_starter_init_test.dart`, new `app/test/features/messages/domain/e2ee/group_starter/group_starter_alerts_test.dart`
- **Run** `(cd app && flutter test --no-pub --test-randomize-ordering-seed=17 test/features/messages/domain/e2ee/group_starter/group_starter_init_test.dart test/features/messages/domain/e2ee/group_starter/group_starter_alerts_test.dart)`
- **Web** Start a chat in two tabs.
- **iOS** Check setup guidance.
- **Android** Reopen a provisional chat.

<a id="t58"></a>

### T58 · P2 · Move welcome validation and acknowledgement bookkeeping behind one owner

**High risk** · Encrypted group join processing

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:52-52`

After 7.1, keep membership writes serialized. Replay a welcome twice and commit once.

- **Change** `app/lib/features/messages/groups/domain/group_crypto.dart`, new `app/lib/features/messages/groups/domain/welcome_inbox.dart`
- **Tests** `app/test/features/messages/groups/group_crypto_test.dart`, `app/test/features/messages/groups/group_chats_refresh_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/groups/group_crypto_test.dart test/features/messages/groups/group_chats_refresh_test.dart)`
- **Web** Reconnect to a joined group.
- **iOS** Check capability gating.
- **Android** Resume a pending join.

<a id="t59"></a>

### T59 · P2 · Isolate environment parsing and deployment checks

**Medium risk** · API startup in all environments

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:53-53`

Table-test invalid and absent values, preserve error presentation and compare resolved dev settings.

- **Change** `backend/pkg/platform/config/config.go`, new `backend/pkg/platform/config/environment.go`
- **Tests** `backend/pkg/platform/config/config_test.go`
- **Run** `(cd backend && go test -race ./pkg/platform/config)`
- **Web** Open dev configuration.
- **iOS** Launch the dev build.
- **Android** Launch the dev flavor.

<a id="t60"></a>

### T60 · P2 · Move cursor tracking and page admission behind a pager

**Medium risk** · Messaging repository page consumers

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:54-54`

Keep deletion invalidation at the repository boundary. Verify no deleted row returns on refresh.

- **Change** `app/lib/features/messages/data/messaging_repository.dart`, new `app/lib/features/messages/data/conversation_pager.dart`
- **Tests** `app/test/features/messages/data/messaging_repository_test.dart`, `app/test/features/messages/presentation/bloc/conversations_cubit_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/data/messaging_repository_test.dart test/features/messages/presentation/bloc/conversations_cubit_test.dart)`
- **Web** Page with mouse wheel.
- **iOS** Refresh after deleting a chat.
- **Android** Reconnect and scroll.

<a id="t61"></a>

### T61 · P2 · Separate zoom and gesture arbitration from navigation

**Medium risk** · Photo viewer gestures

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:55-55`

Verify a zoomed image consumes pan and an unzoomed image can dismiss once.

- **Change** `app/lib/features/posts/presentation/media_viewer/post_photo_screen.dart`, new `app/lib/features/posts/presentation/media_viewer/photo_zoom_controller.dart`
- **Tests** `app/test/features/posts/presentation/media_viewer/post_photo_swipe_test.dart`, `app/test/features/posts/presentation/media_viewer/post_photo_tablet_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/media_viewer/post_photo_swipe_test.dart test/features/posts/presentation/media_viewer/post_photo_tablet_test.dart)`
- **Web** Zoom and drag with mouse.
- **iOS** Pinch near the safe area.
- **Android** Zoom then use Back.

<a id="t62"></a>

### T62 · P2 · Share system-bar and dismissal handling while leaving playback and zoom local

**Medium risk** · Both media viewers and system UI

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:56-56`

After 11.2, check exactly one restore per transition.

- **Change** `app/lib/features/posts/presentation/media_viewer/post_video_viewer.dart`, `app/lib/features/posts/presentation/media_viewer/post_photo_screen.dart`, new `app/lib/features/posts/presentation/media_viewer/viewer_display_mode.dart`
- **Tests** `app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart`, `app/test/features/posts/presentation/media_viewer/post_photo_immersive_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/media_viewer/post_video_viewer_test.dart test/features/posts/presentation/media_viewer/post_photo_immersive_test.dart)`
- **Web** Exit either viewer with Escape.
- **iOS** Rotate between photo and video.
- **Android** Dismiss video from PiP.

<a id="t63"></a>

### T63 · P2 · Extract root listener attachment and disposal with explicit generation ownership

**High risk** · Root session lifecycle and notification listeners

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:57-57`

After S9 and S12, check one active binding and zero callbacks after replacement.

- **Change** `app/lib/app/app_widget.dart`, new `app/lib/app/session_listeners.dart`
- **Tests** `app/test/app/app_widget_test.dart`, `app/test/app/app_widget_messages_test.dart`
- **Run** `(cd app && flutter test --no-pub test/app/app_widget_test.dart test/app/app_widget_messages_test.dart)`
- **Web** Reload through an auth change.
- **iOS** Reenter via notification.
- **Android** Resume across sign-out.

<a id="t64"></a>

### T64 · P2 · Separate retry classification from durable writes

**High risk** · Durable encrypted failure handling

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:58-58`

Preserve existing tombstones and retry decisions across replay and restart.

- **Change** `app/lib/features/messages/domain/e2ee/receiver/message_receiver_failures.dart`, `app/lib/features/messages/domain/e2ee/receiver/message_receiver.dart`, new `app/lib/features/messages/domain/e2ee/receiver/deferred_retry.dart`
- **Tests** `app/test/features/messages/domain/e2ee/receiver/message_receiver_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/domain/e2ee/receiver/message_receiver_test.dart)`
- **Web** Reopen offline then reconnect.
- **iOS** Confirm unsupported recovery copy.
- **Android** Resume after a deferred message.

<a id="t65"></a>

### T65 · P2 · Isolate ordered writes and per-write outcomes

**High risk** · Publishing persistence and recovery

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:59-59`

After 12.2, retain retry identity at the sender. Inject a failed save and compare operation keys on restart.

- **Change** `app/lib/features/posts/presentation/composer/post_sender.dart`, new `app/lib/features/posts/presentation/composer/post_send_journal.dart`
- **Tests** `app/test/features/posts/presentation/composer/post_sender_test.dart`, `app/test/features/posts/presentation/composer/post_sender_offline_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/composer/post_sender_test.dart test/features/posts/presentation/composer/post_sender_offline_test.dart)`
- **Web** Reload during retry.
- **iOS** Dismiss during save.
- **Android** Relaunch offline.

<a id="t66"></a>

### T66 · P2 · Move exit and scheduling decisions to immutable draft snapshots

**Medium risk** · Draft exit and scheduling

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:60-60`

Preserve one handoff per submission and unsaved-text prompts.

- **Change** `app/lib/features/posts/presentation/composer/composer_screen.dart`, new `app/lib/features/posts/presentation/composer/composer_exit_guard.dart`
- **Tests** `app/test/features/posts/presentation/composer/composer_schedule_screen_test.dart`, `app/test/features/posts/presentation/composer/composer_screen_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/posts/presentation/composer/composer_schedule_screen_test.dart test/features/posts/presentation/composer/composer_screen_test.dart)`
- **Web** Use browser Back during scheduling.
- **iOS** Swipe back during save.
- **Android** Press Back with keyboard open.

## Shared controls and storage boundaries

<a id="t67"></a>

### T67 · P2 · Separate interactive text and semantics from quote and report actions

**Medium risk** · Message links, menus and reports

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:62-62`

Assert link activation and long press each fire once.

- **Change** `app/lib/features/messages/presentation/widgets/message_bubble.dart`, new `app/lib/features/messages/presentation/widgets/message_bubble_text.dart`
- **Tests** `app/test/features/messages/presentation/widgets/message_bubble_test.dart`, `app/test/features/messages/presentation/e2ee/encrypted_report_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/presentation/widgets/message_bubble_test.dart test/features/messages/presentation/e2ee/encrypted_report_test.dart)`
- **Web** Select text and open a link.
- **iOS** Use VoiceOver on a quote.
- **Android** Long press near a link.

<a id="t68"></a>

### T68 · P2 · Move page validation before locked application and recheck the cursor at commit

**High risk** · Receiver pagination and checkpoints

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:63-63`

Reject stale pages without advancing the durable cursor.

- **Change** `app/lib/features/messages/domain/e2ee/receiver/message_receiver_walks.dart`, `app/lib/features/messages/domain/e2ee/receiver/message_receiver.dart`, new `app/lib/features/messages/domain/e2ee/receiver/walk_page_validation.dart`
- **Tests** `app/test/features/messages/domain/e2ee/receiver/message_receiver_test.dart`, `app/test/features/messages/domain/e2ee/receiver/message_receiver_reconcile_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/domain/e2ee/receiver/message_receiver_test.dart test/features/messages/domain/e2ee/receiver/message_receiver_reconcile_test.dart)`
- **Web** Reload during page delivery.
- **iOS** Verify unsupported chat state.
- **Android** Reconnect halfway through replay.

<a id="t69"></a>

### T69 · P2 · Isolate GIF lifecycle from static thumbnails

**Medium risk** · Feed imagery and GIF controllers

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:64-64`

Count controllers after scrolling out of view and verify stable still-image dimensions.

- **Change** `app/lib/shared/widgets/post/media/post_media.dart`, new `app/lib/shared/widgets/post/media/gif_tile.dart`
- **Tests** `app/test/shared/widgets/post/media/post_media_gif_test.dart`, `app/test/shared/widgets/post/media/post_media_layout_test.dart`
- **Run** `(cd app && flutter test --no-pub test/shared/widgets/post/media/post_media_gif_test.dart test/shared/widgets/post/media/post_media_layout_test.dart)`
- **Web** Scroll GIFs offscreen.
- **iOS** Background a looping tile.
- **Android** Enable data saver and scroll.

<a id="t70"></a>

### T70 · P2 · Extract transition ordering and open policy with one close owner

**High risk** · Vault opening, sign-out and shutdown

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:65-65`

Confirm failed opens preserve data and concurrent sign-out closes exactly once.

- **Change** `app/lib/core/vault/vault_session.dart`, new `app/lib/core/vault/vault_transition_queue.dart`, new `app/lib/core/vault/vault_open_policy.dart`
- **Tests** `app/test/core/vault/vault_session_test.dart`, `app/test/core/vault/owner/vault_owner_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/vault/vault_session_test.dart test/core/vault/owner/vault_owner_test.dart)`
- **Web** Open two tabs for one owner.
- **iOS** Verify unsupported setup stays inert.
- **Android** Lock and resume during open.

<a id="t71"></a>

### T71 · P2 · Share a visibility observer without moving navigation

**Medium risk** · Feed impression reporting

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:66-66`

Test recycled rows and prevent duplicate impressions within the existing tracking window.

- **Change** `app/lib/shared/widgets/post/card/post_card.dart`, new `app/lib/shared/widgets/post/card/post_impression.dart`
- **Tests** `app/test/shared/widgets/post/card/post_card_test.dart`
- **Run** `(cd app && flutter test --no-pub test/shared/widgets/post/card/post_card_test.dart)`
- **Web** Resize and scroll a card.
- **iOS** Scroll back after viewing details.
- **Android** Rotate on a visible post.

<a id="t72"></a>

### T72 · P2 · Separate caption focus and input from playback

**Medium risk** · Video captions, trim and focus

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:67-67`

Keep trim bounds stable across keyboard appearance and cancellation.

- **Change** `app/lib/features/media/presentation/widgets/video_editor.dart`, new `app/lib/features/media/presentation/widgets/video_captions_panel.dart`
- **Tests** `app/test/features/media/presentation/widgets/video_editor_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/media/presentation/widgets/video_editor_test.dart)`
- **Web** Tab between trim and caption.
- **iOS** Edit near the bottom inset.
- **Android** Dismiss IME with Back.

<a id="t73"></a>

### T73 · P2 · Separate recipient resolution from selection

**Medium risk** · Sharing and recipient selection

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:68-68`

Discard late results for deselected users and report partial share failures once.

- **Change** `app/lib/features/messages/presentation/recipient_picker_screen.dart`, new `app/lib/features/messages/presentation/recipient_resolution.dart`
- **Tests** `app/test/features/messages/presentation/screens/recipient_picker_test.dart`, `app/test/features/messages/presentation/screens/recipient_picker_layouts_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/messages/presentation/screens/recipient_picker_test.dart test/features/messages/presentation/screens/recipient_picker_layouts_test.dart)`
- **Web** Select recipients by keyboard.
- **iOS** Dismiss during lookup.
- **Android** Retry one failed share.

<a id="t74"></a>

### T74 · P2 · Share accessible count and metadata controls

**Low risk** · Profile metadata across breakpoints

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:69-69`

Preserve navigation targets and RTL ordering with long labels at double text size.

- **Change** `app/lib/features/profile/presentation/widgets/profile_header.dart`, new `app/lib/features/profile/presentation/widgets/profile_counts.dart`, new `app/lib/features/profile/presentation/widgets/profile_metadata.dart`
- **Tests** `app/test/features/profile/presentation/widgets/profile_header_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/profile/presentation/widgets/profile_header_test.dart)`
- **Web** Zoom a narrow window.
- **iOS** Use Dynamic Type and VoiceOver.
- **Android** Enable RTL and TalkBack.

<a id="t75"></a>

### T75 · P2 · Move retention and cancellation into a single video job

**Medium risk** · Attachment lifecycle and memory

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:70-70`

After 10.1, confirm cancellation releases once without discarding reordered photos.

- **Change** `app/lib/features/media/presentation/bloc/attachments_cubit.dart`, new `app/lib/features/media/presentation/bloc/video_pick_job.dart`
- **Tests** `app/test/features/media/presentation/bloc/attachments_cubit_cancel_test.dart`, `app/test/features/media/presentation/bloc/attachments_cubit_video_test.dart`
- **Run** `(cd app && flutter test --no-pub test/features/media/presentation/bloc/attachments_cubit_cancel_test.dart test/features/media/presentation/bloc/attachments_cubit_video_test.dart)`
- **Web** Cancel a large upload.
- **iOS** Dismiss the editor mid-load.
- **Android** Reorder during preparation.

<a id="t76"></a>

### T76 · P2 · Separate parsing and row mutation behind the Drift adapter

**High risk** · Fallback storage grammar and transactions

[Inventory](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:71-71`

After 4.1, compare rejection, savepoint rollback and affected rows with SQLite.

- **Change** `app/lib/core/storage/session_memory_executor.dart`, new `app/lib/core/storage/memory/parser.dart`, new `app/lib/core/storage/memory/engine.dart`
- **Tests** `app/test/core/storage/session_memory_executor_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/storage/session_memory_executor_test.dart)`
- **Web** Disable the worker in a test build.
- **iOS** Force the last fallback.
- **Android** Reopen an offline draft under fallback.

## Delivery, observability and test quality

<a id="t77"></a>

### T77 · P3 · Distinguish deferred batches from successful delivery

**Medium risk** · Cron metrics and delivery diagnostics

[25.1](01-audit-operations-delivery.md) `backend/pkg/platform/outbox/sweep.go:97-120`

Record completed, empty, skipped and partial outcomes with counts and oldest due age where available. Simulate expiry before and during work, handler failure and failed removal. Keep the publish HTTP status stable and ensure replay is safe.

- **Change** `backend/pkg/platform/outbox/sweep.go`, `backend/internal/apiserver/outbox_wiring.go`
- **Tests** `backend/pkg/platform/outbox/outbox_test.go`, `backend/internal/apiserver/outbox_wiring_test.go`
- **Run** `(cd backend && go test -race ./pkg/platform/outbox ./internal/apiserver)`
- **Web** Observe a delayed deletion after reload.
- **iOS** Resume while cancellation notices catch up.
- **Android** Reconnect after a deferred job and check for duplicates.

<a id="t78"></a>

### T78 · P3 · Alert on sustained outbox deferral

**Medium risk** · Monitoring cost and alert volume

[Delivery follow-up](01-audit-operations-delivery.md) `infra/terraform/modules/monitoring/main.tf:574-585`

After 25.1, monitor sustained partial outcomes and oldest due age separately from exhausted attempts. Use synthetic log samples covering silent periods, one short deferral and repeated backlog. Require one incident for sustained lag and recovery after drain. Review cost and plan before deployment. Proposed starting threshold is three consecutive partial sweeps with oldest due age above two configured tick intervals. Validate against normal traffic before enabling.

- **Change** `infra/terraform/modules/monitoring/main.tf`
- **Run** `terraform fmt -check infra/terraform/modules/monitoring && terraform -chdir=infra/terraform/modules/monitoring init -backend=false && terraform -chdir=infra/terraform/modules/monitoring validate`
- **Web** Refresh a deferred deletion.
- **iOS** Resume during delayed delivery.
- **Android** Reconnect after the backlog clears.

<a id="t79"></a>

### T79 · P3 · Make routing fixtures fail on unexpected exceptions

**Low risk** · Router fixture coverage only

[25.2](01-audit-operations-delivery.md) `.github/workflows/ci.yml:276-292`

Provide Home dependencies and stub the unavailable state. Replace blanket drains with specific assertions. Re-run both fixtures with zero unexpected exceptions and confirm the intended destination loads. Require zero caught-exception banners across both suites.

- **Tests** `app/test/core/router/routes/app_router_drafts_test.dart`, `app/test/core/router/routes/app_router_follow_requests_test.dart`
- **Run** `(cd app && flutter test --no-pub test/core/router/routes/app_router_drafts_test.dart test/core/router/routes/app_router_follow_requests_test.dart)`
- **Web** Test direct draft and follow URLs.
- **iOS** Swipe back after a redirected draft.
- **Android** Use Back from follow requests.

<a id="t80"></a>

### T80 · P3 · Make missed gestures fail visibly

**Low risk** · All Flutter widget tests in CI

[Gesture fixtures](00-repo-map.md) `docs/audits/2026-12-14-full-review/00-repo-map.md:116-121`

After 25.2, reveal enabled controls and assert state transitions. Check disabled controls directly. Enable fatal missed-hit warnings and run the full suite. Require zero missed taps or long presses, with no suppressed fixtures.

- **Change** new `app/test/flutter_test_config.dart`
- **Tests** `app/test/features/profile/presentation/screens/profile_edit_screens_test.dart`, `app/test/features/notifications/presentation/notifications_screen_test.dart`, `app/test/features/communities/presentation/screens/communities_inner_restyle_test.dart`, `app/test/features/messages/presentation/e2ee/encrypted_report_test.dart`, `app/test/features/auth/presentation/auth_screens_layout_test.dart`, `app/test/features/messages/presentation/screens/share_post_picker_test.dart`
- **Run** `make flutter-test`
- **Web** Zoom the Plans tab and select it.
- **iOS** Open the RTL rule editor with large text.
- **Android** Long press a message and select a share recipient.

<a id="t81"></a>

### T81 · P3 · Require meaningful first-page responses in the load scenario

**Low risk** · Local timeline performance acceptance

[25.3](01-audit-operations-delivery.md) `loadtest/scenarios/timeline_read.js:76-95`

Use an isolated emulator with seeded visible and empty readers. Assert shape, known item inclusion and a zero semantic-error threshold. Verify a malformed HTTP 200 fails, valid pages pass, request count is positive and first-page p95 stays below 400 ms. Keep synthetic data separate from live environments. Use a local response stub for the negative control.

- **Change** `loadtest/scenarios/timeline_read.js`
- **Run** `FIRST_PAGE_ONLY=1 FIRST_PAGE_RATE=1 FIRST_PAGE_P95_MS=400 k6 run loadtest/scenarios/timeline_read.js`
- **Web** Cold-load the seeded feed and compare IDs.
- **iOS** Reopen the populated and empty feeds.
- **Android** Refresh both feeds on a slow network.

## Phase boundary

Phase 2 ends with this plan. Explicit approval for Phase 3 authorizes the first selected task only. Begin with T01 unless a different task is selected. Stop after presenting its diff, checks and residual risks.
