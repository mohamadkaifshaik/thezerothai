# lists

Curated lists of up to a set number of accounts. A list can be read as a feed, pinned as a Home tab and followed.

| | |
|---|---|
| Service | `dzeroth.lists.v1.ListService`, specified in [lists.proto](../../../proto/dzeroth/lists/v1/lists.proto) |
| Owns (Firestore) | `lists`, `listFollows` |
| Feature flags named here | `lists`, `list_follows`, `list_suggestions` |
| In the app | [lists](../../../app/lib/features/lists/README.md) |
| Used by | [search](../search/README.md), [timeline](../timeline/README.md), [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go`, `topic.go` | Interfaces, documents, topics |
| `server.go`, `server_follows.go` | Handlers |
| `service.go`, `service_members.go`, `service_read.go`, `follows.go`, `search.go` | Rules: create, members, who may read, follow, search |
| `cache.go`, `repo_firestore.go`, `repo_read.go`, `repo_members.go`, `repo_follows.go`, `repo_search.go`, `backfill_namekey.go` | Cache and storage |
| `report.go`, `repo_moderation.go` | Reports, and hiding a list through `opsctl` |
| `purge.go`, `reader_export.go`, `export_member_of.go` | Erasure and export, including "lists that name me" |

<details><summary>RPCs</summary>

- **ListService**: CreateList, UpdateList, DeleteList, GetList, ListUserLists, AddListMember, RemoveListMember, ListListMembers, FollowList, UnfollowList, ListFollowedLists, DiscoverLists, ListSuggestedMembers

</details>

## Dependencies

- [graph](../graph/README.md): blocks, and whether the owner follows a protected account
- [identity](../identity/README.md): profiles, and the pinned tab to update

## How to extend

- **A new field on a list:** `model.go`, `repo_firestore.go`, `server.go`, and the export.
- The feed of a list is in [timeline](../timeline/README.md).

## Watch out

- A private, hidden, blocked or missing list gives one identical `NOT_FOUND`. Never let a caller tell them apart.
- People are not told that they were added to a list.
- The cache lives 15 seconds, so a list made private stays readable on other instances for that long.
