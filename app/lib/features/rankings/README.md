# rankings

Top creators by city, state and country, a creator's place, and taking part.

| | |
|---|---|
| Backend | [rankings](../../../../backend/internal/rankings/README.md) |
| Feature flags named here | `rankings` |
| Uses features | [beacons](../beacons/README.md), [onboarding](../onboarding/README.md), [auth](../auth/README.md) |
| Used by | [articles](../articles/README.md), [posts](../posts/README.md), `lib/core`, `lib/app` |
| Tests | `app/test/features/rankings/` |

## Key files

| Path | Role |
|---|---|
| `data` | `RankingsRepository`, the last boards kept on the device, and `content_signal_reporter.dart` |
| `domain` | Models, featured cities, the flag |
| `presentation/*.dart` | The boards, one creator's place, choosing a region, error texts |
| `presentation/bloc` | The boards and a creator's place |
| `presentation/widgets` | Podium, rows, history, "your place", the rules for points |

<details><summary>RPCs it calls</summary>

- **RankingService**: clearRankingRegion, getCreatorBreakdown, getLeaderboard, recordContentSignal, setRankingRegion

</details>

## How to extend

- **A change to the rules for points:** update `points_rules.dart` together with the server and the design note.

## Watch out

- A person appears only after choosing to take part. Do not suggest a region from their saved area.
- Boards change once a day, so the stored board is shown first.

## See also

- [RANKINGS.md](../../../../docs/design/RANKINGS.md)
