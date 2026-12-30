# search

Search and Explore: people, posts, lists, communities, plans, trends, and the picture grid.

| | |
|---|---|
| Backend | [search](../../../../backend/internal/search/README.md) |
| Feature flags named here | `search`, `search_filters`, `search_lists`, `trending_media`, `trends` |
| Uses features | [beacons](../beacons/README.md), [graph](../graph/README.md), [engagement](../engagement/README.md), [location](../location/README.md), [lists](../lists/README.md), [media](../media/README.md), [posts](../posts/README.md), [onboarding](../onboarding/README.md), [communities](../communities/README.md), [settings](../settings/README.md), [auth](../auth/README.md), [moderation](../moderation/README.md), [timeline](../timeline/README.md) |
| Used by | [communities](../communities/README.md), [home](../home/README.md), [lists](../lists/README.md), [posts](../posts/README.md), [graph](../graph/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/search/` |

## Key files

| Path | Role |
|---|---|
| `data` | `SearchRepository`, the Explore feed, and recent searches (kept on the device) |
| `domain` | Reading a query, tabs, filters, addresses, flags |
| `presentation/*.dart` | Explore, the results, the trending page, the full-screen feed |
| `presentation/bloc` | One cubit per tab or section |
| `presentation/widgets/explore`, `presentation/widgets/search`, `presentation/widgets/trends` | Sections of Explore, the search field and result views, trends |

<details><summary>RPCs it calls</summary>

- **SearchService**: exploreFeed, exploreMedia, getTrends, markNotInterested, searchCommunities, searchLists, searchPeople, searchPosts

</details>

## How to extend

- **A new results tab:** `search_results_tab.dart`, a cubit, and its view in `search_results_screen.dart`.
- **A new section of Explore:** a widget in `widgets/explore/`, placed in `explore_screen.dart`.

## Watch out

- A page can be short or empty while there is more. Follow the token, and stop when the cubit says it paused.
- The query rules are shared with the server through `testdata/search_query_grammar.json`.
- Explore pulls in many features. A section must hide itself when its flag is off.
