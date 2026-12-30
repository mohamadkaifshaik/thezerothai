# graph

Following, blocking and muting: the buttons, the lists of people, follow requests, and "Who to follow".

| | |
|---|---|
| Backend | [graph](../../../../backend/internal/graph/README.md) |
| Feature flags named here | `follow_suggestions`, `graph` |
| Uses features | [onboarding](../onboarding/README.md), [settings](../settings/README.md), [profile](../profile/README.md), [search](../search/README.md) |
| Used by | [messages](../messages/README.md), [lists](../lists/README.md), [search](../search/README.md), [communities](../communities/README.md), [notifications](../notifications/README.md), [profile](../profile/README.md), [posts](../posts/README.md), [beacons](../beacons/README.md), [engagement](../engagement/README.md), [articles](../articles/README.md), [home](../home/README.md), [timeline](../timeline/README.md), [settings](../settings/README.md), `lib/core`, `lib/shared`, `lib/app` |
| Tests | `app/test/features/graph/` |

## Key files

| Path | Role |
|---|---|
| `data` | `GraphRepository` with its memory of relationships, and `SuggestionsRepository` |
| `domain` | Flags and small models |
| `presentation/bloc` | `RelationshipCubit` (one person), `UserListCubit` (any list of people), suggestions, common ground |
| `presentation/*.dart` | Followers and following, requests, blocked and muted accounts |
| `presentation/widgets` | Rows and cards of people |

<details><summary>RPCs it calls</summary>

- **GraphService**: block, follow, getProfileRelationship, getRelationships, listBlockedUsers, listCommonGround, listFollowRequests, listFollowers, listFollowing, listMutedUsers, listMutuals, listSimilarUsers, listSuggestedUsers, mute, respondToFollowRequest, searchFollowing, unblock, unfollow, unmute

</details>

## How to extend

- **A new list of people:** give `UserListCubit` a function that fetches a page, and show it with `paged_user_list.dart`.

## Watch out

- Ask `GraphRepository` before asking the server. It remembers relationships for the session, and lists fill it for free.
- Whether a graph control shows is decided by `isGraphEnabled` (`graph_feature_flags.dart`) and nothing else.
