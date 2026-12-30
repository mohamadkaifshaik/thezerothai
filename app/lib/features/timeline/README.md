# timeline

The feed: loading, caching, refreshing and showing a list of posts. Home, profiles, lists and communities all use it.

| | |
|---|---|
| Backend | [timeline](../../../../backend/internal/timeline/README.md) |
| Feature flags named here | `profile_tabs` |
| Uses features | [engagement](../engagement/README.md), [posts](../posts/README.md), [graph](../graph/README.md), [communities](../communities/README.md), [lists](../lists/README.md), [moderation](../moderation/README.md), [settings](../settings/README.md) |
| Used by | [profile](../profile/README.md), [home](../home/README.md), [communities](../communities/README.md), [lists](../lists/README.md), [articles](../articles/README.md), [engagement](../engagement/README.md), [posts](../posts/README.md), [search](../search/README.md), `lib/app`, `lib/core`, `lib/shared` |
| Tests | `app/test/features/timeline/` |

## Key files

| Path | Role |
|---|---|
| `data/timeline_repository.dart` | `TimelineService`, with the tokens for refreshing and paging |
| `data/timeline_store.dart` | The stored feeds, and every rule for merging |
| `domain` | `FeedKey`, which names a feed |
| `presentation/bloc` | `TimelineCubit`: one feed |
| `presentation/timeline_feed_view.dart`, `presentation/timeline_error_messages.dart`, `presentation/widgets` | The list on screen, the "new posts" pill, keyboard use |

<details><summary>RPCs it calls</summary>

- **TimelineService**: getCommunityTimeline, getHomeTimeline, getListTimeline, getUserTimeline

</details>

## How to extend

- **A new feed:** add a `FeedKey`, teach `TimelineRepository` which RPC serves it, and show it with `TimelineFeedView`.

## Watch out

- The token contract is in the header of `timeline.proto`. A rejected token means: load again and **replace** the feed, do not merge.
- A refresh in the background never moves what the person is reading. New posts wait behind the pill.
- Merging happens in `TimelineStore` only, in one transaction.
