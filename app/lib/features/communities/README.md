# communities

Communities: the directory, a community's page, creating one, and the tools of its moderators.

| | |
|---|---|
| Backend | [communities](../../../../backend/internal/communities/README.md) |
| Feature flags named here | `communities`, `community_member_search` |
| Uses features | [beacons](../beacons/README.md), [graph](../graph/README.md), [media](../media/README.md), [timeline](../timeline/README.md), [lists](../lists/README.md), [search](../search/README.md), [onboarding](../onboarding/README.md), [posts](../posts/README.md), [moderation](../moderation/README.md), [engagement](../engagement/README.md), [messages](../messages/README.md) |
| Used by | [posts](../posts/README.md), [home](../home/README.md), [lists](../lists/README.md), [beacons](../beacons/README.md), [onboarding](../onboarding/README.md), [search](../search/README.md), [moderation](../moderation/README.md), [timeline](../timeline/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/communities/` |

## Key files

| Path | Role |
|---|---|
| `data` | `CommunitiesRepository`, the only caller of `CommunityService` |
| `domain` | Roles, text rules, categories and their look, the moderation log |
| `presentation/*.dart` | The directory, a community, create and edit, manage |
| `presentation/bloc` | One cubit per page or queue |
| `presentation/manage` | The tabs of the Manage page: review, requests, hidden posts, members, log |
| `presentation/widgets` | Header, rows, join control, rules |

<details><summary>RPCs it calls</summary>

- **CommunityService**: createCommunity, decideCommunityPost, getCommunity, hideCommunityPost, joinCommunity, leaveCommunity, listCommunities, listCommunityMembers, listHiddenCommunityPosts, listModerationLog, listMyCommunities, listPendingCommunityPosts, restoreCommunityPost, searchCommunityMembers, setCommunityPin, setMemberRole, updateCommunity

</details>

## How to extend

- **A new tab on Manage:** a file in `manage/` with its own cubit, following `requests_tab.dart`.
- **A new category:** `community_look.dart`, with the server.

## Watch out

- What the person may do comes from the server (`viewer_role`). Never work it out on the device.
- Refusals have a type and a reason. Show the text from `communities_error_messages.dart`.
