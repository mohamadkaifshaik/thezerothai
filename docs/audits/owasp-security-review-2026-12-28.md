# Dzeroth security and reliability review

**28 December 2026** · [mohamadkaifshaik/thezerothai @ 4e66ef660][repo-1] · [OWASP Cheat Sheet Series @ b6f92c7b1][owasp-2]

## Remediation update · 29 December 2026

**Keep v1.0.0 pending.** The local changes address all eight findings. They include a new promotion gate and a private staging path for scheduled photos. No changes were deployed. The [readiness record](../../releases/v1.0.0-readiness.md) still requires owner review and evidence from the target environment.

| # | Local change | Before rollout |
| --- | --- | --- |
| 1 | [Release procedure](../../releases/README.md) separates pre-tag approval, CI on the merged commit and post-tag evidence. Both promotion stages check the protected record, release run, candidate image digest, signed Android archive digest (from any attempt of that run) and successful symbol job; stage 100 also requires real-phone `devices_passed` evidence. | Configure the prod environment secret `PROD_RELEASE_EVIDENCE` for the actual build. Update it with real-phone evidence after canary verification before stage 100. |
| 2 | New password minimum is 15 Unicode code points in Flutter and Seed Studio. Existing password sign-in keeps working. The [provider script](../../scripts/auth/auth-policy.sh) sets a 4096 maximum and verifies at least 64 are allowed. | [Roll out the provider policy](../runbooks/auth-hardening-rollout.md) and test registration, changes and hosted recovery. The app sends a reset email. Firebase enforces the new password on that path. |
| 3 | [Retention checker](../../scripts/promotion/checks/check-retention.py) compares 33 TTL defaults with the exported active policies and verifies bucket access and retirement settings. | Collect [dated evidence](../runbooks/media-gc-rollout.md) for the actual project. Confirm expiry, retained drafts and cleanup over the observation period. Mark mode leaves objects stored. |
| 4 | [Upload handling](../../backend/internal/media/service.go) and [transactional reservations](../../backend/internal/media/attach.go) keep new scheduled photos in private storage with no shareable draft URLs. Publication requires the same owner and reservation. Draft lists show photo counts. Scheduling is disabled for videos in the app (matching GIFs), and `scripts/promotion/flag-ceiling.json` caps prod `SCHEDULED_POSTS` at `off` for the cutover. | Follow the [cutover procedure](../runbooks/media-gc-rollout.md#5-private-scheduled-photos). Verify private buckets and forwarding of `X-Dz-Scheduled`. After 100% cutover, add `SCHEDULED_POSTS` to `rollback_floors` before re-enabling. |
| 5 | [Creator Insights](../../backend/internal/identity/insights.go) shares matching in-flight reads, keeps refreshes independent and prevents a late result from overwriting a newer successful one. | Verify cache behavior on rollout. No database migration is needed. |
| 6 | Monitoring labels the signal as estimated staging attempts. The [rollout guide](../runbooks/creator-insights-rollout.md) and [comparison tool](../../scripts/promotion/checks/reconcile-insights.jq) distinguish attempted writes, confirmed writes and database totals. | Apply the monitoring changes through the normal infrastructure process. Hold expansion when independent counts are unavailable or materially disagree. |
| 7 | [Ranking history](../../app/lib/features/rankings/presentation/widgets/place_history.dart) uses elapsed calendar days, breaks lines across missing weeks and provides dated ranks for screen readers. | Ship with the updated client. |
| 8 | [CreatorRankCubit](../../app/lib/features/rankings/presentation/bloc/creator_rank_cubit.dart) shares one pending request per period. A late response for another period cannot replace the selected view. | Ship with the updated client. |

### Deployment decisions

- Password-only sign-in is the working assumption. Existing users can update their credentials without a forced migration.
- Private staging applies to newly reserved photos. A client waits for server acknowledgement before uploading bytes. The API withholds full-size and thumbnail links during finalization, listing, edits and unpublished account exports. Cancellation or failure clears the draft hold, allowing the normal orphan process to reclaim the photo. Publication attaches the image atomically and uses the existing audience checks.
- **Resolve legacy pending photo schedules before cutover.** The new publisher rejects photos without a private reservation. Existing links can remain usable until they expire. Coordinate old schedules with authors, drain older workers and require updated clients for new photo schedules. Each reserved image adds one transactional write at scheduling time.
- Promotion remains blocked until the release owner provides the post-build evidence. The workflow verifies matching metadata and the presence of record references. Device tests and actual Crashlytics readability require human verification.

### Local verification of the changes

- **Go** — 103 selected top-level tests passed across six packages with the race detector. The private upload, export, orphan release, duplicate request and cache ordering tests use synthetic data.
- **Firestore** — 48 selected top-level integration tests passed with the race detector against a local Firestore emulator. They covered rollback, reservation ownership, conflicting claims, concurrent publication, rescheduling, cancellation and media holds.
- **Flutter** — 324 tests passed in the focused authentication, settings, media, scheduling and rankings run. A 77-test follow-up run also passed, covering the final upload-mode and year-boundary changes and three repository guard suites. The two runs overlap. Dart analysis found no issues in the 23 changed Dart files.
- **Operations** — 16 password policy cases passed, along with release-commit, promotion evidence, storage, retention, Insights comparison and dailyStats TTL checks. The changed workflow parsed as YAML and its new shell step passed a syntax check. No live promotion was attempted.

The checks above were targeted. The full repository test suite, Terraform plan and live deployment were outside this remediation run.

The following findings and original test record describe the **28 December baseline**. Source links in those sections refer to the pinned commit. The local remediation links above refer to files in the updated working tree.

## Original priorities

| When | Suggested owner | Action | Evidence |
| --- | --- | --- | --- |
| Before tagging | Release engineering | 1. Separate the pre-tag decision from the tagged build checks | Confirmed process conflict |
| Before sign-in approval | Identity | 2. Align password length with the actual second-factor requirement | Conditional policy gap |
| Before enabling affected features | Platform and privacy | 3. Verify expiry and media cleanup in the target environment | Open deployment checks |
| Before promising private scheduling | Posts and media | 4. Decide when scheduled images should become readable | Documented product decision |
| Next backend patch | Creator Studio | 5. Prevent a late read from undoing a successful refresh | Reproduced in Go |
| Before expanding Insights | Platform | 6. Distinguish estimated staging volume from committed writes | Measured with fake batches |
| Next client patch | Rankings | 7. Preserve gaps between ranked weeks | API and display mismatch |
| Next client patch | Rankings | 8. Keep a slow response from replacing a newer ranking | Reproduced with Dart and Bloc |

The order reflects release dependencies and user impact. The last four are software reliability findings. They do not carry vulnerability scores.

## Security and release decisions

### 1. The release checklist cannot be completed in the stated order

The [checklist opening][repo-4] requires every box to be checked before merge and tag. [The final boxes][repo-5] require CI on the merged commit, the tag itself and a readable crash from the release build. The [release workflow][repo-6] requires a tag and [uploads symbols later][repo-7]. Editing the record after that changes the commit under review. This leaves the reviewer unable to truthfully certify every item in advance.

**Fix.** Keep the pre-tag record limited to decisions and evidence available before merge, including the rollback target. Run full CI on the merged commit and tag that commit. Store the CI result, built artifact digest, symbol verification and device evidence in a separate protected approval record tied to the same tag and commit. Require it before the [traffic promotion decision][repo-8]. Retain the existing commit and verdict checks.

**Verify.** Rehearse with local fixtures. A complete matching record should pass. Missing evidence, a different commit or a different artifact must stop promotion. No step should require editing a tagged file. [OWASP CI/CD Security][owasp-9]

### 2. Password policy needs an explicit decision on the second factor

The [policy script][repo-10] sets an eight-character minimum. The [signup form][repo-11] agrees and its [strength hint][repo-12] can show “Strong” at that length based on character variety. [OWASP Authentication][owasp-13] calls for at least **15 characters** when a password can be used alone. Eight is acceptable only when another factor is always required. The offline policy tests establish the project's configured baseline. They cannot establish whether the identity provider requires a second factor in production.

**Fix.** Document the enforced factor requirement. For password-only access, set the minimum to 15 in the identity provider, policy verifier, signup, reset and change flows. Allow at least 64 characters. Align the strength hint and error messages. Keep existing sign-in working during migration so users can update their credentials.

**Verify.** For password-only registration and changes, test the 14/15 boundary and a 64-character passphrase. If retaining eight, record evidence of mandatory second-factor enforcement, including recovery. Keep live settings and test credentials out of the report.

### 3. Expiry and media cleanup need deployment evidence

The earlier [Firestore audit][repo-14] left deployed expiry policies open. The current [Terraform defaults][repo-15] contain 33 distinct collection groups using `expireAt`, including the previously flagged `riskSignals`. The [module][repo-16] declares the policies. The local checks establish the intended configuration. They cannot prove that Firestore activated it.

Media also has two distinct cleanup steps. The [rollout guide][repo-17] describes a default sweep that marks unattached objects and a separate bucket rule for retired avatars. Marking alone leaves the object stored. The actual project overrides are unknown.

**Fix and verify.** Attach a dated, redacted comparison of expected and active expiry policies to the release record. Include the bucket lifecycle rule, sweep mode and backlog trend. Use synthetic data to confirm eventual expiry and that images held by pending posts survive cleanup. Follow the documented observation period before enabling deletion. Avoid treating a successful Terraform plan or an index status as proof of deletion. [OWASP File Upload][owasp-18]

### 4. Scheduling a post does not promise private image staging

The [schedule dialog][repo-19] explicitly tells authors that attached images may be available by link before publication. A [widget test][repo-20] preserves the notice. This is an acknowledged design choice. The review did not test object access or establish that any image was disclosed.

**Decision.** If authors expect an embargo, keep files in private staging until publication succeeds. Apply the final audience rules when publishing and release pending references on cancellation. If early link access remains intentional, keep the warning visible before confirmation and in every route that adds media to an existing schedule.

**Verify.** Test synthetic scheduled, rescheduled, published, cancelled and failed posts against the chosen audience policy. Include the case where the author adds an image after picking the date. [OWASP Authorization][owasp-21] · [File Upload][owasp-18]

## Application bugs and operating limits

### 5. An older Insights read can replace a newer refresh

**Reproduced on the reviewed commit.** With two overlapping reads of the same seven-day window, a manual refresh returned **200** impressions. When the earlier request finished, the next ordinary read returned **100** from the cache. That value can persist for the rest of the [60-second cache lifetime][repo-22]. This is a logical ordering problem even when the memory accesses are synchronized.

The [service][repo-23] reads the cache, performs the data load, then writes the result unconditionally. The [cache][repo-24] locks individual operations. Two loads for the same key can still finish in reverse order. The existing [refresh test][repo-25] runs requests sequentially.

**Fix.** Track request generations per creator, window and day. Commit a result only if a newer successful result has not already been stored. Make that comparison and update atomic. Share identical in-flight reads where possible and retain manual refresh semantics. Avoid holding a cache-wide lock during database reads. In a temporary Go overlay, assigning sequence numbers before reads and serializing the cache comparison and update preserved **200**. The new test and all six existing cache tests passed with that change.

**Regression test.** Use a gated fake stats reader, start a normal read, complete a refresh with newer data, then release the older read. The next normal read must retain the refreshed value. Repeat with a failed refresh and a different window to check error handling and key isolation.

### 6. The Insights budget alert counts staged operations

The [counter][repo-26] emits one event per 1,000 staged writes for each audience in each process. [The increment][repo-27] happens when code adds an operation to a batch, before commit. The [alert][repo-28] sums those events over 24 hours. The [rollout guide][repo-29] uses that metric to decide when to pause expansion.

**Measured locally.** With two fresh counters, 500 staged operations each yielded **zero** events. With one counter, 1,000 staged operations and zero actual commits still yielded **one** event. A restart loses partial counts, while a retry can count work that never committed. The source acknowledges the approximation. The operational risk comes from treating the alert as an exact spending limit.

**Fix and verify.** Label the signal as a staging estimate. Reconcile it against committed operation counts before changing the rollout. If accuracy is necessary, emit deltas after successful commits and aggregate their values. Cover restarts, failed commits and retries in a fake batch test. [OWASP Logging][owasp-30]

### 7. Missing weeks look like continuous ranking history

The [API contract][repo-31] keeps the last six weeks **with a placement**. The [rollup][repo-32] only records a positive city rank. An isolated test of [the history helper][repo-33] kept two entries dated 7 and 28 December, 21 days apart. The [screen][repo-34] counts entries to label the period. The [chart][repo-35] spaces entries evenly, and [screen readers][repo-36] get ranks without dates. A creator may see “Last two weeks” for placements three weeks apart.

**Fix and verify.** Show the actual date range with dated placements in the accessibility label. Space points by elapsed weeks and mark gaps, or label the chart “Last ranked weeks” and use a categorical display. Extend the [widget fixture][repo-37] with a skipped week, a gap across a year boundary and consecutive dates.

### 8. Quickly switching ranking periods can let an older request win

**Reproduced with controlled responses.** The [period selector][repo-38] stays available while data loads. [CreatorRankCubit][repo-39] caches only completed results. If the user selects Week, Month, then Week while the initial load is pending, two weekly requests can be in progress. Both match the selected period. In the isolated test, the newer weekly result set the state to rank **2**. The first request finished later and replaced it with **9**. Switching to Month and back still returned **9** from the cache.

**Fix and verify.** Share pending loads per period or check a per-period generation before updating the cache and display, as the [Insights client][repo-40] already does for its view. Use controlled futures in the [period-switching test][repo-41]. Complete requests in reverse order, including one stale error. In a temporary copy, checking a per-period generation before writing the cache or emitting state kept **2** through both steps. The application source was left unchanged.

## OWASP control evidence

The [system design][repo-42] places the Go API between Flutter clients and Firestore. It uses Firebase for identity, a private service for media processing and separate jobs for background work. Direct client restrictions, server-side decisions and storage lifecycle rules each need their own evidence.

| Control | What the reviewed revision provides | What to verify before release |
| --- | --- | --- |
| [Authorization][owasp-43] | [Firestore][repo-44] and [Storage][repo-45] deny direct client SDK access. The [route tests][repo-46] check that ordinary calls use middleware, internal jobs use their identity wrapper and public routes are explicitly allowed. | The Admin SDK uses server permissions. Keep end-to-end owner, other-user and membership tests for the API. The [community rule inventory][repo-47] records coverage by procedure. |
| [Authentication][owasp-48] and [session invalidation][owasp-49] | [The request chain][repo-50] includes App Check, identity verification, session and revocation checks. Tests cover [recent sign-in][repo-51] and [ended sessions][repo-52]. | Use the [sign-off plan][repo-53] to confirm both API and identity-provider settings and two-device sign-out. Preserve the seven-day observation period before enforcing App Check across shipped platforms. |
| [Input validation][owasp-54] and [workflow state][owasp-55] | [Scheduling][repo-56] normalizes time, recognizes an existing operation and checks a new request against the server clock. [Tests][repo-57] cover a retry after the lead time expires. | Retain boundary tests for a minute rollover, retry and edit. A repeated successful operation should return one stored schedule. |
| [Uploads][owasp-58] | Existing tests check [real image dimensions][repo-59] and [identifying metadata][repo-60]. | Confirm processing, delivery permissions and cleanup separately for each supported format. |
| [Error handling][owasp-61] and [logging][owasp-62] | Tests exercise [generic internal errors][repo-63] and [identifier scrubbing][repo-64]. | Use synthetic identifiers to check the final log destination and crash reporter. Confirm diagnostics retain correlation IDs without retaining personal content or tokens. |
| [Content Security Policy][owasp-65] | [Firebase Hosting][repo-66] declares an enforced policy and a separate Trusted Types trial. Both policies matched the checked loader hashes. | Verify headers on the built client and review browser reports before moving Trusted Types to enforcement. |
| [Secrets][owasp-67] and [dependencies][owasp-68] | Terraform [grants runtime access per secret][repo-69]. The [rotation guide][repo-70] covers project credentials. [CI][repo-71] defines dependency checks. | Retain effective IAM and rotation evidence, plus the dependency job results for the release commit. A checksum confirms artifact integrity only. |

## Original verification record

| Check | Result |
| --- | --- |
| Backend | Go 1.26.12 verified downloaded modules. With local test servers allowed, all 68 packages with tests passed the repository’s race-enabled, shuffled Go suite. Another 41 packages had no tests. The `pkg/platform` coverage gate passed at **87.1%** of statements against a 70% threshold. |
| Additional behavior checks | Three temporary Go tests used an overlay. The ordering assertion failed on the reviewed source as described in item 5. The metric and history checks reproduced the observations in items 6 and 7. |
| Rankings state | Dart 3.14.0, Bloc 9.2.1 and a fake repository reproduced item 8. The harness used the original Cubit and model bodies with standalone imports. It did not render the Flutter UI. |
| Offline policy and release tests | All 10 authentication policy cases passed. The release-commit, closed-rules and storage fixtures passed. The production canary and 201 CI fixtures passed. I stopped the two longer promotion simulations after 15 minutes. The aggregate fixture run is incomplete. |
| Configuration checks | Both Firebase rule files were closed. The flag registry matched 96 entries, all 159 index overrides matched the acknowledgement and the daily stats expiry check passed for both environments. |
| Web policy | All eight loader hashes matched Firebase JS SDK 12.19.0. The [hash checker][repo-72] used a temporary package map with the two required lockfile-verified archives. An independent check confirmed the only added report-only directive was the Trusted Types requirement. |

**Scope limits.** The report does not cover live Firebase settings, effective cloud IAM, production logs, mobile devices, the full Flutter or emulator suites, or cryptographic design. The baseline review made no changes to the application. Its [manual checks][repo-73] informed the remediation above. Production settings and the complete release pipeline still require separate verification.

[repo-1]: https://github.com/mohamadkaifshaik/thezerothai/commit/4e66ef660e0ed93d1ea554eb41bde7427b656e1d
[owasp-2]: https://github.com/OWASP/CheatSheetSeries/tree/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042
[repo-3]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/releases/v1.0.0-readiness.md#L41-L58
[repo-4]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/releases/v1.0.0-readiness.md#L6-L7
[repo-5]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/releases/v1.0.0-readiness.md#L53-L56
[repo-6]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/.github/workflows/release-prod.yml#L63-L74
[repo-7]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/.github/workflows/release-prod.yml#L418-L453
[repo-8]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/.github/workflows/promote-prod.yml#L194-L212
[owasp-9]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/CI_CD_Security_Cheat_Sheet.md#L60-L70
[repo-10]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/scripts/auth/auth-policy.sh#L10-L21
[repo-11]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/auth/presentation/widgets/email_password_form.dart#L74-L84
[repo-12]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/auth/presentation/widgets/email_password_form.dart#L284-L298
[owasp-13]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Authentication_Cheat_Sheet.md#L30-L41
[repo-14]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/docs/audits/firestore-performance-2026-12-23.md#L17-L24
[repo-15]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/infra/terraform/modules/firestore/variables.tf#L15-L218
[repo-16]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/infra/terraform/modules/firestore/main.tf#L33-L42
[repo-17]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/docs/runbooks/media-gc-rollout.md#L6-L33
[owasp-18]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/File_Upload_Cheat_Sheet.md#L119-L160
[repo-19]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/posts/presentation/scheduled/schedule_dialog.dart#L17-L26
[repo-20]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/test/features/posts/presentation/scheduled/schedule_dialog_test.dart#L145-L159
[owasp-21]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Authorization_Cheat_Sheet.md#L89-L107
[repo-22]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/identity/insights.go#L27-L35
[repo-23]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/identity/insights.go#L185-L202
[repo-24]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/pkg/platform/cache/lru.go#L99-L119
[repo-25]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/identity/insights_cache_test.go#L143-L177
[repo-26]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/identity/daily_stats.go#L166-L193
[repo-27]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/identity/daily_stats.go#L220-L234
[repo-28]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/infra/terraform/modules/monitoring/main.tf#L989-L1018
[repo-29]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/docs/runbooks/creator-insights-rollout.md#L32-L50
[owasp-30]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Logging_Cheat_Sheet.md#L242-L258
[repo-31]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/proto/dzeroth/rankings/v1/rankings.proto#L178-L188
[repo-32]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/rankings/rollup.go#L450-L464
[repo-33]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/rankings/weeks.go#L45-L51
[repo-34]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/rankings/presentation/screens/creator_rank_screen.dart#L185-L194
[repo-35]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/rankings/presentation/widgets/place_history.dart#L107-L118
[repo-36]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/rankings/presentation/widgets/place_history.dart#L25-L30
[repo-37]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/test/features/rankings/creator_rank_screen_test.dart#L54-L60
[repo-38]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/rankings/presentation/screens/creator_rank_screen.dart#L111-L128
[repo-39]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/rankings/presentation/bloc/creator_rank_cubit.dart#L32-L56
[repo-40]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/lib/features/creator_insights/presentation/bloc/creator_insights_cubit.dart#L99-L117
[repo-41]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/app/test/features/rankings/creator_rank_screen_test.dart#L158-L177
[repo-42]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/README.md#L62-L99
[owasp-43]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Authorization_Cheat_Sheet.md#L30-L42
[repo-44]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/firebase/firestore.rules#L6-L10
[repo-45]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/firebase/storage.rules#L5-L9
[repo-46]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/apiserver/routes_guard_test.go#L47-L100
[repo-47]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/apiserver/private_community_guard_test.go#L92-L109
[owasp-48]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Authentication_Cheat_Sheet.md#L85-L103
[owasp-49]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Session_Management_Cheat_Sheet.md#L319-L327
[repo-50]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/apiserver/chain.go#L75-L104
[repo-51]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/pkg/platform/authn/recent_signin_test.go#L61-L78
[repo-52]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/pkg/platform/authn/session_cut_test.go#L47-L76
[repo-53]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/docs/runbooks/auth-production-signoff.md#L36-L68
[owasp-54]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Input_Validation_Cheat_Sheet.md#L9-L26
[owasp-55]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/REST_Security_Cheat_Sheet.md#L116-L123
[repo-56]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/posts/service_scheduled.go#L167-L200
[repo-57]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/posts/service_scheduled_test.go#L252-L290
[owasp-58]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/File_Upload_Cheat_Sheet.md#L78-L115
[repo-59]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/media/verify_dims_test.go#L159-L180
[repo-60]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/internal/media/metascan_identifying_test.go#L113-L128
[owasp-61]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Error_Handling_Cheat_Sheet.md#L19-L41
[owasp-62]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Logging_Cheat_Sheet.md#L184-L198
[repo-63]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/pkg/platform/apierr/apierr_test.go#L45-L54
[repo-64]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/backend/pkg/platform/mw/reporterror_scrub_test.go#L22-L50
[owasp-65]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Content_Security_Policy_Cheat_Sheet.md#L98-L111
[repo-66]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/firebase.json#L85-L101
[owasp-67]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Secrets_Management_Cheat_Sheet.md#L22-L35
[owasp-68]: https://github.com/OWASP/CheatSheetSeries/blob/b6f92c7b16e6ed56c9ea3c337bd9e686e1161042/cheatsheets/Software_Supply_Chain_Security_Cheat_Sheet.md#L101-L108
[repo-69]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/infra/terraform/modules/secrets/main.tf#L25-L32
[repo-70]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/docs/runbooks/secret-rotation.md#L1-L14
[repo-71]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/.github/workflows/ci.yml#L145-L176
[repo-72]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/scripts/csp/check-firebase-loader-hashes.sh#L87-L118
[repo-73]: https://github.com/mohamadkaifshaik/thezerothai/blob/4e66ef660e0ed93d1ea554eb41bde7427b656e1d/releases/v1.0.0-readiness.md#L19-L56
