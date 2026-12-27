# Group encryption: what the logs say and what to do

An encrypted group is one MLS group. Every membership or key change is a *commit* that every device applies in order. The server orders commits and checks their readable header; it cannot see whether the encrypted part is good. If a member's app sends one no device can apply, each device stops there, keeps its history, and tells the server.

## Log lines (service `api`)

| `jsonPayload.message` | Level | When |
|---|---|---|
| `messaging_group_commit_refused` | WARN, INFO for `stale_epoch` | The server did not store a commit. `reason`: `not_mls`, `wire_format`, `content_type`, `epoch_mismatch`, `group_id_mismatch`, `welcome_target`, `not_admin`, `stale_epoch` (a normal lost race) |
| `messaging_group_bad_commit` | WARN | A device could not apply a stored commit. `sender_uid_hash` and `sender_device_hash` say whose device sent it |
| `messaging_group_rejoin` | INFO | A device asked to be added again. `reason`: `bad_commit` or `state_lost` |
| `messaging_group_reset` | INFO | An admin reset the encryption. `devices_welcomed`, `devices_waiting` (added next by any member's app) |

Every line carries `group_hash`, `generation`, `epoch`, `uid_hash` and `device_hash`. They are keyed hashes. To find one group, person or device (needs `CURSOR_HMAC_KEY` of that project):

```bash
opsctl messages loghash GROUP_ID
```

```bash
opsctl community loghash --user UID --device DEVICE_ID
```

Logs Explorer, groups that stopped:

```
resource.type="cloud_run_revision" jsonPayload.message="messaging_group_bad_commit"
```

## Metrics and alerts

Terraform module `monitoring`, section 20. The metrics exist in every environment and are free. Their labels are a line name, a reason or a method: no person, group or device, not even a hash.

| Metric (`logging.googleapis.com/user/…`) | Counts | Labels |
|---|---|---|
| `messaging_group_repair` | The four lines above | `event`, `reason` |
| `messaging_stale_epoch` | Every `STALE_EPOCH` answer, one-to-one and group, sends and commits (request line, `error_reason`) | `rpc` |
| `messaging_read_rate_limited` | Message reads refused by the caller's per-minute limit (request line, `rate_limit="user"`) | `rpc` |

A refused group commit with `stale_epoch` is in the first two metrics. Do not add them up.

The two alerts are behind `enable_messaging_alerts` (billable; prod only). Each threshold is a variable of the module.

| Alert | Opens when |
|---|---|
| Encrypted groups need attention | In 1 hour: any `bad_commit`; more than 5 commits refused for a reason other than `stale_epoch`; more than 30 rejoins; more than 3 resets |
| Message calls refused in numbers | More than 200 `STALE_EPOCH` in 1 hour, or more than 60 reads over the limit in 10 minutes |

The thresholds are first guesses, made before there was traffic. Look at the metrics after a week and set them.

What to do for the second alert:

- `STALE_EPOCH`: see which `rpc` it is and whether it began with an app release. Single ones are normal: two members acted at once and the app tries again.
- Read limit: open chats and groups poll when there is no push, up to 15 calls a minute each, and share 30 a minute for each person on each instance (`RATE_LIMIT_MESSAGES_READ_PER_MIN`). A few `uid_hash` with many hits: an app that polls too often. Many people: the limit is too low.

**Not counted:** messages set aside on a device (see "The outbox"). Only the device knows, and the app sends no such number to the server.

## Reading them

- One device reports a commit and nobody else does: that device's own state was the problem. A member's app adds it back; nothing to do.
- Several devices report the same `generation` and `epoch`: the commit is bad for everyone. An admin sees "Reset encryption" in the group.
- One `sender_device_hash` across groups: that device's app is faulty or hostile. Removing the device (or restricting the account) stops it.
- Many `messaging_group_commit_refused` with a header reason: an app build is sending malformed commits. The groups are safe.

## The reset

`ResetGroupEncryption` is behind `FEATURE_GROUPS_RESET` (default off, needs `FEATURE_GROUPS`). It starts the next generation with new keys; everyone sees who did it. Turn the flag on only when every app build in use follows a new generation (messaging P0.3 or later, enforced with the messaging client floor): an older build stays stuck in a group that was reset. Turning it off later is safe: groups already reset keep working, and devices still ask to be added again.

## The outbox

With `FEATURE_GROUPS_OUTBOX` (default off, needs `FEATURE_GROUPS`) the app stores a message to an encrypted group in its vault before it sends it. The message shows at once, survives the app being closed, and goes out in order when the network is back. Edits, reactions and timer changes go the same way. The server checks no flag on `SendGroupMessage`: it only tells the app, in `GetMe`.

- One message has one idempotency key and one ciphertext for every try. After `STALE_EPOCH` the app encrypts it again under a new key; the server answers a stored key before it looks at the epoch, so the old key cannot have been stored.
- A refused message holds the ones behind it until its sender sends it again or discards it.
- A message that no longer opens on the device holds the others until the next launch of the app. Then, if the vault's own key check passes, it is set aside: "One message couldn't be sent from this device", with Delete.

Turning the flag off is safe at any time: what is queued still goes out, and messages written meanwhile go behind it. **Before you ship an older app build**, turn the flag off and give devices time to come online. A build from before P0.4 leaves queued group messages where they are (it neither sends nor deletes them), and they go out after the next update.

## Groups in prod

The ceiling (`scripts/promotion/flag-ceiling.json`) allows `GROUPS`, `GROUPS_OUTBOX` and `GROUPS_RESET` for an allowlist of at most 6 people. The ceiling turns nothing on. To start:

1. Release a version with messages P0 (P0.6 or later) and promote it to 100%. Everyone on the list installs that app build.
2. Apply the Terraform of the metrics and alerts above, so that a stopped group is seen.
3. Set in prod's `terraform.tfvars`, with the same Firebase uids in all three lists (step 1 is what makes the reset safe: nobody on the list has an app from before P0.3):

   ```hcl
   feature_groups                  = "allowlist"
   feature_groups_allowlist        = "<uid-1>,<uid-2>"
   feature_groups_outbox           = "allowlist"
   feature_groups_outbox_allowlist = "<uid-1>,<uid-2>"
   feature_groups_reset            = "allowlist"
   feature_groups_reset_allowlist  = "<uid-1>,<uid-2>"
   ```

   They need `messaging`, `e2ee_dm` and `e2ee_required` as well: groups work only where messaging is on, and prod messaging is always encrypted (`validate-revision.sh` refuses anything else). Look at the plan, then apply.

What to know while it runs:

- Only people on the list can be added to a group. Someone taken off the list can still leave.
- A group stopped by a bad commit is started again by an admin of it who is on the `GROUPS_RESET` list. **With the reset off it stays stopped**: its history stays readable, and the people in it can start a new group.
- To stop: set `feature_groups_outbox` to `off`, wait until everyone has been online, then `feature_groups`.
- Do not serve a server older than P0.3 (`4f329b53`) with the flag on. `rollback_floors` refuses that on dev. **The prod workflows do not check it**: a prod revision from before the flag was set has groups off by itself and is safe; for any other, turn the flag off first.
