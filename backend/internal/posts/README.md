# posts

Posts: creating, deleting and reading them, threads and replies, quotes, polls, drafts scheduled for later, and view counts. It also holds the one rule that decides who may see a post.

| | |
|---|---|
| Service | `dzeroth.posts.v1.PostService`, specified in [posts.proto](../../../proto/dzeroth/posts/v1/posts.proto) |
| Owns (Firestore) | `posts`, `postRemovals`, `users/{uid}/scheduled`, `posts/{id}/viewShards`, `viewRollup`, `viewDirty`, `postCounterReleases` |
| Feature flags named here | `posts`, `replies`, `reply_audience`, `quotes`, `polls`, `gif`, `scheduled_posts`, `post_views`, `transparent_replies`, `content_labels`, `post_beacon_embed` |
| In the app | [posts](../../../app/lib/features/posts/README.md) |
| Used by | [articles](../articles/README.md), [engagement](../engagement/README.md), [moderation](../moderation/README.md), [search](../search/README.md), [stories](../stories/README.md), [timeline](../timeline/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | The `Post` model and every interface other modules use (`Reader`, `Engagement`, `PostEvents`, ...) |
| `server.go`, `server_scheduled.go`, `convert.go` | Connect handlers, and the conversion between `Post` and the wire |
| `service.go`, `service_create.go`, `service_delete.go`, `service_engagement.go`, `poll.go`, `events.go`, `observe.go` | Create (polls and quotes included), delete, the hook after a commit, and log fields |
| `service_thread.go`, `repo_thread.go`, `thread_cache.go`, `thread_top_seen.go` | Conversations: replies, sub-replies, sorting |
| `audience.go`, `author_status.go`, `removals.go`, `removals_firestore.go` | Who may see a post, and what a refreshing feed must drop |
| `repo_firestore.go`, `repo_create.go`, `repo_delete.go`, `repo_community.go`, `repo_engagement.go`, `repo_top_posts.go`, `cache.go` | Storage: queries, the create transaction, counters, the instance cache |
| `scheduled.go`, `service_scheduled.go`, `service_scheduled_edit.go`, `repo_scheduled.go`, `repo_scheduled_holds.go`, `repo_publish_scheduled.go`, `scheduled_purge.go` | Scheduled posts |
| `sweep.go`, `service_sweep.go`, `service_sweep_item.go`, `sweep_http.go` | The cron that publishes them when they are due |
| `views.go`, `repo_views.go`, `view_rollup.go`, `repo_view_rollup.go`, `counter_release.go` | View counts, and counters that are written in shards and folded later |
| `community_*.go`, `beacon_embed.go`, `article_*.go`, `story.go`, `story_links.go`, `subscription_text.go` | Seams for what a post can carry or belong to. The other module implements them. |
| `moderate.go`, `lockdown.go`, `pin.go`, `snapshot.go` | Takedown and restore, content lockdown, the pinned post check, refreshing the author copy on old posts |
| `purge.go`, `purge_release.go`, `backfill.go`, `backfill_thread.go`, `repo_recount.go`, `repo_recount_bulk.go`, `repo_counter_repair.go` | Erasure, export, one-off backfills and counter repair (called by `opsctl`) |
| `text` | A subpackage: the grammar of post text (mentions, hashtags, links) |

<details><summary>RPCs</summary>

- **PostService**: CreatePost, DeletePost, GetPost, GetThread, ListSubReplies, SchedulePost, ListScheduledPosts, CancelScheduledPost, PublishScheduledPostNow, UpdateScheduledPost, GetPostCounters, SetReplyHidden

</details>

## Dependencies

- [graph](../graph/README.md): blocks, mutes and follows of the reader, for the visibility rule
- [identity](../identity/README.md): author profiles and the post counter on the user document

## How to extend

- **A new field on a post:** add it to the proto, to `Post` in `api.go`, to the write in `repo_create.go` and to the mapping in `convert.go`. If a scheduled post can carry it, do the same in `scheduled.go` and `repo_publish_scheduled.go`.
- **A new feed query:** add a method to `Reader` and `Repo`, implement it in `repo_firestore.go` with a limit, add an index, and leave the filtering to `Audience`.
- **Something a post can embed:** declare an interface here, implement it in the other module, and join them in `internal/apiserver`. Do not import the other module.

## Watch out

- `Audience` (`audience.go`) is the only visibility rule. A read path that shows a post without it is a leak; `internal/apiserver/audience_guard_test.go` checks for that.
- Post ids are time-ordered and made by the server, so `CreatePost` needs a stored idempotency record. Do not build an id from the key.
- Counters of a popular post are sharded. Never write `likeCount` or `repostCount` directly: go through `EngagementWriter`.

## See also

- [SUBSCRIPTIONS.md](../../../docs/design/SUBSCRIPTIONS.md): long posts and scheduling need Plus
- [engagement-counter-repair.md](../../../docs/runbooks/engagement-counter-repair.md)
