# moderation

Reports, the cases made from them, decisions against accounts, appeals, staff roles and the audit log. It also has "content challenges", where people review a removal.

| | |
|---|---|
| Service | `dzeroth.moderation.v1.ChallengeService`, specified in [challenges.proto](../../../proto/dzeroth/moderation/v1/challenges.proto) |
| Service | `dzeroth.moderation.v1.ModerationService`, specified in [moderation.proto](../../../proto/dzeroth/moderation/v1/moderation.proto) |
| Service | `dzeroth.moderation.v1.ModerationAdminService`, specified in [moderation.proto](../../../proto/dzeroth/moderation/v1/moderation.proto) |
| Owns (Firestore) | `reports`, `moderationCases`, `enforcements`, `accountRestrictions`, `staffRoles`, `moderationAudit`, `reporterStats`, `challenges`, `reviewers` |
| Feature flags named here | `reports`, `report_integrity`, `content_challenges` |
| In the app | [moderation](../../../app/lib/features/moderation/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | `Service`, `Ops` (for `opsctl`) and what can be reported |
| `server.go`, `service.go` | `ReportContent` |
| `admin_server.go`, `case.go`, `case_firestore.go`, `page_token.go`, `hold_firestore.go` | The moderation console: cases and their states, and the hold that keeps evidence |
| `enforcement.go`, `enforcement_server.go`, `enforcement_firestore.go`, `restrictions.go` | Decisions against an account, appeals, and the cached check the API makes on each call |
| `staff.go`, `staff_firestore.go`, `audit.go` | Staff roles and the audit log |
| `article.go`, `beacon.go`, `community.go`, `list.go`, `message.go` | One file per kind of thing that can be reported |
| `integrity.go`, `linkrisk.go` | How much a report weighs, and warning signs in links |
| `challenges.go`, `challenges_server.go`, `challenges_firestore.go` | Content challenges |
| `purge_review.go` | What account deletion removes from reporter scores, reviewers and challenges |
| `repo_firestore.go`, `export.go` | Storage and export |

<details><summary>RPCs</summary>

- **ChallengeService**: CreateChallenge, RespondToChallenge, VoteChallenge, GetPostModLog, ListPendingChallenges
- **ModerationService**: ReportContent, GetMyEnforcements, SubmitAppeal
- **ModerationAdminService**: GetStaffRole, ListCases, GetCase, ClaimCase, ReleaseCase, ResolveCase, EnforceAccount, ListAppeals, ResolveAppeal, SetContentLockdown

</details>

## Dependencies

- [identity](../identity/README.md): the reported account
- [posts](../posts/README.md): the reported post, by the visibility rule, and takedown

## How to extend

- **Something new to report:** add a `TargetType` and a lookup interface in a file like `list.go`, implement it in the owner module (`report.go` there), and join them in `internal/apiserver/moderation/`.
- **A new kind of decision:** `enforcement.go`, then what it blocks in `internal/apiserver/restrictions_interceptor.go`.

## Watch out

- Never return who reported something, or anything that lets the reported person work it out.
- Every staff RPC reads the role on the server. The console in the app is not a security boundary.
- The audit log is append-only. Changes to cases, reports and roles write their entry in the same transaction. A content
  lockdown and the enforcement commands of `opsctl` write it afterwards, so that entry can be missing if the write fails.
- The package comment and the proto header still say that there are no moderator RPCs. That is out of date: `ModerationAdminService` has them.

## See also

- [moderation-staff-and-audit.md](../../../docs/runbooks/moderation-staff-and-audit.md)
