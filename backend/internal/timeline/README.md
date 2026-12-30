# timeline

The feeds: Home, a profile, a list and a community. It stores nothing. Each feed is built when someone reads it, by merging the newest posts of the accounts involved.

| | |
|---|---|
| Service | `dzeroth.timeline.v1.TimelineService`, specified in [timeline.proto](../../../proto/dzeroth/timeline/v1/timeline.proto) |
| Feature flags named here | `profile_tabs`, `feed_explainer`, `removed_ids` |
| In the app | [timeline](../../../app/lib/features/timeline/README.md), [home](../../../app/lib/features/home/README.md) |
| Used by | [search](../search/README.md), [apiserver](../apiserver/README.md) (wiring) |

## Key files

| File | Role |
|---|---|
| `server.go`, `server_community.go` | Handlers, and the package overview |
| `service.go`, `service_list.go`, `service_community.go` | The four feeds |
| `merge.go` | The merge of many sources into one ordered page. Pure code, heavily tested. |
| `tokens.go`, `watermark.go` | Page tokens, and the short wait before a new post counts as settled |
| `audience.go`, `author_status.go`, `removed.go` | What to drop: protected or inactive authors, and posts removed since the last read |
| `home_tabs.go` | `SetHomeTabs`: the pinned tabs |

<details><summary>RPCs</summary>

- **TimelineService**: GetHomeTimeline, GetUserTimeline, GetListTimeline, GetCommunityTimeline, SetHomeTabs

</details>

## Dependencies

- [posts](../posts/README.md): every post, through `posts.Reader`
- [graph](../graph/README.md): who the caller follows, blocks and mutes
- [identity](../identity/README.md): profile status and the stored home tabs
- [lists](../lists/README.md): the members of a list
- [communities](../communities/README.md): the community and the caller's role

## How to extend

- **A new feed:** add the RPC, give its token its own binding in `tokens.go`, collect sources and pass them to `Merge`. Keep the caps on reads that `service.go` sets.
- **A new reason to hide a post:** put it in `posts.Audience`, not here, so every surface gets it.

## Watch out

- Never query `posts`, `graph` or `users` here. Use the other modules' readers.
- A token is bound to the caller, the feed and its kind, and expires after 30 days. Changing the format logs nobody out, but it makes every app reload its feed.
- `since_token` and `gap_page_token` have an exact contract with the app's cache. It is written at the top of the proto. Read it before changing paging.

## See also

- [timeline-merge-perf-2026-12-20.md](../../../docs/audits/timeline-merge-perf-2026-12-20.md): how the merge was measured
