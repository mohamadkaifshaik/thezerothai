# Module 1 · Startup and session ownership

**Phase 1 · 14 December 2026 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2)**

**Review decision** — Prioritize cache ownership before UI refactoring. A provisional restore can delete local work, while an unsuccessful account change can admit a session without a clean cache. Both paths follow directly from control flow. Neither data loss nor disclosure was observed on a device. The scenarios below are proposed regression tests. Priority indicates potential impact, not incidence.

## Lifecycle and existing protections

| Transition | Owner and evidence |
|---|---|
| Cold launch | `app/lib/main.dart:5-11` selects path URLs. `app/lib/app/bootstrap.dart:136-201` validates config, initializes Firebase and starts App Check without awaiting attestation. |
| Restore | `app/lib/app/bootstrap.dart:213-225` opens the cache before reads. `app/lib/core/storage/cache_database_open.dart:72-100` retries an open or claim failure with in-memory SQLite and finally a Dart executor. |
| Live auth | `app/lib/app/bootstrap.dart:365-385` starts AuthBloc. `app/lib/features/auth/presentation/bloc/auth_bloc.dart:304-342` waits for user changes, with a ten-second fallback configured at lines 14–16. Unverified users remain distinct from authenticated users. |
| Session end | `app/lib/app/session_wiring.dart:482-514` ends the epoch, queues cleanup before the new claim and treats a direct switch as session loss. `app/lib/app/app_widget.dart:716-792` resets in-memory state. Vault startup receives the restore certainty separately at `app/lib/app/bootstrap.dart:338-343`. Preserve these distinctions. |

## Reliability and data integrity

### S1 · P0 · Slow restore can erase pending posts

**Trace.** `app/lib/app/restored_session.dart:3-23` returns a provisional current user on timeout or stream error. When that value is null, `app/lib/app/bootstrap.dart:213-224` passes null into the cache claim without the certainty bit. A stamped cache then enters the wipe at `app/lib/core/storage/app_database.dart:865-878`. The transaction deletes unsent posts and photos at `app/lib/core/storage/app_database.dart:926-945`. A later same-account event cannot recover those rows.

**Impact and repair.** A returning user with a slow persisted session, particularly on Web, can lose locally queued work despite never signing out. Treat unknown ownership as a separate state. Leave the persistent cache unopened or quarantined until a definitive event, using an isolated temporary store if the shell must proceed. Do not simply skip the claim and expose unverified rows. Only wipe on confirmed sign-out or owner mismatch.

**Regression.** Extend `app/test/app/restored_session_test.dart:32-54` beyond the returned tuple. Seed A with a photo, delay the SDK beyond five seconds and return A, B or null. Verify no reads while uncertain, preservation for A and cleanup for B or confirmed null. Repeat with a stream error.

### S2 · P0 · A failed claim and failed fallback wipe still release onboarding

**Trace.** `app/lib/app/session_wiring.dart:435-454` converts every queued failure into successful completion after reporting. At `app/lib/app/session_wiring.dart:493-520` a claim failure triggers a plain wipe. Even if that wipe also fails, the authentication continuation checks only UID and status. A failed transaction can leave A's rows intact. The conversation read at `app/lib/features/messages/data/messaging_repository.dart:218-220` delegates to `app/lib/features/messages/data/messaging_store.dart:184-196`, which selects by folder without an owner predicate.

**Impact and repair.** With a readable but unwritable database, B could reach a cache still owned by A. A successful fallback wipe alone also leaves the cache unstamped. Keep the queue recoverable but return a separate per-transition result. Require a verified claim or a fresh, isolated store before dispatching authenticated or permitting account-backed reads. Show a retryable storage error if neither works. Recheck the session generation after each await.

**Regression.** Extend the successful switch and stale-owner cases at `app/test/app/auth_session_bridge_test.dart:96-139`. Inject a failed old wipe, failed claim and failed fallback with readable A rows. Assert zero B onboarding events and zero exposed rows. Restore writes and verify exactly one B activation with a B stamp. Exercise the unverified-to-verified branch too.

### S3 · P0 · Restored relationships can survive the first live account change

