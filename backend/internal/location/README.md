# location

The area a person chose from a list, and their consent to use it. There are no coordinates and no device positions anywhere.

| | |
|---|---|
| Service | `dzeroth.location.v1.LocationService`, specified in [location.proto](../../../proto/dzeroth/location/v1/location.proto) |
| Owns (Firestore) | `users/{uid}/locationArea`, `users/{uid}/locationConsents` |
| Feature flags named here | `location` |
| In the app | [location](../../../app/lib/features/location/README.md) |
| Used by | [beacons](../beacons/README.md), [identity](../identity/README.md), [rankings](../rankings/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/locationbackfill`, `cmd/opsctl`, `cmd/seedrankings` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go` | `Catalog`, `Reader`, documents |
| `server.go`, `service.go` | Handlers and the consent rules |
| `catalog.go`, `directory.go`, `states.go` | The list of places, built into the binary |
| `repo_firestore.go`, `purge.go`, `export.go` | Storage, erasure, export |
| `areas` | The data: `areas.json`, its version hash and the list of ids ever used |

<details><summary>RPCs</summary>

- **LocationService**: GetLocationSettings, SetArea, ClearArea, ListAreas, SearchLocations, ResolveLocation, ListCountries, ListRegions, ListCities

</details>

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## How to extend

- **Add a place:** edit `areas/areas.json`, append its id to `areas/ids.lock` and add a version line to `areas/areas.sha256`. The tests in `catalog_test.go` say what is missing.

## Watch out

- An id is permanent. To remove a place, mark it `retired`.
- Reading the setting and withdrawing consent must work even when the flag is off.
- No area id may appear in a log, and no one but its owner may see a person's area.

## See also

- [LOCATION.md](../../../docs/design/LOCATION.md)
