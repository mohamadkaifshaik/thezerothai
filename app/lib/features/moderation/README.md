# moderation

Reporting something, seeing decisions about your account, appealing, and the console for staff.

| | |
|---|---|
| Backend | [moderation](../../../../backend/internal/moderation/README.md) |
| Feature flags named here | `content_challenges`, `reports` |
| Uses features | [auth](../auth/README.md), [settings](../settings/README.md), [communities](../communities/README.md), [posts](../posts/README.md), [onboarding](../onboarding/README.md) |
| Used by | [account](../account/README.md), [posts](../posts/README.md), [settings](../settings/README.md), [articles](../articles/README.md), [messages](../messages/README.md), [profile](../profile/README.md), [beacons](../beacons/README.md), [communities](../communities/README.md), [lists](../lists/README.md), [engagement](../engagement/README.md), [search](../search/README.md), [timeline](../timeline/README.md), `lib/app`, `lib/core`, `lib/shared` |
| Tests | `app/test/features/moderation/` |

## Key files

| Path | Role |
|---|---|
| `data` | `ModerationRepository` for everyone, `ModerationAdminRepository` for staff |
| `domain` | Reasons, wording of decisions, rules, the log of a post |
| `presentation/*.dart` | The report sheet, the account status page, the appeal sheet, a post's log |
| `presentation/bloc` | Reporting, status, appeal |
| `presentation/console` | The staff console: queues, one case, the decision |

<details><summary>RPCs it calls</summary>

- **ChallengeService**: getPostModLog
- **ModerationAdminService**: claimCase, enforceAccount, getCase, getStaffRole, listAppeals, listCases, releaseCase, resolveAppeal, resolveCase
- **ModerationService**: getMyEnforcements, reportContent, submitAppeal

</details>

## How to extend

- **Something new to report:** open `report_sheet.dart` with its target type; the reasons are in `report_rules.dart`.
- **A new decision for staff:** `case_decision.dart` and `case_decision_form.dart`.

## Watch out

- The console only hides what a person may not do. The server checks the role on every call.
- Two people can open one case. An old version is refused with `ModerationConflictException`: load it again.

## See also

- [moderation-staff-and-audit.md](../../../../docs/runbooks/moderation-staff-and-audit.md)
