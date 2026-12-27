# Moderation staff roles and audit log

Every platform moderation action now runs as a named staff member and leaves an append-only audit entry.

## Roles

| Role | Can |
| --- | --- |
| `PLATFORM_MODERATOR` | read reports and evidence, resolve reports, enforce on content and accounts, read the audit log |
| `ADMIN` | everything above, plus grant and revoke staff roles |

Roles live in `staffRoles/{uid}` and are read server-side on every action. Community owners and community
moderators are not staff; their permissions in `dzeroth.communities.v1` are unchanged.

## First-time setup (once per project)

```
opsctl staff bootstrap --project dzeroth-prod --uid <founder uid>
```

Bootstrap works only while no ADMIN exists. After that, use:

```
opsctl staff grant  --project P --uid U --role PLATFORM_MODERATOR --actor <admin uid> --note "why"
opsctl staff revoke --project P --uid U --actor <admin uid> --note "why"
opsctl staff list   --project P --actor <admin uid>
```

An admin cannot change their own role.

## Running moderator commands

Every moderator command (`reports`, `takedown-post`, `restore-post`, `suspend-user`, `unsuspend-user`,
`clear-profile-fields`, `messages takedown`, `lists hide|restore`, `beacon hide|restore`,
`community suspend|restore|archive|hidden|restore-hidden`, `trends hide|unhide`) needs `--actor <your uid>`,
or `export OPSCTL_ACTOR=<your uid>` once in the shell. A command whose actor lacks the permission is refused
before anything is read.

`--actor` is attribution, not a boundary against someone holding production IAM: Application Default Credentials
can write Firestore directly. Staff without production IAM act through the admin RPCs instead.

## What is audited

`moderationAudit/{id}`, never updated or deleted, no TTL:

- `REPORT_RESOLVED`: written in the same transaction as the resolution, with prior and new state.
- `REPORT_REOPENED`: written when a reporter re-reports a resolved target; the earlier decision stays in the log.
  The reporter is never named.
- `STAFF_ROLE_GRANTED` / `STAFF_ROLE_REVOKED`.
- `ENFORCEMENT`: one per moderator write command that ran (not `--dry-run`), with outcome `OK` or `FAILED`.

If an `ENFORCEMENT` entry cannot be written, the command exits 1 with "audit entry was not written"; re-run it
(every command is idempotent).

Read the log for one target:

```
opsctl audit list --project P --target POST:<post id> --actor <uid>
```

## Concurrent moderators

Resolving a report that someone already resolved with a different resolution is refused
(`report already resolved with a different resolution`) and writes nothing; the first decision stands. The same
resolution again is a success. Commands that resolve through `--report` print a warning and keep the first decision.

## Deploy

`firebase deploy --only firestore:indexes` adds the `moderationAudit (targetKey ASC, at DESC)` index. No rules
change: clients still have no Firestore access.

## Account deletion

The `reports` step of account deletion (`PurgeReporter`) also deletes `staffRoles/{uid}` and, in every `moderationAudit`
entry that names the account as the staff actor or as an `ACCOUNT` / `STAFF` target, replaces the uid with `deleted`.
That is the only update any code path makes to an audit entry: the action, states, reason, note and time are kept, so
the decision record survives without the identity. Neither collection is exported.

## Moderation cases and the console API

Every report is folded into one case per target (`moderationCases/{caseId}`, `caseId` = SHA-256 of type and target) in
the same transaction that writes the report. The case carries the reporter count, a trust-weighted count (an account
under a day old counts 0.2, under a week 0.5, older 1), per-reason counts, a severity and a queue priority.

- Severity: `URGENT` needs an urgent reason (self-harm, illegal, violence) from at least one reporter whose account is a
  week old or more; urgent reasons from newer accounts, or a weighted count of 5 or more, give `HIGH`; else `NORMAL`.
  Reports never take anything down on their own: counts only order the queue, so a brigade of fresh accounts reaches
  `HIGH` at most.
- States: `PENDING` -> `IN_REVIEW` (ClaimCase, a 15-minute lease) -> `ACTIONED` or `DISMISSED` (ResolveCase). A new
  report on a closed case reopens it to `PENDING`; the earlier decision stays in the audit log.
- Concurrency: every transition carries `expected_version` and runs in one transaction that re-reads the caller's staff
  role, checks the version and the claim, writes the case with version + 1 and writes its audit entry. A stale version
  is `ABORTED` (`MODERATION_CONFLICT`), another moderator's live claim is `FAILED_PRECONDITION`. ResolveCase takes an
  idempotency key; a retry after success is a replay that writes nothing and does not take the post down again.
