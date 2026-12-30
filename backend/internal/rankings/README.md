# rankings

Weekly and monthly top creators for a city, a state and the country. Only people who chose to take part appear.

| | |
|---|---|
| Service | `dzeroth.rankings.v1.RankingService`, specified in [rankings.proto](../../../proto/dzeroth/rankings/v1/rankings.proto) |
| Owns (Firestore) | `rankingsProfiles`, `rankingsEvents`, `rankingsDaily`, `rankingsSnapshots`, `rankingsUserRanks`, `rankingsMeta` |
| Feature flags named here | `rankings` |
| In the app | [rankings](../../../app/lib/features/rankings/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl`, `cmd/seedrankings` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go` | Interfaces, scopes and documents |
| `handler.go`, `service.go` | Handlers and reads |
| `scoring.go`, `tally.go`, `pair_limit.go` | Points, which posts count, and the limit on what one fan can give |
| `rollup.go`, `publication.go`, `weeks.go` | Building the boards, publishing them at once, the weekly place |
| `geo.go`, `city_names.go`, `lifecycle.go` | Regions, old names for cities, and changing region |
| `repo_firestore.go`, `public_preview.go`, `seed.go` | Storage, the public page, demo data |

<details><summary>RPCs</summary>

- **RankingService**: GetLeaderboard, GetCreatorBreakdown, SetRankingRegion, ClearRankingRegion, RecordContentSignal

</details>

## Dependencies

- [identity](../identity/README.md): profiles and status
- [location](../location/README.md): the city catalogue

## How to extend

- **Change how points work:** `scoring.go` and `tally.go`, and update the points page in the app (`points_rules.dart`) and the design note.
- **A new source of points:** call `ScoreWriter` from an adapter in `internal/apiserver/rankings_wiring.go`.

## Watch out

- Rankings never use the area someone saved for plans nearby. That was given for another purpose.
- Days follow Indian time (IST), not UTC.
- A board shows only when enough creators, with enough different people behind them, have points.

## See also

- [RANKINGS.md](../../../docs/design/RANKINGS.md)
- [rankings-release.md](../../../docs/runbooks/rankings-release.md)
