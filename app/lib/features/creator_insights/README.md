# creator_insights

A creator's own numbers for 7 or 28 days: views, likes, new followers and top posts.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md) |
| Feature flags named here | `creator_insights` |
| Uses features | [onboarding](../onboarding/README.md) |
| Used by | [creator_studio](../creator_studio/README.md), `lib/app`, `lib/core` |
| Tests | `app/test/features/creator_insights/` |

## Key files

| Path | Role |
|---|---|
| `data` | The one call, behind its flag |
| `domain` | The flag |
| `presentation/bloc` | Loads a window and keeps its last answer |
| `presentation/widgets` | The chart, tiles and top posts |

<details><summary>RPCs it calls</summary>

- **IdentityService**: getCreatorInsights

</details>

## How to extend

- **A new number:** the server first (`insights.go`), then a tile.

## Watch out

- Shown inside `creator_studio`. It has no screen of its own.

## See also

- [creator-insights-rollout.md](../../../../docs/runbooks/creator-insights-rollout.md)
