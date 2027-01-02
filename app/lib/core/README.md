# core

Services the whole app stands on. Most of it knows nothing about a single feature. The router and the shell do, because they
join the features into one app.

| Folder | What it does | Start with |
|---|---|---|
| `network/` | The only way to the server: clients, interceptors, typed errors, rate-limit pauses | `api_client.dart`, `app_exception.dart` |
| `router/` | Every address, the redirects, and the frame around pages (`main_shell.dart`) | `app_router.dart` |
| `session/` | What must be forgotten when an account signs out or changes | `account_session_reset.dart` |
| `storage/` | The cache database (drift), and a version in memory for browsers without sqlite | `app_database.dart` |
| `feature_flags/` | Asking if a flag is on, and the gate that repositories use | `feature_flags.dart`, `service_feature_gate.dart` |
| `crypto/` | The encryption engine: one interface, an Android and a web version | `crypto_engine.dart` |
| `vault/` | The encrypted store for messages and keys | `vault_session.dart` |
| `speech/` | Speech to text on the device: the engine, its language packs, the steps from sound to text, dictation | `speech_service.dart`, `speech_flow.dart` |
| `translation/` | The translation of what was written down, with Google ML Kit | `speech_pipeline.dart`, `translation_service.dart` |
| `telemetry/` | Crash reports and usage counts. Off without consent. | `telemetry_controller.dart` |
| `theme/` | Colours, spacing, type, light and dark | `app_theme.dart` |
| `widgets/` | The frame of the app: bars, rail, layout by width, loading and error views | `widgets/shell/`, `widgets/layout/` |
| `icons/`, `share/`, `platform/`, `text/` | The icon set; sharing and links; small platform differences; text normalization | |
| `app_build.dart` | The app's capability level and its request headers | |

`crypto/` and `vault/` are explained in [crypto/README.md](../../../crypto/README.md). Read it before you change them.
`speech/` is explained in [ON_DEVICE_SPEECH.md](../../../docs/design/ON_DEVICE_SPEECH.md), `translation/` in
[ON_DEVICE_TRANSLATION.md](../../../docs/design/ON_DEVICE_TRANSLATION.md).

## Extension points

- **A new service on the server:** one line in `network/api_client.dart`. Never build a transport anywhere else.
- **A new error reason:** a class in `app_exception.dart` and a case in `connect_error_mapper.dart`.
- **A new page:** a path in `app_router.dart` or `router/routes/`, a name in `screen_names.dart`, and `shell_entries.dart` or the
  navigation if it needs an entry. Redirects read stored state only and never call the server.
- **A new table:** `storage/app_database.dart`. Raise `schemaVersion`, write the migration, run `build_runner`.
- **State that belongs to an account:** register it with `AccountSessionReset`, or the next account sees it.
- **Something that differs by platform:** a file per platform and a conditional import, like the three files of
  `platform/page_reload.dart`.

## Watch out

- Sign-out wipes the cache database, with two exceptions: settings whose key lacks the `account:` prefix (theme, text size, data
  use), and drafts, which stay on the device under their user id.
- The vault is wiped when a person signs out on purpose, resets encryption or deletes the account, when a different person signs
  in on the device, and when the loss of its key is confirmed. Nothing else may wipe it.
- A write that started before a sign-out must not land after it. `SessionEpoch` drops it; a guard test checks that it is used.
- Nothing that was said, nor the language it was in, may leave `speech/` or `translation/` in a log, an error or a request of ours.
  ML Kit itself tells Google the two languages of a translation, which is why a person has to turn that on.
- Only the two adapter files in `telemetry/` may import the Firebase reporting SDKs.
- Guard tests name files in this folder. Moving one can blind a guard: search `app/test/guards` first.
