# beacons

Plans: invitations to do one thing together at a set time, with requests to join. The code says "beacon"; people see "Plan".

| | |
|---|---|
| Service | `dzeroth.beacons.v1.BeaconService`, specified in [beacons.proto](../../../proto/dzeroth/beacons/v1/beacons.proto) |
| Owns (Firestore) | `beacons`, `beacons/{id}/beaconParticipants`, `users/{uid}/beaconMemberships`, `users/{uid}/beaconStats` |
| Feature flags named here | `beacons`, `beacon_quick_join`, `chat_shared_plans`, `ethical_engagement` |
| In the app | [beacons](../../../app/lib/features/beacons/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go`, `validate.go`, `convert.go` | Interfaces, the model and its limits, conversion |
| `server.go`, `service.go`, `service_read.go`, `service_lists.go`, `service_hosted.go` | Handlers, creating and changing a plan, reading |
| `service_participation.go`, `service_quickjoin.go`, `checkin.go`, `coparticipants.go`, `live_plan.go`, `common.go` | Asking to join, being accepted, checking in, who went together |
| `area.go`, `service_nearby.go`, `service_area_counts.go` | Plans in an area, and how many each area has |
| `service_saved.go`, `service_shared.go`, `service_previews.go`, `public_preview.go` | Saved plans, plans in a chat or a post, the public page |
| `audience.go` | Who a plan is open to |
| `service_cancel.go`, `cancel_outbox.go`, `recurrence.go` | Cancelling with notices that cannot be lost, and repeating plans |
| `repo_*.go`, `report.go`, `purge.go`, `export.go`, `reader_export.go` | Storage, reports, erasure and export |

<details><summary>RPCs</summary>

- **BeaconService**: CreateBeacon, UpdateBeacon, CancelBeacon, GetBeacon, ListBeacons, ListMyBeacons, RequestToJoin, WithdrawJoinRequest, RespondToJoinRequest, LeaveBeacon, RemoveParticipant, ListParticipants, ListSharedBeacons, ListNearbyBeacons, ListAreaPlanCounts, ListHostedBeacons, CheckInBeacon, SetBeaconSaved, ListSavedBeacons

</details>

## Dependencies

- [communities](../communities/README.md): the community a plan is for
- [graph](../graph/README.md): blocks
- [identity](../identity/README.md): the organiser and the people who join
- [location](../location/README.md): the area

## How to extend

- **A new field on a plan:** `model.go`, `validate.go`, `convert.go`, `repo_firestore.go`, and `export.go`.
- **A new list of plans:** follow `service_hosted.go` with `repo_hosted.go`, the smallest pair.

## Watch out

- The organiser is never stored as a participant.
- Turning the flag off for someone must still let them read, leave and cancel.
- Counts per area are shown only when enough plans are there. Keep that threshold.
- Comments cite `docs/beacons-plan.md`, which is not in the repository. Use the design note below.

## See also

- [BEACONS.md](../../../docs/design/BEACONS.md)
