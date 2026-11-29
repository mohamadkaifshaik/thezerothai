import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../account/presentation/widgets/account_restricted_view.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';
import 'sign_in_method_unconfirmed_view.dart';
import 'verify_email_view.dart';

/// Wraps every protected route. Shows the email-verification prompt in place
/// of [child] when the signed-in user hasn't verified their email yet, so
/// the prompt works without a dedicated route (see [VerifyEmailView]).
///
/// A suspended (restricted) account gets [AccountRestrictedView] instead: its
/// RPCs all answer ACCOUNT_RESTRICTED, so no screen could work.
///
/// A session refused with `ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED` gets
/// [SignInMethodUnconfirmedView] instead (no auto-sign-out loop).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final status = context.select((AuthBloc bloc) => bloc.state.status);
    if (status == AuthStatus.needsEmailVerification) {
      return const VerifyEmailView();
    }
    if (_accountRestricted(context)) return const AccountRestrictedView();
    if (_signInMethodUnconfirmed(context)) {
      return const SignInMethodUnconfirmedView();
    }
    return child;
  }
}

/// Whether the signed-in account is restricted. False when no onboarding flow
/// is provided (screens used standalone): a nullable lookup, no exceptions.
bool _accountRestricted(BuildContext context) {
  return context.select<OnboardingBloc?, bool>(
    (bloc) => bloc?.state.accountRestricted ?? false,
  );
}

/// Whether the signed-in session used an unconfirmed sign-in method after a
/// session cut. False when no onboarding flow is provided.
bool _signInMethodUnconfirmed(BuildContext context) {
  return context.select<OnboardingBloc?, bool>(
    (bloc) => bloc?.state.signInMethodUnconfirmed ?? false,
  );
}
