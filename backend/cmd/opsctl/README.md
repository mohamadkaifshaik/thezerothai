# opsctl

The command-line tool for operating Dzeroth: moderation, repairs and one-off jobs. It runs on the operator's machine with
their own Google credentials. It is never deployed.

```bash
cd backend && go run ./cmd/opsctl
```

With no arguments it prints every command and its flags. That output is the reference; this page only says where things are.

## Before you run anything

- `--project` is always required. For a production project it also asks you to type a confirmation.
- Use `--dry-run` first. Commands that do not support it reject it. The `recount-*` commands work the other way round: they
  only print until you add `--write`.
- Moderation commands also need `--actor`, the staff member who is acting. It goes into the audit log.
- To try a command safely, start `make emulators` and set both `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` and
  `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`, with `--project demo-dzeroth-local`. Without the second one, `opsctl` looks for
  real Google credentials.

## Which file has which command

| Area | Commands | Files |
|---|---|---|
| Moderation | `reports`, `takedown-post`, `restore-post`, `suspend-user`, `unsuspend-user`, `clear-profile-fields`, `challenges` | `moderation.go`, `clear_profile.go`, `challenges.go` |
| Staff and audit | `staff`, `audit` | `staff.go` |
| One kind of content | `beacon`, `community`, `lists`, `messages`, `story`, `trends` | `beacon.go`, `community*.go`, `lists.go`, `messages*.go`, `story.go`, `trends.go` |
| Accounts | `identity`, `public-id`, `check-t26` | `identity_*.go`, `public_id.go`, `t26.go` |
| Repair counters | `recount-*`, `graph-verify` | `recount_*.go`, `shares.go`, `list_follows.go`, `graph_verify.go` |
| Media clean-up | `media-orphan-sweep`, `backfill-media-orphans`, `count-unscreened-media` | `media_orphans.go`, `media_unscreened.go` |
| Fill in a new field on old data | `backfill-*`, `search backfill-name-keys` | `backfill.go`, `backfill_public_ids.go`, `name_keys.go` |
| Erase and export by hand | `purge-graph`, `export-graph`, `purge-posts`, `export-posts` | `main.go` |
| Launch | `waitlist`, `rankings` | `waitlist.go`, `rankings.go` |

`main.go` opens the connections and picks the command.

## Dependencies

The modules under `internal/`. Each owns its data, so `opsctl` calls an interface of that module and never writes a document
itself.

## How to extend

1. Put the work in the module that owns the data, behind a small interface.
2. Add the interface to `backends` in `main.go` and set it in `openFirestore`.
3. Write the command in its own file: check the arguments before opening a connection, support `--dry-run`, and print counts
   rather than user ids.
4. Add its usage text and test it with a fake, as the files here do.

## Watch out

- `lockdown-post` and `unlock-post` are in the usage text, but do not work yet: the list of accepted commands in `run`
  (`main.go`) lacks them, so they answer "unknown command".
- The API is another process. It may serve a cached copy for up to a minute after you change something.
- Never print a user id, handle or message text unless that is the purpose of the command.

## See also

[moderation-staff-and-audit.md](../../../docs/runbooks/moderation-staff-and-audit.md),
[account-deletion-requests.md](../../../docs/runbooks/account-deletion-requests.md),
[engagement-counter-repair.md](../../../docs/runbooks/engagement-counter-repair.md) and the other
[runbooks](../../../docs/README.md#runbooks), which say when to use which command.
