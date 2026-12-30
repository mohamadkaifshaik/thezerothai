# keys

This device in the encryption directory: registering it, keeping key packages in stock, removing it. It has no screens; Settings and `messages` show it.

| | |
|---|---|
| Backend | [keys](../../../../backend/internal/keys/README.md) |
| Used by | [messages](../messages/README.md), `lib/app` |
| Tests | `app/test/features/keys/` |

## Key files

| Path | Role |
|---|---|
| `data` | `KeysRepository`, the only caller of `KeyService` |
| `domain/device_keys_service.dart`, `domain/device_keys_upkeep.dart`, `domain/device_keys_elsewhere.dart` | The life of this device's keys, daily upkeep, and what other devices did |
| `domain` | Key packages in batches, limits, signed writes, removals that still have to be sent |

<details><summary>RPCs it calls</summary>

- **KeyService**: approveKeyDevice, claimKeyPackages, getKeyDevices, listMyKeyDevices, listMyKeyPackages, registerKeyDevice, removeKeyDevice, uploadKeyPackages

</details>

## How to extend

- **A new reason to remove a device:** every removal names its reason, and a guard test checks it. Add it to the proto first.

## Watch out

- Asking for someone's key package uses it up. Never call it to "check" something.
- Read [crypto/README.md](../../../../crypto/README.md) before changing the order of steps.
