import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../auth/domain/app_user.dart';
import '../../../media/domain/processed_image.dart';

sealed class OnboardingEvent {
  const OnboardingEvent();
}

/// Dispatched (from `app/bootstrap.dart`'s `AuthBloc` listener) once the user
/// is fully signed in (verified, or a non-password provider). Triggers
/// `GetMe`.
final class OnboardingUserAuthenticated extends OnboardingEvent {
  const OnboardingUserAuthenticated(this.user);
  final AppUser user;
}

/// Dispatched on sign-out so a new user never sees the previous one's state.
final class OnboardingUserSignedOut extends OnboardingEvent {
  const OnboardingUserSignedOut();
}

/// Retry after a transient error loading `GetMe`.
final class OnboardingRefreshRequested extends OnboardingEvent {
  const OnboardingRefreshRequested();
}

/// The handle field changed. Handled at once (onboarding audit P1-2): the
/// state's handle always matches the field, and Continue stays off until the
/// check for that exact handle answers. The server check itself is the
/// debounced [OnboardingHandleCheckRequested].
final class OnboardingHandleChanged extends OnboardingEvent {
  const OnboardingHandleChanged(this.handle);
  final String handle;
}

/// Added by [OnboardingBloc] itself after [OnboardingHandleChanged], never by a
/// screen: the debounced CheckHandleAvailability for [handle]. Dropped when
/// the field has moved on by the time it runs.
final class OnboardingHandleCheckRequested extends OnboardingEvent {
  const OnboardingHandleCheckRequested(this.handle);
  final String handle;
}

/// The name changed. The handle follows it until the person writes their own.
final class OnboardingDisplayNameChanged extends OnboardingEvent {
  const OnboardingDisplayNameChanged(this.displayName);
  final String displayName;
}

/// A photo was chosen for the profile and prepared on the device; null takes it
/// away again.
final class OnboardingPhotoChanged extends OnboardingEvent {
  const OnboardingPhotoChanged(this.photo);
  final ProcessedImage? photo;
}

/// The caller's own profile was edited (UpdateProfile / ChangeHandle
/// succeeded): swap in the server's copy. Ignored for any other user id.
final class OnboardingProfileUpdated extends OnboardingEvent {
  const OnboardingProfileUpdated(this.profile);
  final identity.Profile profile;
}

/// The optional area step was finished or skipped: it is not shown again.
final class OnboardingAreaStepFinished extends OnboardingEvent {
  const OnboardingAreaStepFinished();
}

/// The optional communities/starter step was finished or skipped: it is not
/// shown again.
final class OnboardingCommunitiesStepFinished extends OnboardingEvent {
  const OnboardingCommunitiesStepFinished();
}

final class OnboardingProfileSubmitted extends OnboardingEvent {
  const OnboardingProfileSubmitted();
}

/// Dispatched when the user taps back on the email-verification prompt shown
/// after `CreateProfile` returns `ERROR_REASON_EMAIL_NOT_VERIFIED` (see
/// `OnboardingStatus.emailVerificationRequired`). Returns to the
/// create-profile form — the handle and display name the user already typed
/// are kept — so they can retry once their email is verified.
final class OnboardingEmailVerificationDismissed extends OnboardingEvent {
  const OnboardingEmailVerificationDismissed();
}

/// The caller accepted or declined one follow request: the drawer
/// badge drops by one without another `GetMe`.
final class OnboardingFollowRequestAnswered extends OnboardingEvent {
  const OnboardingFollowRequestAnswered();
}

/// Sign-in methods were listed, confirmed, or removed in Settings: update the
/// Settings review banner immediately without waiting for another `GetMe`.
final class OnboardingSignInMethodsNeedReviewChanged extends OnboardingEvent {
  const OnboardingSignInMethodsNeedReviewChanged(this.needReview);
  final bool needReview;
}

/// The caller followed or unfollowed someone: adjust own `followingCount`
/// locally without spending a `GetMe` RPC.
final class OnboardingFollowingCountAdjusted extends OnboardingEvent {
  const OnboardingFollowingCountAdjusted(this.delta);
  final int delta;
}
