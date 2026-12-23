import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// The Scheduled list's two flag modes: `posts` alone (a caller dropped from
/// the `scheduled_posts` allowlist: Cancel and Dismiss only) and with
/// `scheduled_posts` (Edit and Post now too).
const kScheduledListOnly = <String>{kFeaturePosts};
const kScheduledActions = <String>{kFeaturePosts, kFeatureScheduledPosts};

/// An [OnboardingBloc] that is ready with [flags] on.
OnboardingBloc onboardingWithFlags(Set<String> flags) {
  final bloc = _MockOnboardingBloc();
  whenListen(
    bloc,
    const Stream<OnboardingState>.empty(),
    initialState: OnboardingState(
      status: OnboardingStatus.ready,
      enabledFeatures: flags,
    ),
  );
  return bloc;
}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

/// An [AuthBloc] with `uid-1` signed in.
AuthBloc signedInAuthBloc() {
  final bloc = _MockAuthBloc();
  whenListen(
    bloc,
    const Stream<AuthState>.empty(),
    initialState: const AuthState(
      status: AuthStatus.authenticated,
      user: AppUser(
        uid: 'uid-1',
        email: 'a@example.com',
        emailVerified: true,
        isPasswordProvider: true,
      ),
    ),
  );
  return bloc;
}
