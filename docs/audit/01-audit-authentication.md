# Authentication, onboarding and identity

Phase 1 · Module 2 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Email creation and verification feed the profile form. The form passes the handle, trimmed name and a retained operation key at `app/lib/features/onboarding/presentation/bloc/onboarding_bloc.dart:436-449`. The Go service validates those fields before attempting creation at `backend/internal/identity/service.go:206-242`. The separate public waitlist accepts POST, checks origin and routes joined versus existing records at `backend/internal/waitlist/handler.go:86-115` and `backend/internal/waitlist/handler.go:143-160`.

## 2.1 · P1 · Verification copy promises a message even when delivery failed

`app/lib/features/auth/data/auth_repository.dart:202-225` deliberately keeps account creation successful if sending fails. `app/lib/features/auth/presentation/widgets/verify_email_view.dart:96-111` always says the link was sent. A new user can wait indefinitely for mail that was never requested successfully.

**Recommended change** — Keep the created account. Return a delivery outcome, show a clear resend option on failure and announce its result using the existing live region. Avoid promising delivery even after provider acceptance.

## 2.2 · P1 · Reconfirmation can be credited to the wrong active account

The provider flow captures a user at `app/lib/features/auth/data/auth_repository.dart:458-476`. After awaiting a token refresh at `app/lib/features/auth/data/auth_repository.dart:534-561` it stamps whichever UID is current. A switch while the dialog is open can make the Google-only deletion UI at `app/lib/features/auth/data/auth_repository.dart:121-137` treat the replacement account as recently confirmed. This concerns client prompt state. Server acceptance has not been established.

**Recommended change** — Capture the auth generation and UID together. Discard completion on either mismatch before setting the timestamp or returning provider-specific results. Clear the local marker on account replacement.

## Platform and experience checks

On Web switch tabs during popup completion. On iOS cancel Apple confirmation and on Android return from the mail app via Back. Keep the verification screen reachable, expose resend and prevent double submissions using the busy state at `app/lib/features/auth/presentation/widgets/verify_email_view.dart:68-86`.

## Ownership and decomposition

Move provider-specific reauthentication from `app/lib/features/auth/data/auth_repository.dart:458-561` into `app/lib/features/auth/data/provider_reauth.dart`. Keep ownership checks in AuthRepository. Move delivery state into `app/lib/features/auth/presentation/bloc/verification_delivery_cubit.dart` and retain profile creation in OnboardingBloc.

## Regression coverage

`app/test/features/auth/data/auth_repository_test.dart:565-581` covers successful signup despite failed mail. Add a widget assertion for the failure copy, resend and successful reload. Delay a reconfirmation across A → B and A → signed out → A. Verify no prior success is reused. Check handle contention and repeated waitlist submissions separately.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
