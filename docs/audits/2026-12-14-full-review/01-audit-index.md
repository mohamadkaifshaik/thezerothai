# Phase 1 · Audit index

All 25 modules in the [approved queue](00-repo-map.md) were reviewed at [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2). Approval for the remaining modules supersedes the review prompts in the map and first report. This completes the audit phase. The roadmap and implementation remain separate phases.

**59 findings** across the reports. Severity describes potential impact. The same underlying failure can affect multiple workflows. None of these counts measures incident frequency.

## Four critical findings

- [Startup S1](01-audit-startup-session.md) — A provisional null restore can trigger deletion of pending posts and photos. Preserve the queue without exposing it until ownership is confirmed.
- [Startup S2](01-audit-startup-session.md) — Onboarding can proceed after both the claim and the fallback wipe fail. Require verified ownership or an isolated replacement before allowing reads.
- [Startup S3](01-audit-startup-session.md) — A different first live user can inherit in-memory relationship state. Check the primed owner before any lookup.
- [Publishing 12.1](01-audit-composition.md) — A retry can reach the server after the local attempt marker failed to save. Return the failed write to the sender and retain the operation key.

These are source-based failure paths. No production data loss, disclosure or duplicate publication was observed. The reports contain the line references, preconditions, proposed remedies and regression cases.

## Reports and test evidence

P0 covers critical integrity and isolation risks. P1 covers user-visible reliability and parity. P2 covers narrower correctness and maintainability issues. P3 covers test, delivery and monitoring gaps.

