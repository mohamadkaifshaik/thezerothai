# home

The Home screen: the Following feed, and tabs for pinned lists and communities.

| | |
|---|---|
| Backend | [timeline](../../../../backend/internal/timeline/README.md) |
| Uses features | [lists](../lists/README.md), [communities](../communities/README.md), [timeline](../timeline/README.md), [beacons](../beacons/README.md), [posts](../posts/README.md), [onboarding](../onboarding/README.md), [graph](../graph/README.md), [search](../search/README.md), [engagement](../engagement/README.md), [notifications](../notifications/README.md), [location](../location/README.md) |
| Used by | `lib/core` |
| Tests | `app/test/features/home/` |

## Key files

| Path | Role |
|---|---|
| `presentation/home_screen.dart` | The screen |
| `presentation/not_found_screen.dart` | The page for an unknown address |
| `presentation/widgets` | The tab bar, the pages behind it, the top bar |

## How to extend

- **A new kind of tab:** `home_tabs_view.dart`, and `HomeTabEntry` in `lists`. The server must accept the kind.

## Watch out

- It has no data of its own. Feeds come from `timeline`, pinned tabs from `HomeTabsRepository` in `lists`.