**Trace.** `app/lib/app/bootstrap.dart:292-304` primes A before constructing AuthBloc at lines 365–378. The latter starts with an empty state (`app/lib/features/auth/presentation/bloc/auth_bloc.dart:22-35`). If the first live auth event is B, the bridge has no prior authenticated user (`app/lib/app/bootstrap.dart:854-862`). AppWidget also begins with no UID and only resets graph state when a previous UID exists (`app/lib/app/app_widget.dart:817-821`, `app/lib/app/app_widget.dart:852-864`, `app/lib/app/app_widget.dart:739-744`). Claiming B clears disk but the graph map populated at `app/lib/features/graph/data/graph_repository.dart:136-152` is already in memory. Lines 206–225 exclude existing entries from fetches.

**Impact and repair.** A switch during startup, including a Web tab changing the persisted user, can show A's following status to B for overlapping IDs. Bind the primed map to its owner and generation. Before any lookup, discard the map on mismatch, including first live null, and re-prime only after a successful claim. Avoid pretending the restored user has completed authentication.

**Regression.** Hold initial priming after reading A's rows. Change the SDK to B before AuthBloc subscribes. Verify an overlapping ID is fetched for B. Repeat A → null → B and A → A, preserving the warm hit only for the final case.

### S4 · P1 · Signing back into the same profile can leave billing disconnected

**Trace.** `app/lib/app/app_widget.dart:852-860` remembers A's profile and lines 716–721 clear the subscription. Sign-out emits the initial onboarding state (`app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart:47-55`). The listener returns for non-ready states at `app/lib/app/app_widget.dart:1115-1117`, before the marker can clear at lines 1141–1159. The next ready state normally contains a profile (`app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart:235-250`, lines 311–319). A matching ID suppresses both summary seeding and subscription binding. `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:63-77` needs a nonempty UID to refresh.

**Impact and repair.** A → sign out → A with unchanged profile ID can leave plan state empty for the new session. Clear the marker on the explicit onboarding reset before the ready guard. Prefer tagging ready emissions with the authenticated session generation so delayed A events cannot initialize B. Continue binding billing to Firebase UID.

**Regression.** Extend `app/test/app/app_widget_test.dart:267-295` through a second login. Expect a second access fetch and a fresh summary. Repeat with the public ID fixture at lines 401–428 and a late A emission after B signs in.

### S5 · P1 · Failed sign-out leaves push disabled for the active user

**Trace.** `app/lib/app/bootstrap.dart:365-377` unregisters push before sign-out. On failure it restores vault and key state only. `app/lib/features/auth/presentation/bloc/auth_bloc.dart:557-595` calls the failure hook for a still-current armed intent and rethrows. `app/lib/features/notifications/presentation/bloc/push_cubit.dart:305-326` sets the unregister flag and attempts token deletion. It leaves the started flag set. Lines 171–177 therefore reject a second start, and lines 268–275 reject token registration. No UID change means the normal stop at `app/lib/app/app_widget.dart:771-774` never runs.

**Impact and repair.** A user still signed in after a failed Firebase sign-out can miss notifications. Add a recovery operation for the same live session, conditional on permission and feature access. Order it after any still-running unregister, re-establish one listener set and register the current token. Surface a retryable failure. Never register again if Firebase actually signed out but Google cleanup failed.

**Regression.** Join the failure cases at `app/test/features/auth/presentation/bloc/auth_bloc_test.dart:379-425` with the registration checks at `app/test/features/notifications/presentation/push_cubit_test.dart:339-382`. Include a token deletion that finishes after the three-second hook deadline and a user switch before recovery.

### S6 · P1 · Cleanup from A can undo B's push registration

**Trace.** The reset at `app/lib/app/app_widget.dart:771-774` launches stop without waiting. The next ready state starts push at lines 1195–1204. In `app/lib/features/notifications/presentation/bloc/push_cubit.dart:334-351`, stop clears the started flag before awaiting cancellation. A newer start can therefore proceed. The older operation can subsequently set the unregister flag, delete the shared token or emit a fresh empty state. The generation check on start at lines 171–189 cannot prevent an older stop from committing.

