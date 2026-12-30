# lists

Curated lists: creating, reading, following, adding people, and pinning a list to Home.

| | |
|---|---|
| Backend | [lists](../../../../backend/internal/lists/README.md), [timeline](../../../../backend/internal/timeline/README.md) |
| Feature flags named here | `list_follows`, `list_suggestions`, `lists` |
| Uses features | [graph](../graph/README.md), [communities](../communities/README.md), [onboarding](../onboarding/README.md), [timeline](../timeline/README.md), [search](../search/README.md), [moderation](../moderation/README.md), [posts](../posts/README.md), [engagement](../engagement/README.md), [messages](../messages/README.md) |
| Used by | [home](../home/README.md), [search](../search/README.md), [beacons](../beacons/README.md), [communities](../communities/README.md), [onboarding](../onboarding/README.md), [profile](../profile/README.md), [timeline](../timeline/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/lists/` |

## Key files

| Path | Role |
|---|---|
| `data` | `ListsRepository`, and `HomeTabsRepository` for the pinned tabs |
| `domain` | Text rules, colours, flags, the entry of a Home tab |
| `presentation/*.dart` | Your lists, one list, its members, discovering lists |
| `presentation/bloc` | One cubit per page or sheet |
| `presentation/widgets` | Rows, sheets, the editor |

<details><summary>RPCs it calls</summary>

- **ListService**: addListMember, createList, deleteList, discoverLists, followList, getList, listFollowedLists, listListMembers, listSuggestedMembers, listUserLists, removeListMember, unfollowList, updateList
- **TimelineService**: setHomeTabs

</details>

## How to extend

- **A new list of lists:** give `ListFeedCubit` a function that fetches a page, as Discover does.

## Watch out

- A list that cannot be read has one message for every reason. Never hint that it is private or that someone blocked you.
- `HomeTabsRepository` is the only place that saves the pinned tabs.
