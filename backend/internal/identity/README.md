# identity

Accounts: profiles, handles, public ids, privacy, sessions and sign-in methods, creator insights, and the whole life of an account up to its deletion.

| | |
|---|---|
| Service | `dzeroth.identity.v1.IdentityService`, specified in [identity.proto](../../../proto/dzeroth/identity/v1/identity.proto) |
| Owns (Firestore) | `users`, `handles`, `publicIds`, `exports`, `privacy`, `users/{uid}/private`, `users/{uid}/dailyStats`, `riskSignals` |
| Feature flags named here | `account_lifecycle`, `account_risk`, `creator_insights`, `device_sign_out`, `dm_policy`, `export_zip`, `handle_suggestions`, `private_accounts`, `profile_extras`, `profile_snapshot`, `public_ids`, `read_receipts`, `sign_in_methods`, `sign_in_quarantine` |
| In the app | [auth](../../../app/lib/features/auth/README.md), [onboarding](../../../app/lib/features/onboarding/README.md), [profile](../../../app/lib/features/profile/README.md), [account](../../../app/lib/features/account/README.md), [settings](../../../app/lib/features/settings/README.md), [creator_insights](../../../app/lib/features/creator_insights/README.md) |
| Used by | [beacons](../beacons/README.md), [communities](../communities/README.md), [engagement](../engagement/README.md), [graph](../graph/README.md), [lists](../lists/README.md), [messaging](../messaging/README.md), [moderation](../moderation/README.md), [notifications](../notifications/README.md), [posts](../posts/README.md), [rankings](../rankings/README.md), [search](../search/README.md), [timeline](../timeline/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | The interfaces most other modules depend on: `Directory`, `Counters`, `Service` |
| `server.go`, `server_insights.go`, `server_signin_methods.go`, `service.go`, `validate.go`, `single_line_text.go`, `social_links.go` | Handlers, profile rules and text rules |
| `suggest_handles.go`, `search_handles.go`, `handle_hold.go` | Handles: suggestions, search, and the hold on a handle someone gave up |
| `publicid.go`, `service_publicid.go`, `backfill_publicid.go`, `repo_publicid_backfill.go` | The public id that replaces the Firebase uid outside the server |
| `privacy.go`, `protected_set.go`, `repo_privacy_firestore.go` | Private accounts, and the shared set of protected authors |
| `sessions.go`, `end_other_sessions.go`, `session_cut.go`, `token_validity.go`, `authadmin.go` | Sessions, signing out other devices, and the only wrapper of the Firebase Auth admin API |
| `signin_methods.go`, `repo_signin_methods.go`, `signin_quarantine.go`, `auth_baseline.go`, `auth_baseline_backfill.go`, `risk.go` | Sign-in methods, and the checks on a new one |
| `lifecycle.go`, `lifecycle_types.go`, `lifecycle_jobs.go`, `lifecycle_export.go`, `repo_lifecycle_firestore.go` | Deleting and exporting an account: the registry other modules join, and the job that runs the steps |
| `insights.go`, `daily_stats.go`, `return_rate.go` | Creator insights and usage counts |
| `profile_snapshot.go`, `media_retire.go`, `pin_job.go`, `home_tabs.go`, `ticks.go`, `brand_verified.go`, `client_floor.go` | Jobs after a profile change, pinned tabs, verification ticks, features hidden from old apps |
| `cache.go`, `directory_known_inactive.go`, `repo_firestore.go`, `repo_moderation.go` | The 60-second profile cache and storage |

<details><summary>RPCs</summary>

- **IdentityService**: CreateProfile, CheckHandleAvailability, SuggestHandles, GetMe, GetProfile, UpdateProfile, ChangeHandle, DeleteAccount, RequestAccountExport, GetAccountExport, GetCreatorInsights, ListSignInMethods, ConfirmSignInMethods, RemoveSignInMethod, EndOtherSessions, ListSessions, EndSession

</details>

## Dependencies

- [location](../location/README.md): the place catalogue, for the location label on a profile

## How to extend

- **A new profile field:** proto, `validate.go`, `service.go`, `repo_firestore.go`, and the export section in `lifecycle_export.go`.
- **Data that must go when an account goes:** implement `StepEraser` and `ExportSection` in your module, and register them in `internal/apiserver/lifecycle/`.
- **A new feature flag for the app to see:** nothing to do here. `GetMe` lists every registered flag that is on for the caller.

## Watch out

- Nearly every module depends on this one, so it may depend on almost nothing. Declare a small interface here and let the other module implement it.
- The profile cache lives 60 seconds in each process. After a write, update the cache from what you wrote.
- Keep Firebase uids inside the server. The edge translates them to public ids when `public_ids` is on.
- `authadmin.go` is the only file that may use the Firebase Auth admin client. A guard test checks it.

## See also

- [auth-hardening-rollout.md](../../../docs/runbooks/auth-hardening-rollout.md)
- [creator-insights-rollout.md](../../../docs/runbooks/creator-insights-rollout.md)
