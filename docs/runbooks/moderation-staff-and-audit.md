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
