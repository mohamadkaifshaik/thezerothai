# notifications

The notification list, push messages, the unread badge and the settings for all three.

| | |
|---|---|
| Backend | [notifications](../../../../backend/internal/notifications/README.md) |
| Feature flags named here | `notification_prefs`, `notifications` |
| Uses features | [beacons](../beacons/README.md), [graph](../graph/README.md), [onboarding](../onboarding/README.md), [messages](../messages/README.md), [posts](../posts/README.md), [settings](../settings/README.md), [auth](../auth/README.md), [profile](../profile/README.md) |
| Used by | [messages](../messages/README.md), [settings](../settings/README.md), [account](../account/README.md), [home](../home/README.md), [posts](../posts/README.md), `lib/app`, `lib/core` |
| Tests | `app/test/features/notifications/` |

## Key files

| Path | Role |
|---|---|
| `data` | `NotificationsRepository` and its store; receiving a push in the foreground, in the background and in the web worker |
| `domain` | What a row says, where a tap leads, preferences, flags |
| `presentation/bloc` | The list, push registration (`PushCubit`), the badge, preferences, answering requests from a row |
| `presentation/*.dart` | The list and the settings screen |
| `presentation/widgets` | Rows and cards |

<details><summary>RPCs it calls</summary>

- **NotificationService**: getNotificationPrefs, listNotifications, markNotificationsSeen, registerDevice, unregisterDevice, updateNotificationPrefs

</details>

## How to extend

- **A new type:** `notification_lines.dart` for its text, `notification_location.dart` for its target, `notification_row.dart` for its look. The server side is in its README.

## Watch out

- Never ask for the push permission without a tap. `PushCubit` only reads the current state when it starts.
- Messages have their own badge. A message push must not change the notification badge.
- `digest_mode_selector.dart` is not shown anywhere yet. The server can already send digests; the setting has to be added to the settings screen.
