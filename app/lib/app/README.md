# app

Startup and wiring. There is no dependency-injection package: everything is built here by hand, in order, and handed down.

| File | Role |
|---|---|
| `bootstrap.dart` | Builds everything: configuration, Firebase, database, `ApiClient`, repositories, gates |
| `app_widget.dart` | Provides the repositories and the app-wide cubits to the widget tree |
| `app_config.dart` | Every `--dart-define`, with its checks |
| `startup_shell.dart` | What shows while starting, and when starting fails |
| `restored_session.dart`, `session_wiring.dart`, `session_listeners.dart` | Who was signed in, and what happens when that changes |
| `e2ee_wiring.dart`, `session_encryption_device.dart`, `groups_wiring.dart` | The encrypted messages |
| `chat_media_wiring.dart`, `message_history_wiring.dart`, `message_index_wiring.dart` | Files in chats, history and backup, search |
| `speech_wiring.dart` | Speech to text on the device, the address of its models, its translation, and the transcripts of the chats |
| `background_push.dart`, `notification_actions_wiring.dart` | A push that arrives while the app is closed, and its buttons |
| `app_check_setup.dart`, `firebase_env_options.dart`, `web_auth_domain.dart` | Firebase settings per environment |
| `auth_emulator.dart`, `emulator_session*.dart` | Local development with the emulators |

## Add a repository

1. Build it in `bootstrap.dart`. If it has a flag, give it a gate with `buildServiceGate`.
2. Pass it to `AppWidget`, and add its `RepositoryProvider` in `app_widget.dart`.
3. If it keeps anything about the account in memory, register it with `AccountSessionReset`.

## Watch out

- The order in `bootstrap.dart` matters. The cache is claimed for the signed-in account before anything reads it.
- `background_push.dart` runs in a separate isolate. Nothing built in `bootstrap.dart` exists there.
- Guard tests read `bootstrap.dart`, `app_widget.dart`, `session_wiring.dart` and `e2ee_wiring.dart` by name.
