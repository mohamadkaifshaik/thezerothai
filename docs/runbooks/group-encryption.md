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
