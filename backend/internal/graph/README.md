# graph

The social graph: follows, follow requests to private accounts, blocks and mutes. Most modules ask it "may this person see that person?".

| | |
|---|---|
| Service | `dzeroth.graph.v1.GraphService`, specified in [graph.proto](../../../proto/dzeroth/graph/v1/graph.proto) |
| Owns (Firestore) | `graph`, `follows`, `followRequests`, `followChurn`, `hotCounters` |
| Feature flags named here | `graph`, `private_accounts`, `follow_suggestions` |
| In the app | [graph](../../../app/lib/features/graph/README.md) |
| Used by | [beacons](../beacons/README.md), [communities](../communities/README.md), [engagement](../engagement/README.md), [lists](../lists/README.md), [messaging](../messaging/README.md), [notifications](../notifications/README.md), [posts](../posts/README.md), [search](../search/README.md), [timeline](../timeline/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `errors.go` | `Service`, `Reader`, `FollowEvents` and the other interfaces |
| `server.go`, `rpcs.go`, `service.go`, `validate.go`, `observe.go` | Handlers, the follow, block and mute rules, log fields |
| `relationship.go`, `lists.go`, `follows_list.go`, `mutuals.go`, `similar.go`, `common_ground.go`, `search_following.go`, `export_search.go` | Reads: one relationship, followers and following, mutuals, similar people, what two people share |
| `follow_requests.go`, `follow_requests_gate.go`, `repo_requests.go` | Requests to follow a private account |
| `suggestions.go`, `suggester.go`, `suggestion_cache.go`, `repo_suggestions.go` | "Who to follow" |
| `privacy_public.go`, `repo_privacy_public.go` | The job that accepts waiting requests when an account turns public |
| `block_filter.go`, `follow_lookup.go`, `cache.go` | Fast answers for other modules |
| `repo_firestore.go`, `repo_edges.go`, `repo_block.go`, `lists_cleanup.go`, `follow_churn.go` | Storage, and the limit on repeated follow and unfollow |
| `purge.go`, `purge_requests.go`, `export.go`, `export_requests.go`, `verify_counts.go` | Erasure, export, and the counter repair behind `opsctl graph-verify` |

<details><summary>RPCs</summary>

- **GraphService**: Follow, Unfollow, ListFollowRequests, RespondToFollowRequest, Block, Unblock, Mute, Unmute, GetRelationships, GetProfileRelationship, ListSuggestedUsers, ListFollowers, ListFollowing, ListMutuals, ListSimilarUsers, SearchFollowing, ListCommonGround, ListBlockedUsers, ListMutedUsers

</details>

## Dependencies

- [identity](../identity/README.md): profiles, and the follower counters on the user document, changed in the same batch

## How to extend

- **A new list of people:** follow `mutuals.go`. Read ids from the graph, drop blocked and inactive accounts, then load profiles through `identity.Directory`.
- **A new source of suggestions:** add it to `suggester.go`, where every source is named for the log.
- **React to a follow:** implement `FollowEvents` in `internal/apiserver`. Do not call another module from here.

## Watch out

- The whole social context of a person is in one document, `graph/{uid}`. A change to its shape touches every read in the product.
- `identity` must never import `graph`: that would be an import cycle. It declares its own small interface (`BlockChecker`), which `graph` satisfies.
- If the target blocked the caller, answer exactly as for a user who does not exist.
- `followRequests/{a}_{b}` exists only while `b` is in the `requested` list of `graph/{a}`, and never together with the follow itself.

## See also

- [hot-social-counters.md](../../../docs/runbooks/hot-social-counters.md)
