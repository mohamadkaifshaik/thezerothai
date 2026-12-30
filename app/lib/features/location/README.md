# location

The area a person picks from a list, and their consent to use it. The app never reads the device's position.

| | |
|---|---|
| Backend | [location](../../../../backend/internal/location/README.md) |
| Feature flags named here | `location` |
| Uses features | [onboarding](../onboarding/README.md), [auth](../auth/README.md), [settings](../settings/README.md) |
| Used by | [beacons](../beacons/README.md), [search](../search/README.md), [settings](../settings/README.md), [profile](../profile/README.md), [onboarding](../onboarding/README.md), [home](../home/README.md), `lib/core`, `lib/app` |
| Tests | `app/test/features/location/` |

## Key files

| Path | Role |
|---|---|
| `data` | `LocationRepository`, and a stored copy of the list of places |
| `domain` | Search over the list, models, wording |
| `presentation/*.dart` | The explanation, the picker, the setting, the step at sign-up |
| `presentation/bloc` | The picker and the setting |
| `presentation/widgets` | Rows, the notice, the small map |

<details><summary>RPCs it calls</summary>

- **BeaconService**: listAreaPlanCounts
- **LocationService**: clearArea, getLocationSettings, listAreas, setArea

</details>

## How to extend

- **A new use of the area** needs a new purpose in the consent, on both sides. Talk to the owner first.

## Watch out

- No permission, text or package for the device's location may be added. A guard test checks it.
- Seeing and withdrawing the consent must work even when the flag is off, so those two calls skip the gate.

## See also

- [LOCATION.md](../../../../docs/design/LOCATION.md)
