# account

Leaving, or taking your data: delete the account, download the data, and the view for a restricted account.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md), [moderation](../../../../backend/internal/moderation/README.md) |
| Feature flags named here | `account_delete`, `account_lifecycle`, `export_zip` |
| Uses features | [auth](../auth/README.md), [moderation](../moderation/README.md), [settings](../settings/README.md), [premium](../premium/README.md), [beacons](../beacons/README.md), [notifications](../notifications/README.md), [onboarding](../onboarding/README.md), [posts](../posts/README.md) |
| Used by | [settings](../settings/README.md), [auth](../auth/README.md), [onboarding](../onboarding/README.md), `lib/core`, `lib/app` |
| Tests | `app/test/features/account/` |

## Key files

| Path | Role |
|---|---|
| `data` | `AccountRepository`: deletion, export, and the sessions on other devices |
| `domain` | Flags, and ending other sessions after a password change |
| `presentation/*.dart` | The deletion and export screens |
| `presentation/bloc` | `AccountCubit` and `DataExportCubit`, which checks a limited number of times if the file is ready |
| `presentation/widgets` | The restricted account view, the password question |

<details><summary>RPCs it calls</summary>

- **IdentityService**: deleteAccount, endOtherSessions, endSession, getAccountExport, getMe, listSessions, requestAccountExport

</details>

## How to extend

- **Something new in the deletion summary:** `delete_account_screen.dart`. What is really deleted is decided by the server.

## Watch out

- Deleting asks the person to sign in again first (`ReauthRequiredException`).
- One idempotency key per intent. A retry must send the same key.
