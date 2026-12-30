# auth

Signing in and out: email and password, Google and Apple. It wraps Firebase Auth and tells the rest of the app who is signed in.

| | |
|---|---|
| Backend | [identity](../../../../backend/internal/identity/README.md) |
| Uses features | [messages](../messages/README.md), [posts](../posts/README.md), [account](../account/README.md), [onboarding](../onboarding/README.md), [settings](../settings/README.md) |
| Used by | [account](../account/README.md), [settings](../settings/README.md), [posts](../posts/README.md), [onboarding](../onboarding/README.md), [messages](../messages/README.md), [moderation](../moderation/README.md), [engagement](../engagement/README.md), [location](../location/README.md), [notifications](../notifications/README.md), [rankings](../rankings/README.md), [search](../search/README.md), `lib/core`, `lib/app`, `lib/shared` |
| Tests | `app/test/features/auth/` |

## Key files

| Path | Role |
|---|---|
| `data/auth_repository.dart` | The only wrapper of the sign-in SDKs. It also gives `ApiClient` a fresh ID token. |
| `data/google_sign_in_bridge*.dart` | The part of Google sign-in that differs by platform |
| `domain` | The signed-in user, typed failures, the password rule |
| `presentation/bloc` | `AuthBloc`, the session for the whole app; password reset; resending the verification mail |
| `presentation/*.dart` | The welcome page, the sign-in page, the sign-out question |
| `presentation/widgets` | The parts of those pages, and `auth_gate.dart`. The gate wraps every protected page and shows the email check or the restricted view instead when needed. |

## How to extend

- **A new sign-in method:** add it to `AuthRepository`, map its errors to an `AuthFailure`, add a button in `social_sign_in_buttons.dart`. The server must accept the provider too.

## Watch out

- Ending a session does much more than calling the SDK. Go through `AuthBloc`, so that `AccountSessionReset` clears the last account's data.
- There is no sign-in by phone number, on purpose.

## See also

- [AUTHENTICATION_DESIGN.md](../../../../docs/design/AUTHENTICATION_DESIGN.md)
