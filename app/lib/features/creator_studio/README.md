# creator_studio

The Creator Studio page. It is a frame: the numbers come from `creator_insights`. It shows when the `shells` or the `creator_insights` flag is on.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md) |
| Uses features | [creator_insights](../creator_insights/README.md), [onboarding](../onboarding/README.md) |
| Used by | `lib/core` |
| Tests | `app/test/features/creator_studio/` |

## Key files

| Path | Role |
|---|---|
| `presentation/creator_studio_screen.dart` | The page |
| `presentation/account_card.dart` | The account overview, shown while insights are off |

## How to extend

- **A new card:** add it to the page, with its data in the feature that owns it.

## See also

- [creator-studio-follow-ups.md](../../../../docs/design/creator-studio-follow-ups.md): what is still missing
