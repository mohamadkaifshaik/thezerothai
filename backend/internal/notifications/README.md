# notifications

The notification list in the app, push messages, and the settings for both. Other modules tell it that something happened; it decides who hears about it.

| | |
|---|---|
| Service | `dzeroth.notifications.v1.NotificationService`, specified in [notifications.proto](../../../proto/dzeroth/notifications/v1/notifications.proto) |
| Owns (Firestore) | `users/{uid}/notifications`, `users/{uid}/devices`, `users/{uid}/settings`, `deviceTokens` |
| Feature flags named here | `notifications`, `notification_prefs`, `ethical_engagement` |
| In the app | [notifications](../../../app/lib/features/notifications/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | The notification types, the `Event` a producer sends, and the interfaces |
| `emitter.go` | Where producers hand over an event |
| `fanout.go`, `fold_coalescer.go` | The Pub/Sub handler that turns an event into rows and pushes, and folds many likes into one row |
| `fcm.go`, `push_drop.go` | Sending the push, its text, and dropping dead devices |
| `server.go`, `service.go`, `prefs.go`, `repo_prefs.go`, `badge.go` | Handlers, the list, the settings, the unread count |
| `digest.go`, `sweep.go`, `publicid_rule.go`, `tzdata.go` | The digest, clean-up for `opsctl`, id translation, time zones |
| `repo_firestore.go`, `purge.go` | Storage, erasure and export |

<details><summary>RPCs</summary>

- **NotificationService**: ListNotifications, MarkNotificationsSeen, RegisterDevice, UnregisterDevice, GetNotificationPrefs, UpdateNotificationPrefs

</details>

## Dependencies

- [identity](../identity/README.md): names and status of the people in a notification
- [graph](../graph/README.md): blocks, mutes and who may see whom

## How to extend

- **A new type:** add it to the proto and to the constants and lists in `api.go`, write its lock-screen text in `pushText` (`fcm.go`), place it in a settings group in `prefs.go`, and emit it from an adapter in `internal/apiserver/notifications_wiring.go`. Then draw it in the app's `notification_row.dart`.

## Watch out

- Never import a producer (posts, graph, ...) here. The adapter in `internal/apiserver` knows both sides.
- Push text shows on a lock screen. It carries no names and no post text.
- Locally events are delivered in the same process. On dev and prod they go through Pub/Sub, so a handler can run twice.

## See also

- [pubsub-dead-letters.md](../../../docs/runbooks/pubsub-dead-letters.md)