- ResolveCase resolves every OPEN report of the case (400 per transaction, 200 for messages, the rest in follow-up
  transactions of the same call) and writes one `CASE_RESOLVED` entry. Resolving the last OPEN report of a case with
  `opsctl reports resolve` (or an enforcement command's `--report`) closes the case too.
- Reporter ids are shown to `ADMIN` only; moderators see the reporter's account-age bucket.
- Closed cases expire 90 days after resolution (TTL `moderation_cases_expire_at`); open cases never expire. Account
  deletion deletes the cases about the account and releases any case it held as a moderator.

After the first deploy, fold the reports filed before cases existed:

```
OPSCTL_ACTOR=<your uid> opsctl reports backfill-cases --project P
```

It is safe to re-run: a report that already has a case is skipped.

## Enforcement

Moderators enforce against the account behind a case with `EnforceAccount` (console), under their own live claim on
the case. Every decision is one `enforcements/{id}` document the account can read (`GetMyEnforcements`) and appeal
once (`SubmitAppeal`); the account's live restrictions are summarized in `accountRestrictions/{uid}`, rewritten in the
same transaction as every decision that changes them.

| Kind | Effect | Durations |
| --- | --- | --- |
| `WARN` | recorded only | none |
| `RESTRICT_POSTING` | posts, replies, reposts, articles, plans, lists, communities, story nodes, profile edits and uploads refused | 1, 3, 7, 30 days |
| `RESTRICT_MESSAGING` | new direct and group messages refused (MLS control messages pass) | 1, 3, 7, 30 days |
| `LEADERBOARD_DISQUALIFY` | left out of every leaderboard rollup | 1, 3, 7, 30, 90 days |
| `SUSPEND_TEMPORARY` | every RPC refused but `GetMyEnforcements`, `SubmitAppeal`, `DeleteAccount` and the export of the account's own data (`RequestAccountExport`, `GetAccountExport`) | 1, 3, 7, 30 days |
| `BAN` | `opsctl suspend-user` (account SUSPENDED, posts hidden); recorded so the account sees it and can appeal | until `opsctl unsuspend-user` |

The API checks the summary on every call right after account status (`restrictions_interceptor.go`), cached per
instance for 60 s, and refuses with `PERMISSION_DENIED` + `ACCOUNT_RESTRICTED` (metadata `restriction` and `until`).
A failed read fails the call (fail closed).

Design decision (security review): a SUSPENDED or temporarily suspended account may still call `GetMyEnforcements`
and `SubmitAppeal` besides `DeleteAccount`, so it can see why and appeal. Both read or write only the caller's own
enforcement records, are bounded and idempotent.

Design decision (the owner, 2026-12-25): a SUSPENDED or temporarily suspended account may also download a copy of its
own data (`RequestAccountExport`, `GetAccountExport`), with the same rules as any account: a recent sign-in, one export at
a time, the daily cap. An account being deleted may not, because its data is being erased.

Two texts, never mixed: `note` is the moderators' own (audit log and staff view), `message_to_author` is optional and is
what the account reads with the decision (`Enforcement.message`). Neither is ever filled from the other, and the message
is not written to the audit log.

A case whose account was warned or restricted under it is closed with `ACCOUNT_ENFORCED` (ACTIONED, reports `ENFORCED`),
refused while no enforcement under it stands. `DISMISS` stays for "no rule broken".

`GetCase` also says what was decided about the account before (`account_history`, at most 20, newest first): its
enforcements and its other dismissed cases. Another moderator is not named there, only whether it was the caller.

Appeals: `ListAppeals` (oldest first) and `ResolveAppeal` (UPHOLD or OVERTURN). The moderator who issued an
enforcement cannot decide its appeal unless they are an ADMIN. OVERTURN lifts the enforcement and its restriction at
once. A BAN is overturned only with `opsctl unsuspend-user`, which lifts the record and closes a pending appeal. While
an appeal is pending the case is `APPEALED`; the decision moves it to `APPEAL_RESOLVED` (or back to `PENDING` when new
reports arrived meanwhile).

Retention: an enforcement expires 365 days after it stopped restricting (TTL `enforcements_expire_at`); an active
ban and an enforcement under appeal never expire. Account deletion deletes the account's enforcements and summary.

## Report reasons, severity and the preservation hold

| Reason | Severity |
| --- | --- |
| `CHILD_SAFETY` | URGENT from any reporter, however new. Places the preservation hold. |
| `SELF_HARM`, `ILLEGAL`, `VIOLENCE`, `CREDIBLE_THREAT` | URGENT from an established reporter (a week or older); HIGH from newer accounts, so a brigade cannot page. |
| `SPAM`, `SCAM` | HIGH when the reported snapshots' links score 3 or more (below); otherwise by volume. |
| `HATE`, `HARASSMENT`, `SEXUAL`, `IMPERSONATION`, `PRIVACY`, `OTHER` | By weighted volume: HIGH at 5 weighted reporters. |

**Link signals.** At report time the server scans the copied snapshot (never anything the client sends) for links and
records flags on the report and the case: `SHORTENER` (1), `IP_HOST` (2), `PUNYCODE` (2), `USERINFO` (3), `LOOKALIKE`
(a brand name on a domain that is not the brand's, 3), `RISKY_TLD` (1), `CREDENTIAL_BAIT` (wording that asks for a
password, recovery phrase or payment, next to a link, 2) and `MANY_LINKS` (five or more, 1). The console shows them;
they only order the queue, nothing is enforced on them. The lists live in `internal/moderation/linkrisk.go`.

**Preservation hold.** A `CHILD_SAFETY` report holds its case (`CASE_HOLD_PLACED`, actor REPORTER). While held:

- nothing of the case expires: the case, all its reports and their message evidence copies carry no `expireAt`;
- resolving the case or a report writes no expiry;
- the target's account deletion keeps the case (the reporters are still pseudonymised).

Follow your legal reporting obligations for the content (for example NCMEC or the national hotline) before acting on
the case; taking content down does not delete the preserved evidence.

An ADMIN holds a case by hand, for example on a law-enforcement preservation request, and releases it:

```
opsctl --actor <admin-uid> reports hold         --project P --id <case-id> --note "request 42, received 2026-12-13"
opsctl --actor <admin-uid> reports release-hold --project P --id <case-id> --note "request closed; counsel approved"
```

Both are audited (`CASE_HOLD_PLACED` / `CASE_HOLD_RELEASED` with the note). On release, a resolved report and its
evidence expire 90 days from the release, and an open report's evidence 180 days from it. Re-running either command is
safe and repairs an interrupted run. If a report placed a hold but clearing the older reports' expiries failed, the API
logs `moderation_hold_apply_failed` with the case id: run `reports hold` on that case.

## Group chat reports

Members report someone else's group text message (`REPORT_TARGET_TYPE_GROUP_MESSAGE`, target `<groupId>:<msgId>`).
Only that one message is copied as evidence, under the same 180-day evidence TTL as a direct message, and only a member
who could see it (sent after they joined) can report it. An encrypted group's message is reported with the reporter's
decrypted bytes and checked against the sender's report commitment, exactly like a direct message: the server never
reads group traffic otherwise. Group reports need FEATURE_GROUPS not globally off.

Take a group message down (members' devices drop it at their next sync and show "Removed by moderators"):

```
opsctl --actor <uid> messages takedown-group <groupId>:<msgId> --project P [--report <reportId>] [--note TEXT] [--dry-run]
```

## Monitoring and alerts

All metrics are free log-based metrics (`infra/terraform/modules/monitoring`, items 14, 16 and 17). Their log lines carry only enums and durations, never ids.

| Metric | From | Alert (prod, `enable_ops_alerts`) |
| --- | --- | --- |
| `moderation_report_opened` (priority urgent, high or normal) | every new or reopened report | **Urgent report waiting**: fires on each urgent report. Urgent means child safety from any reporter, or self-harm, illegal, violence or a credible threat from an account at least a week old. |
| `moderation_decisions` (line, severity, action, kind, decision) | resolved cases, enforcements, appeals submitted and decided (not replays) | none: use it for throughput and the appeal overturn rate |
| `moderation_time_to_action` (distribution, by severity) | `moderation_case_resolved` `latency_s` and `case_severity` | **Urgent cases take over an hour**: daily p95 of URGENT is over 3600 s |
| `moderation_step_failed` (line) | `moderation_hold_apply_failed`, `moderation_copy_cleanup_incomplete`, `moderation_urgent_index_missing` | **Moderation follow-up step failed**: any failure in an hour. The alert text says how to repair each. |

Queue depth is not exported as a metric yet. The console's Pending tab, and `opsctl reports list`, show it. A scheduled count by state and severity is the next step if the queue grows.