The last column shows passing test lines for **one related file** in the [six Flutter shards](https://github.com/mohamadkaifshaik/thezerothai/actions/runs/49245100726). It is neither a coverage percentage nor proof that the proposed edge cases ran. After resolving dependencies in `app/`, run the linked test from there using its relative path, for example `flutter test --no-pub test/features/auth/presentation/bloc/auth_bloc_test.dart`.

| # | Report | P0 | P1 | P2 | P3 | Example test file · passes |
|---:|---|---:|---:|---:|---:|---|
| 1 | [Startup and session ownership](01-audit-startup-session.md) | 3 | 6 | 3 | 0 | [auth_bloc_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/auth/presentation/bloc/auth_bloc_test.dart) · 63 |
| 2 | [Authentication, onboarding and identity](01-audit-authentication.md) | 0 | 2 | 0 | 0 | [auth_repository_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/auth/data/auth_repository_test.dart) · 66 |
| 3 | [API transport and platform middleware](01-audit-api-transport.md) | 0 | 1 | 1 | 0 | [service_paused_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/core/network/service_paused_test.dart) · 9 |
| 4 | [Storage and offline recovery](01-audit-storage.md) | 0 | 2 | 0 | 0 | [session_memory_executor_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/core/storage/session_memory_executor_test.dart) · 9 |
| 5 | [Vault, device keys and crypto adapters](01-audit-vault-keys.md) | 0 | 2 | 0 | 0 | [guarded_crypto_engine_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/core/crypto/guarded_crypto_engine_test.dart) · 14 |
| 6 | [Encrypted send and receive](01-audit-encrypted-messaging.md) | 0 | 1 | 0 | 0 | [encrypted_sender_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/messages/domain/e2ee/sender/encrypted_sender_test.dart) · 77 |
| 7 | [Group membership](01-audit-group-membership.md) | 0 | 1 | 1 | 0 | [group_crypto_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/messages/groups/group_crypto_test.dart) · 28 |
| 8 | [Inbox, threads and realtime](01-audit-inbox-realtime.md) | 0 | 1 | 1 | 0 | [conversations_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/messages/presentation/bloc/conversations_cubit_test.dart) · 29 |
| 9 | [Navigation and shared UI](01-audit-navigation.md) | 0 | 1 | 0 | 0 | [app_router_deep_link_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/core/router/routes/app_router_deep_link_test.dart) · 45 |
| 10 | [Media capture and processing](01-audit-media-processing.md) | 0 | 1 | 0 | 0 | [attachments_cubit_video_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/media/presentation/bloc/attachments_cubit_video_test.dart) · 11 |
| 11 | [Media presentation](01-audit-media-presentation.md) | 0 | 1 | 1 | 0 | [post_video_viewer_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/posts/presentation/media_viewer/post_video_viewer_test.dart) · 37 |
| 12 | [Composition and publishing](01-audit-composition.md) | 1 | 1 | 0 | 0 | [post_sender_offline_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/posts/presentation/composer/post_sender_offline_test.dart) · 41 |
| 13 | [Posts, threads and engagement](01-audit-threads-engagement.md) | 0 | 1 | 0 | 0 | [thread_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/posts/presentation/thread/thread_cubit_test.dart) · 17 |
| 14 | [Timeline and home](01-audit-timeline-home.md) | 0 | 1 | 1 | 0 | [timeline_cubit_follow_refresh_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/timeline/presentation/bloc/timeline_cubit_follow_refresh_test.dart) · 4 |
| 15 | [Profile, graph and lists](01-audit-profile-graph-lists.md) | 0 | 1 | 1 | 0 | [profile_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/profile/presentation/bloc/profile_cubit_test.dart) · 14 |
| 16 | [Communities](01-audit-communities.md) | 0 | 1 | 1 | 0 | [community_detail_cubit_refresh_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/communities/presentation/bloc/community_detail_cubit_refresh_test.dart) · 2 |
| 17 | [Notifications](01-audit-notifications.md) | 0 | 2 | 0 | 0 | [notifications_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/notifications/presentation/notifications_cubit_test.dart) · 10 |
| 18 | [Search and web previews](01-audit-search-previews.md) | 0 | 2 | 0 | 0 | [recent_searches_store_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/search/data/recent_searches_store_test.dart) · 10 |
| 19 | [Articles and stories](01-audit-articles-stories.md) | 0 | 2 | 1 | 0 | [full_story_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/stories/full_story_cubit_test.dart) · 10 |
| 20 | [Location and beacons](01-audit-location-beacons.md) | 0 | 2 | 0 | 0 | [location_settings_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/location/presentation/bloc/location_settings_cubit_test.dart) · 13 |
| 21 | [Rankings and creator surfaces](01-audit-rankings-creator.md) | 0 | 1 | 1 | 0 | [creator_insights_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/creator_insights/presentation/bloc/creator_insights_cubit_test.dart) · 19 |
| 22 | [Premium and billing](01-audit-premium-billing.md) | 0 | 1 | 1 | 0 | [subscription_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/premium/presentation/bloc/subscription_cubit_test.dart) · 33 |
| 23 | [Moderation and reporting](01-audit-moderation-reporting.md) | 0 | 1 | 1 | 0 | [report_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/moderation/report_cubit_test.dart) · 11 |
| 24 | [Settings, privacy and account lifecycle](01-audit-privacy-account.md) | 0 | 2 | 1 | 0 | [data_export_cubit_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/features/account/presentation/bloc/data_export_cubit_test.dart) · 31 |
| 25 | [Operations and delivery](01-audit-operations-delivery.md) | 0 | 0 | 0 | 3 | [app_router_drafts_test.dart](https://github.com/mohamadkaifshaik/thezerothai/blob/ebd4f8eab80b392472ef529697f597e8b95a10c2/app/test/core/router/routes/app_router_drafts_test.dart) · 24 |
| | **Total** | **4** | **37** | **15** | **3** | |

## Verification boundaries

- **Local** — In the disposable checkout, `dart analyze lib` reported no issues. The [Module 1 run](01-audit-startup-session.md) recorded 386 passing Flutter tests and three Drift warnings during simulated open failures. These tests overlap CI and are counted separately.
- **Same-tree CI** — 27 jobs passed, none failed and the Android build was skipped. Flutter recorded 23,103 passes, 320 skips and zero failures. The [baseline](00-repo-map.md) gives tree identity, Go race and emulator results, Rust and browser checks, tool versions, incomplete local checks and the warning inventory. [Module 25](01-audit-operations-delivery.md) explains why missed gestures and caught exceptions matter.
- **Scope** — These are targeted source reviews of the named flows. Platform exercises and proposed fault injections are validation plans unless a report explicitly records a result. No native device UX run, iOS build, end-to-end Web UX pass, live store transaction or k6 benchmark was performed. No application, test, deployment or infrastructure changes were made.
