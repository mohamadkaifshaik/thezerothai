# profile

Profile pages, editing your own profile and changing the handle.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md), [graph](../../../../backend/internal/graph/README.md) |
| Feature flags named here | `profile_extras`, `profile_snapshot` |
| Uses features | [onboarding](../onboarding/README.md), [media](../media/README.md), [timeline](../timeline/README.md), [graph](../graph/README.md), [beacons](../beacons/README.md), [posts](../posts/README.md), [location](../location/README.md), [moderation](../moderation/README.md), [lists](../lists/README.md), [settings](../settings/README.md), [stories](../stories/README.md), [messages](../messages/README.md), [engagement](../engagement/README.md) |
| Used by | [onboarding](../onboarding/README.md), [messages](../messages/README.md), [graph](../graph/README.md), [articles](../articles/README.md), [beacons](../beacons/README.md), [notifications](../notifications/README.md), [settings](../settings/README.md), `lib/core`, `lib/shared`, `lib/app` |
| Tests | `app/test/features/profile/` |

## Key files

| Path | Role |
|---|---|
| `domain` | Flags, and the rules for location, website and social links |
| `presentation/profile_screen.dart` | The page. `profile_scroll_scaffold.dart` and `profile_tabs_body.dart` hold the header and the tabs. |
| `presentation/*.dart` | Edit profile, change handle, error texts |
| `presentation/bloc` | `ProfileCubit` loads a page; `EditProfileCubit` saves; `UserSummaryCubit` keeps names and photos fresh everywhere |
| `presentation/widgets` | The header, counts, links, media, plans, the menu |

## How to extend

- **A new profile field:** `EditProfileCubit`, `edit_profile_screen.dart`, the header, and the fixture in `testdata/profile_text/` if it has text rules.
- **A new tab:** `profile_tabs_body.dart`, and a feed key in `timeline`.

## Watch out

- There is no repository here. Profiles are read and saved through `IdentityRepository` in `onboarding`.
- Save sends only the fields that changed. An empty text means "clear it", a missing one means "leave it".
