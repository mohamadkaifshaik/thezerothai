# communities

Communities: public or private places with their own rules, members and moderators. A moderator's power ends at the edge of the community.

| | |
|---|---|
| Service | `dzeroth.communities.v1.CommunityService`, specified in [communities.proto](../../../proto/dzeroth/communities/v1/communities.proto) |
| Owns (Firestore) | `communities`, `communities/{id}/communityMembers`, `communityMemberships` |
| Feature flags named here | `communities`, `community_member_search` |
| In the app | [communities](../../../app/lib/features/communities/README.md) |
| Used by | [beacons](../beacons/README.md), [search](../search/README.md), [timeline](../timeline/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go`, `model_directory.go`, `model_moderation.go`, `errors.go`, `limits.go`, `reason.go`, `header.go` | Interfaces, documents, categories, refusals and limits |
| `server.go`, `server_rpcs.go`, `server_directory.go`, `server_moderation.go` | Handlers |
| `service.go`, `creation.go`, `service_membership.go`, `service_directory.go`, `service_search.go`, `search.go`, `activity.go` | Creating, joining, the directory, search, and activity numbers |
| `service_moderation.go`, `service_moderators.go`, `service_hidden.go`, `approval.go`, `pins.go` | What owners and moderators do: hide, ban, approve, pin |
| `gate.go`, `repo_gate.go` | Whether someone may post. This implements an interface that `posts` declares. |
| `platform.go`, `platform_hidden.go`, `report.go` | What the platform does: suspend, archive, recover (through `opsctl`), reports |
| `common.go`, `comembers.go` | What two people have in common |
| `cache.go`, `repo_firestore.go`, `repo_common.go`, `repo_directory.go`, `repo_membership.go`, `repo_moderation.go`, `repo_search.go`, `repo_avatar.go`, `backfill_namekey.go`, `purge.go` | Cache, storage, erasure and export |

<details><summary>RPCs</summary>

- **CommunityService**: CreateCommunity, UpdateCommunity, GetCommunity, ListCommunities, ListMyCommunities, JoinCommunity, LeaveCommunity, ListCommunityMembers, SearchCommunityMembers, HideCommunityPost, RestoreCommunityPost, SetMemberRole, ListModerationLog, ListHiddenCommunityPosts, SetCommunityPin, ListPendingCommunityPosts, DecideCommunityPost

</details>

## Dependencies

- [graph](../graph/README.md): blocks between members
- [identity](../identity/README.md): profiles, and the age of an account that creates a community

## How to extend

- **A new category:** `model_directory.go`, the proto enum, the index file and the app's `community_look.dart`.
- **A new moderator action:** `model_moderation.go`, `service_moderation.go`, `repo_moderation.go`. Write a line to the moderation log in the same transaction.

## Watch out

- `posts` never imports this package. It declares what it needs, and this package implements it.
- Communities and roles are cached for 60 seconds. A ban must not rely on the cache: `gate.go` reads the member inside the transaction.
- Missing, suspended and hidden communities answer with the same bytes.