**Impact and repair.** This can leave the new account without push or reset the visible registration state after success. Serialize destructive token operations with activation. Invalidate callbacks immediately, wait for old deletion before registering B and guard the final emission by generation. Do not rely on checking only after an irreversible deletion.

**Regression.** Hold the old stop at cancellation and then separately at token deletion. Start B, release the old operation and assert one valid B registration, no later deletion and one listener per stream. Cover a feature-off stop with no deletion too.

### S7 · P1 · Delayed results can re-enter a later session with the same UID

**Trace.** `app/lib/app/session_wiring.dart:448-454` validates a delayed authentication by UID and status. Start a slow A claim, sign out, then sign back into A before it resolves. The old continuation can satisfy both checks before the queued wipe and new claim at lines 482–514. The same identity comparison appears after message lookup at `app/lib/app/app_widget.dart:1087-1111`. The onboarding loader checks UID and emitter completion at `app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart:216-224` and lines 247–250. A prior login and a later login share that UID.

**Impact and repair.** The first callback can start onboarding twice or before the new cache is ready. A delayed message lookup can repopulate a cleared banner. Capture a monotonically increasing transition number at dispatch and compare it after every await before dispatching, emitting or navigating. Invalidate on sign-out, replacement and disposal. Preserve same-user verification as a distinct transition. Tag onboarding emissions with that generation, extending the existing ownership mechanism at `app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart:119-132`.

**Regression.** Use completers for A's first claim, GetMe and conversation read. Run A → null → A before releasing each. Require one authentication after the last claim, no old banner and no earlier response overriding current flags. The existing rapid switch test uses different accounts (`app/test/app/auth_session_bridge_test.dart:112-126`).

## Platform parity, loading and recovery

### S8 · P1 · A failed or stalled dependency can leave no Flutter recovery screen

**Trace.** `app/lib/main.dart:5-11` awaits bootstrap. Config errors have a screen, but the Firebase initialization at `app/lib/app/bootstrap.dart:159-176` is outside those catches. The first normal root mounts at lines 890–899 after restore, database open, telemetry and graph priming at lines 213–224 and 269–304. `app/lib/core/telemetry/telemetry_controller.dart:102-119` waits for its queue. The database fallback at `app/lib/core/storage/cache_database_open.dart:77-100` reacts to errors but has no deadline for a hung open. The first restore timeout and the later AuthBloc timeout are separate waits (`app/lib/app/restored_session.dart:3-22`, `app/lib/features/auth/presentation/bloc/auth_bloc.dart:14-16` and lines 304–325).

**Impact and repair.** Initialization exceptions can prevent any Flutter page from rendering. Slow dependencies prolong an unexplained launch screen. Mount a minimal progress and recovery shell early. Keep access to account data and analytics closed until ownership and consent resolve. Bound startup stages, ignore stale completions, make retry single-flight and defer optional graph priming with owner checks. Avoid repeating Firebase setup or installing a second set of listeners. Measure time to first shell and first usable route separately. No frame-time measurements were taken.

**Regression.** Inject a throwing Firebase initializer, a never-completing database open and delayed telemetry. Verify progress, accessible retry, one bootstrap owner after two taps and correct deep-link resumption. Include an offline warm launch.

### S9 · P2 · Two listener lifetimes outlast their intended work

**Trace.** `app/lib/app/restored_session.dart:18-23` times out the future returned by Stream.first. A timeout does not cancel that underlying subscription. A stalled source can retain it until an event or closure, while the permanent listener attaches at `app/lib/features/auth/presentation/bloc/auth_bloc.dart:304-325`. Each subscriber increments the sign-in generation at `app/lib/features/auth/data/auth_repository.dart:176-184`. Separately, `app/lib/app/app_widget.dart:873-877` assigns four callbacks on the injected push cubit. Disposal at lines 1208–1259 disposes the router and banner but leaves those callbacks attached. A surviving cubit can still call them (`app/lib/features/notifications/presentation/bloc/push_cubit.dart:258-266`).

