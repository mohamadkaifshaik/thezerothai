# keys

The directory of encryption devices. Each device publishes a public key and a stock of key packages; others claim one to start an encrypted chat. The server passes on bytes it never reads.

| | |
|---|---|
| Service | `dzeroth.keys.v1.KeyService`, specified in [keys.proto](../../../proto/dzeroth/keys/v1/keys.proto) |
| Owns (Firestore) | `users/{uid}/keyDevices`, `users/{uid}/keyDevices/{id}/keyPackages`, `users/{uid}/keyDeviceRemovals` |
| Feature flags named here | `e2ee_dm`, `device_sign_out`, `device_hold`, `key_prune`, `keys_signed_writes` |
| In the app | [keys](../../../app/lib/features/keys/README.md) |
| Used by | [messaging](../messaging/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go` | Interfaces, limits, documents |
| `server.go`, `service.go` | Handlers and rules: register, look up, claim, remove |
| `claim_replay.go` | What happens when a claim is repeated |
| `approval.go`, `write_proof.go` | A device vouching for another, and signed writes |
| `group_scope.go` | Lookups on behalf of a group |
| `repo_firestore.go`, `purge.go`, `export.go` | Storage, erasure, export |

<details><summary>RPCs</summary>

- **KeyService**: RegisterKeyDevice, ListMyKeyDevices, RemoveKeyDevice, UploadKeyPackages, GetKeyDevices, ClaimKeyPackages, ApproveKeyDevice, ListMyKeyPackages

</details>

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## How to extend

- **A new rule about who may look up a device:** it goes behind `Permission` or `GroupPermission` in `api.go`, which `messaging` implements.

## Watch out

- A claim uses up a key package. A repeated or timed-out call may already have taken one.
- A device that has not been seen for 30 days drops out of claims. The app registers again when it opens.
- Removing another device (`REMOTE`) also ends the account's other sessions and their push registrations, but only when
  `device_sign_out` is on for the caller and they signed in recently. Otherwise only the encryption device goes.

## See also

- [crypto/README.md](../../../crypto/README.md)
