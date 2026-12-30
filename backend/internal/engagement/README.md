# engagement

What people do with a post: likes, reposts, bookmarks, poll votes, shares and views.

| | |
|---|---|
| Service | `dzeroth.engagement.v1.EngagementService`, specified in [engagement.proto](../../../proto/dzeroth/engagement/v1/engagement.proto) |
| Owns (Firestore) | `likes`, `reposts`, `userLikes`, `users/{uid}/bookmarks`, `pollVotes`, `postShares`, `users/{uid}/impressions`, `engagement` |
| Feature flags named here | `engagement`, `likes_list`, `share_count`, `ethical_engagement` |
| In the app | [engagement](../../../app/lib/features/engagement/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | One small interface per kind of action |
| `server.go`, `server_bookmarks.go`, `server_impressions.go`, `server_likes_list.go`, `server_polls.go`, `server_shares.go` | Handlers, one file per kind |
| `service.go`, `service_bookmarks.go`, `service_bookmarks_list.go`, `service_impressions.go`, `service_likes_list.go`, `service_polls.go`, `service_shares.go`, `streaks.go` | The rules, one file per kind |
| `repo_firestore.go`, `repo_bookmarks.go`, `repo_impressions.go`, `repo_polls.go`, `repo_shares.go`, `repo_recount.go` | Storage, one file per kind |
| `list_common.go` | What the two private post lists (bookmarks, likes) share |
| `cache.go`, `flight.go` | The cache of what a person liked, and merging of identical calls |
| `jobs.go`, `poll_retention.go` | Clean-up after a post is deleted, and of old poll votes |
| `purge*.go` | Erasure and export |

<details><summary>RPCs</summary>

- **EngagementService**: LikePost, UnlikePost, RepostPost, UndoRepost, AddBookmark, RemoveBookmark, ListBookmarks, ListLikedPosts, VotePoll, RecordPostShare, RecordImpressions

</details>

## Dependencies

- [posts](../posts/README.md): whether the caller may see the post, and every counter change
- [graph](../graph/README.md): blocks and follows
- [identity](../identity/README.md): author status and the post counter

## How to extend

- **A new kind of action:** copy the shape of shares, the smallest one: an interface in `api.go`, then `server_*.go`, `service_*.go`, `repo_*.go` and `purge_*.go`. Register its erasure step.
- **A new counter on a post:** the write goes through `posts.EngagementWriter`, in the same transaction as the marker.

## Watch out

- Never write to `posts/*` from here.
- A like or repost is keyed by post and caller. Repeating the call changes nothing, so its idempotency key is only checked for format. Bookmarks do store a record.
- Bookmarks and views have their own flags, `bookmarks` and `post_views`. Their names are declared in `posts`.

## See also

- [engagement-counter-repair.md](../../../docs/runbooks/engagement-counter-repair.md)