**Impact and repair.** A late event can perform redundant work. A retained push cubit can retain obsolete UI or call a disposed router after root replacement. Use one auth subscription or explicitly cancel the temporary subscription on timeout, error and success. Return a detachable push binding, release it before router disposal and prevent an old root from detaching a newer binding. This is a lifetime risk on replacement, not evidence of growth on every login.

**Regression.** Count active auth listeners after a timed-out restore and after a late event. Keep the cubit alive, replace the root, deliver a push and assert only the replacement navigates.

### S10 · P2 · The startup error layout has no scroll fallback

**Trace.** `app/lib/app/bootstrap.dart:1054-1082` centers an icon and message in a padded Column without SafeArea or scrolling. In contrast, the service pause view at `app/lib/core/widgets/states/service_paused_view.dart:37-57` already handles safe areas, scrolling, bounded width and live announcements.

**Impact and repair.** Long configuration text at large system scale can overflow in landscape or a short desktop window. Reuse the existing layout primitives and semantic announcement. Offer retry for transient errors only. Keep permanent build errors actionable without exposing sensitive configuration.

**Regression.** Exercise 320 × 240 logical pixels at 200% text scale, a notched phone in landscape and a resized desktop window. Verify that the entire message is reachable by touch, wheel and keyboard, with no overflow.

### S11 · P1 · Hidden routes can retain focus while the service is paused

