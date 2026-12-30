# engagement

Likes, reposts, bookmarks, poll votes, shares and view counts, plus the Bookmarks screen with its tabs.

| | |
|---|---|
| Backend | [engagement](../../../../backend/internal/engagement/README.md) |
| Feature flags named here | `bookmark_history`, `bookmarks`, `engagement`, `likes_list`, `post_views`, `share_count` |
| Uses features | [posts](../posts/README.md), [beacons](../beacons/README.md), [graph](../graph/README.md), [onboarding](../onboarding/README.md), [timeline](../timeline/README.md), [auth](../auth/README.md), [messages](../messages/README.md), [moderation](../moderation/README.md), [settings](../settings/README.md), [stories](../stories/README.md) |
| Used by | [posts](../posts/README.md), [search](../search/README.md), [timeline](../timeline/README.md), [articles](../articles/README.md), [communities](../communities/README.md), [home](../home/README.md), [profile](../profile/README.md), [lists](../lists/README.md), `lib/app`, `lib/shared`, `lib/core` |
| Tests | `app/test/features/engagement/` |

## Key files

| Path | Role |
|---|---|
| `data` | One repository per kind of action |
| `domain` | Flags, and the logic of "was this post seen" |
| `presentation/bloc` | `EngagementCubit`, `BookmarksCubit` and `PollCubit` hold what was tapped, for the whole session |
| `presentation/*.dart` | The Bookmarks screen and its tabs, error texts |
| `presentation/widgets` | The action bar under a post, polls, the repost sheet, saved plans |

<details><summary>RPCs it calls</summary>

- **EngagementService**: addBookmark, likePost, listBookmarks, listLikedPosts, recordImpressions, recordPostShare, removeBookmark, repostPost, undoRepost, unlikePost, votePoll

</details>

## How to extend

- **A new action on a post:** a repository, an entry in the session state as in `EngagementCubit`, a button in `post_engagement_bar.dart`.

## Watch out

- A tap shows at once and is undone if the server refuses. State is kept by post, so every card of the same post agrees.
- While a call is running, further taps only change what will be sent next. Do not send in parallel.
- The History tab (posts you opened) stays on the device. Nothing about it is sent.
