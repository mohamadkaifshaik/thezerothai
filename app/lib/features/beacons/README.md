# beacons

Plans: finding one, asking to join, hosting one. The code says "beacon"; people see "Plan".

| | |
|---|---|
| Backend | [beacons](../../../../backend/internal/beacons/README.md) |
| Feature flags named here | `beacon_quick_join`, `beacons`, `chat_shared_plans`, `post_beacon_embed` |
| Uses features | [location](../location/README.md), [messages](../messages/README.md), [communities](../communities/README.md), [lists](../lists/README.md), [graph](../graph/README.md), [moderation](../moderation/README.md), [onboarding](../onboarding/README.md), [profile](../profile/README.md) |
| Used by | [search](../search/README.md), [messages](../messages/README.md), [notifications](../notifications/README.md), [communities](../communities/README.md), [profile](../profile/README.md), [posts](../posts/README.md), [engagement](../engagement/README.md), [home](../home/README.md), [rankings](../rankings/README.md), [account](../account/README.md), [articles](../articles/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/beacons/` |

## Key files

| Path | Role |
|---|---|
| `data` | `BeaconsRepository`, the only caller of `BeaconService`, and the unfinished form kept on the device |
| `domain` | Labels, text rules, days, quick starts, flags |
| `presentation/*.dart` | The list, one plan, its people, create and edit, your plans |
| `presentation/bloc` | One cubit per page, and `plans_session.dart` for what the pages share |
| `presentation/widgets/cards`, `presentation/widgets/detail`, `presentation/widgets/form`, `presentation/widgets/shared` | Cards in lists, the parts of a plan's page, the form, and small shared parts |
| `presentation/widgets/plan_picker.dart` | Choosing a plan to attach to a post or a chat |

<details><summary>RPCs it calls</summary>

- **BeaconService**: cancelBeacon, checkInBeacon, createBeacon, getBeacon, leaveBeacon, listBeacons, listHostedBeacons, listMyBeacons, listNearbyBeacons, listParticipants, listSavedBeacons, listSharedBeacons, removeParticipant, requestToJoin, respondToJoinRequest, setBeaconSaved, updateBeacon, withdrawJoinRequest

</details>

## How to extend

- **A new field on a plan:** `widgets/form/plan_form.dart`, both cubits (create and edit), and `plan_overview.dart`.
- **A new place that shows plans:** use a card from `widgets/cards/`.

## Watch out

- After every action the plan is read again. Do not guess the new state.
- Comments cite `docs/beacons-plan.md`, which is not in the repository. Use the design note below.

## See also

- [BEACONS.md](../../../../docs/design/BEACONS.md)
