# settings

The settings pages: privacy, messages, encryption, sign-in methods, data use and appearance.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md) |
| Feature flags named here | `dm_policy`, `private_accounts`, `read_receipts`; `local_*` (any of the speech features) |
| Uses features | [messages](../messages/README.md), [onboarding](../onboarding/README.md), [auth](../auth/README.md), [posts](../posts/README.md), [location](../location/README.md), [account](../account/README.md), [moderation](../moderation/README.md), [notifications](../notifications/README.md), [premium](../premium/README.md), [media](../media/README.md), [graph](../graph/README.md), [profile](../profile/README.md) |
| Used by | [account](../account/README.md), [graph](../graph/README.md), [location](../location/README.md), [moderation](../moderation/README.md), [posts](../posts/README.md), [profile](../profile/README.md), [auth](../auth/README.md), [engagement](../engagement/README.md), [notifications](../notifications/README.md), [search](../search/README.md), [timeline](../timeline/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/settings/` |

## Key files

| Path | Role |
|---|---|
| `data` | `OwnPrivacyStore`, and how much space the app uses |
| `domain` | The list of categories, data-use choices, message privacy |
| `presentation/settings_screen.dart`, `presentation/settings_categories_pane.dart`, `presentation/settings_rows_builder.dart` | The pages of rows, on a phone and beside each other on a wide screen |
| `presentation/*.dart` | One screen per larger topic, and their texts |
| `presentation/speech_settings_sheet.dart` | Data usage > Speech to text: the languages a person hears, the downloads, the licences |
| `presentation/bloc` | One cubit per setting |
| `presentation/widgets` | Rows and dialogs |

## How to extend

- **A new row:** add it in `settings_rows_builder.dart` under its category.
- **A new category:** `settings_categories.dart`, then its rows.

## Watch out

- Settings of the device (theme, text size, data use) survive a sign-out. Settings of the account do not.
- The encryption pages belong to `messages`; read [crypto/README.md](../../../../crypto/README.md) before changing them.
