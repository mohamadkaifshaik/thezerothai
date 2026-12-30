# onboarding

Everything between "signed in" and "using the app": loading the account with `GetMe`, creating a profile, and the optional first steps.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md) |
| Feature flags named here | `handle_suggestions` |
| Uses features | [media](../media/README.md), [communities](../communities/README.md), [auth](../auth/README.md), [profile](../profile/README.md), [lists](../lists/README.md), [location](../location/README.md), [account](../account/README.md) |
| Used by | [messages](../messages/README.md), [profile](../profile/README.md), [settings](../settings/README.md), [notifications](../notifications/README.md), [posts](../posts/README.md), [lists](../lists/README.md), [communities](../communities/README.md), [graph](../graph/README.md), [home](../home/README.md), [location](../location/README.md), [search](../search/README.md), [engagement](../engagement/README.md), [rankings](../rankings/README.md), [beacons](../beacons/README.md), [premium](../premium/README.md), [account](../account/README.md), [articles](../articles/README.md), [auth](../auth/README.md), [creator_insights](../creator_insights/README.md), [creator_studio](../creator_studio/README.md), [moderation](../moderation/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/onboarding/` |

## Key files

| Path | Role |
|---|---|
| `data/identity_repository.dart` | Talks to `IdentityService`: `GetMe`, profiles, handles, sign-in methods. Other features use it too. |
| `data/onboarding_step_store.dart` | Which first steps are left, kept across a restart |
| `domain` | The handle rules and the list of steps |
| `presentation/bloc` | `OnboardingBloc`: the profile, `enabled_features` and the account status, for the whole app |
| `presentation/*.dart` | Create a profile, add a photo, pick communities, and the page for a failed session |
| `presentation/widgets` | The frame of a step, handle suggestions, the refresh banner |

<details><summary>RPCs it calls</summary>

- **IdentityService**: changeHandle, checkHandleAvailability, confirmSignInMethods, createProfile, getMe, getProfile, listSignInMethods, removeSignInMethod, suggestHandles, updateProfile

</details>

## How to extend

- **A new first step:** add it to `onboarding_steps.dart`, write its screen on `step_page.dart`, and add its route in `core/router/routes/auth_routes.dart`.

## Watch out

- `OnboardingBloc` is where every feature flag comes from (`isFeatureEnabled`). A change here reaches every screen.
- The router reads this state and never makes a call of its own. Keep it that way.
