# search

Finding people, posts, lists and communities; trending hashtags; and the Explore feed. There is no search engine: every search is a bounded Firestore query.

| | |
|---|---|
| Service | `dzeroth.search.v1.SearchService`, specified in [search.proto](../../../proto/dzeroth/search/v1/search.proto) |
| Owns (Firestore) | `trends`, `users/{uid}/exploreHidden` |
| Feature flags named here | `search`, `search_filters`, `search_lists`, `trends`, `trending_posts`, `trending_media`, `explore_feed` |
| In the app | [search](../../../app/lib/features/search/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | `Service`, the flags, `TrendsRefresher` |
| `server.go`, `service.go` | Handlers and wiring |
| `people.go`, `people_query.go` | People, by the start of a handle |
| `service_posts.go`, `service_posts_feed.go`, `service_media.go`, `query.go` | Posts by one hashtag, and the trending feeds |
| `directory.go` | Lists and communities, by the start of their name |
| `service_explore.go`, `service_explore_feed.go`, `explore_feed_merge.go`, `explore_feed_rank.go`, `explore_hidden.go`, `purge_hidden.go` | The Explore feed, its ranking, and "Not interested" |
| `trends_refresh.go`, `trends_service.go`, `trends_store.go`, `trends_people.go`, `trends_cron.go`, `trend_key.go` | Trends: the hourly refresh, reading them, hiding one |
| `integration` | Integration tests in their own package |

<details><summary>RPCs</summary>

- **SearchService**: SearchPeople, SearchPosts, GetTrends, SearchLists, SearchCommunities, ExploreMedia, ExplorePosts, ExploreFeed, MarkNotInterested

</details>

## Dependencies

- [identity](../identity/README.md): people by handle
- [posts](../posts/README.md): posts by hashtag, and the visibility rule
- [posts/text](../posts/README.md): the hashtag grammar
- [graph](../graph/README.md): blocks and mutes
- [lists](../lists/README.md): lists by name
- [communities](../communities/README.md): communities by name
- [timeline](../timeline/README.md): posts of followed accounts, for Explore

## How to extend

- **Something new to search:** add a narrow reader interface here, implement it in the owner module, and use `pkg/platform/namekey` to fold names on both sides.
- **A new signal for Explore:** `explore_feed_rank.go`. Keep the ranking a pure function so that it stays testable.

## Watch out

- Never query another module's collection.
- A search matches the start of a name, not a word in the middle.
- The query rules are shared with the app through `testdata/search_query_grammar.json`. Change both sides together.
- Trend documents hold no user id on purpose.