**Trace.** `app/lib/app/app_widget.dart:1541-1556` hides the live route with Offstage. Flutter [keeps offstage children active](https://api.flutter.dev/flutter/widgets/Offstage-class.html), including focus and animation. The retry screen at `app/lib/core/widgets/states/service_paused_view.dart:37-59` announces itself but does not transfer focus from the previous route.

**Impact and repair.** A previously focused editor can still receive hardware keyboard input and hidden animations can continue consuming resources. Exclude hidden content from focus, move focus to the recovery view, mute offstage tickers and suspend active media through its owner. Restore focus only if the route and session are unchanged.

**Regression.** Focus a draft field, pause service, send text, Tab and Enter. Verify no draft mutation, visible keyboard focus and one retry. Confirm the field survives recovery. Measure frame activity with a playing feed underneath.

### S12 · P2 · The sign-out overlay changes the parent of the application subtree

**Trace.** `app/lib/features/auth/presentation/widgets/signing_out_overlay.dart:17-33` returns the child directly when idle and inserts a Stack when busy. The unkeyed VideoDockScope at `app/lib/app/app_widget.dart:1473-1505` therefore moves to a different depth. Flutter replaces the immediate element when its type changes. Descendants with global keys may survive reparenting.

**Impact and repair.** A failed sign-out can recreate unkeyed state around the router twice, including media and banner listeners. Keep a permanent Stack with the content in the same first slot. Toggle only the barrier and progress elements. Block background focus as well as pointer input.

**Regression.** `app/test/features/auth/presentation/widgets/signing_out_overlay_test.dart:31-67` tests the two initial states separately. Pump idle → signing out → failed with one stateful probe and assert one initialization, no intermediate disposal, preserved draft and blocked keyboard activation.

## Cross-platform verification plan

These are manual checks to run when implementing the changes. No physical device or browser behavior was measured here.

| Platform | Scenario and acceptance criteria |
|---|---|
| Web | Delay persistence in a fresh tab, open a valid shared URL, then switch accounts in another tab. Verify the original target is resolved only for the current authorized account. Back, forward and reload must never reveal prior content. Check keyboard focus, wheel scrolling and narrow-window recovery. See `app/lib/core/router/app_router.dart:438-466` and lines 482–545. |
| iOS | Cold launch offline with a queued photo. Background during restoration, resume, then cancel or fail sign-out. Verify safe areas at large text sizes, swipe-back behavior, preserved work, one subscription refresh and push recovery. |
| Android | Recreate the activity during startup and rotate with the keyboard open. Exercise hardware Back during sign-out, resume from PiP and switch accounts while push deletion is delayed. Expect no stale preview, duplicate navigation or cross-account state. Lifecycle hooks are in `app/lib/app/app_widget.dart:1267-1286` and `app/lib/app/bootstrap.dart:462-480`. |

Use supported push configurations for these checks. `app/lib/app/bootstrap.dart:712-717` disables the adapter with emulators. `app/lib/features/notifications/data/push_messaging.dart:148-161` includes Web, iOS and Android in the supported platform check.

## Maintainability and ownership boundaries

The current split lets bootstrap, the auth bridge and the widget each act on a different view of the same transition. S2–S7 show why ownership matters. Proposed extractions below are future work. Keep the existing public constructors until the regression cases pass.

| Current responsibility | Proposed target and invariant |
|---|---|
| `app/lib/app/bootstrap.dart:136-304` | `app/lib/app/startup/startup_coordinator.dart` owns initialization, retry and milestone reporting. `app/lib/app/startup/startup_view.dart` renders progress, configuration failure and retry. |
| `app/lib/app/bootstrap.dart:330-480` and `app/lib/app/bootstrap.dart:852-869` | `app/lib/app/app_runtime.dart` retains subscriptions, AppLifecycleListener and disposers. Detach observers before closing dependencies. Preserve the separate vault queue and its explicit-end semantics. |
| `app/lib/app/session_wiring.dart:421-523` | `app/lib/app/session/session_coordinator.dart` owns the transition number, verified cache owner and ready signal. Keep immediate epoch invalidation. A failed transition must never authorize readers. |
| `app/lib/app/app_widget.dart:716-815` and `app/lib/app/app_widget.dart:843-872` | `app/lib/app/session/account_bindings.dart` owns synchronous in-memory reset and starts restores only for the accepted session. Keep public-ID invalidation separate from full sign-out as defined at `app/lib/core/storage/session_epoch.dart:23-45`. |
| `app/lib/app/app_widget.dart:873-895`, `app/lib/app/app_widget.dart:976-1113` and `app/lib/app/app_widget.dart:1115-1205` | `app/lib/app/session/push_binding.dart` serializes registration, owns callbacks and emits navigation intents. `app/lib/app/session/ready_bindings.dart` consumes owner-tagged profile, billing and badge updates. |
| `app/lib/app/app_widget.dart:1301-1439` and `app/lib/app/app_widget.dart:1472-1510` | `app/lib/app/app_providers.dart` exposes borrowed services without closing them. `app/lib/app/app_overlays.dart` keeps stable child positions and handles focus. Leave AppWidget responsible for composition, theme and router lifetime. |

## Verification

Ran on Linux with Flutter 3.50.0 and Dart 3.14.0 in a disposable checkout of the same commit. Commands below use the app directory. The SDK's cached Flutter tool snapshot ran the Flutter commands with an isolated home and package cache.

| Command | Outcome |
|---|---|
| `flutter pub get --enforce-lockfile` | Resolved the locked dependencies. Pub reported 75 packages with newer versions outside current constraints. |
| `flutter test --no-pub -j 2 -r expanded test/app` | 268 passed, 0 failed, 0 skipped. |
| `flutter test --no-pub -j 1 -r expanded test/features/auth/presentation/bloc/auth_bloc_test.dart test/features/notifications/presentation/push_cubit_test.dart test/core/storage/cache_database_open_test.dart` | 118 passed, 0 failed, 0 skipped. Three Drift debug warnings. |
| `dart analyze lib/app lib/main.dart test/app` | 0 issues, exit 0. |

The three warnings arose during simulated failed opens. One stack points to the Dart fallback at `app/test/core/storage/cache_database_open_test.dart:245-262` and lines 307–312. Two point to the failed disk and replacement memory instances at `app/test/core/storage/cache_database_open_test.dart:72-99` and lines 403–410. Drift warns when multiple instances of the same database class exist. The traces do not establish shared executors or corruption. Verify close ordering and executor identity in the storage audit before considering any warning suppression.

The 386 passing tests cover existing behavior. The failure sequences proposed in S1–S12 were derived from code inspection. No new regression tests or application edits were made. The test checkout had no tracked changes after verification.

**Review gate** — Stop after Module 1. Module 2, authentication, onboarding and identity, awaits explicit approval.
