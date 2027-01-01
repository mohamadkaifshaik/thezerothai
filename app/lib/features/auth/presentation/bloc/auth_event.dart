import '../../../../core/session/session_end.dart';
import '../../data/auth_repository.dart' show SignInProbe;
import '../../domain/app_user.dart';

export '../../../../core/session/session_end.dart' show SessionEnd;

sealed class AuthEvent {
  const AuthEvent();
}

/// Starts listening to Firebase's auth state. Dispatched once at app start.
final class AuthSubscriptionRequested extends AuthEvent {
  const AuthSubscriptionRequested();
}

/// Internal: the Firebase auth state changed (sign-in, sign-out, reload).
final class AuthUserChanged extends AuthEvent {
  const AuthUserChanged(this.user, {this.fromStreamError = false});
  final AppUser? user;

  /// The auth stream failed (the user is then null): always a lost session,
  /// never an explicit sign-out.
  final bool fromStreamError;
}

final class AuthEmailSignUpRequested extends AuthEvent {
  const AuthEmailSignUpRequested({required this.email, required this.password});
  final String email;
  final String password;
}

final class AuthEmailSignInRequested extends AuthEvent {
  const AuthEmailSignInRequested({required this.email, required this.password});
  final String email;
  final String password;
}

final class AuthGoogleSignInRequested extends AuthEvent {
  const AuthGoogleSignInRequested();
}

final class AuthAppleSignInRequested extends AuthEvent {
  const AuthAppleSignInRequested();
}

final class AuthEmailVerificationResendRequested extends AuthEvent {
  const AuthEmailVerificationResendRequested();
}

/// The user tapped "I opened the link" on the verification prompt, or the page
/// looks by itself ([silent]): that one shows no progress, no failure and no
/// "not verified yet".
final class AuthEmailVerificationCheckRequested extends AuthEvent {
  const AuthEmailVerificationCheckRequested({this.silent = false});
  final bool silent;
}

/// The explicit intent to leave the account. [reason] is
/// [SessionEnd.userSignedOut] for "Sign out" and [SessionEnd.accountDeleted]
/// for the sign-out the account-deletion flow does; either wipes the
/// encrypted vault.
///
/// [uid] is the account the request was EXPRESSED for (captured where the
/// person tapped). When another account is signed in by the time the event
/// is handled, the request is dropped: nobody is signed out and nothing is
/// armed, so a tab that switched users never turns another account's end
/// into a wipe. When NOBODY is signed in it still runs the sign-out (push
/// unregister, provider sign-out) and arms nothing. Without a [uid] the intent binds to whoever is signed in at
/// handling time; every arming caller in the app passes one. Value
/// equality, so tests can verify the uid.
final class AuthSignOutRequested extends AuthEvent {
  const AuthSignOutRequested({
    this.reason = SessionEnd.userSignedOut,
    this.uid,
    this.arm = true,
    this.replacesEmail = false,
  }) : assert(reason != SessionEnd.sessionLost);
  final SessionEnd reason;
  final String? uid;

  /// False for a sign-out that must NOT be treated as an explicit end (the
  /// account-deleted page reached without knowing which account was
  /// deleted): the user is signed out, but no intent is armed and no
  /// explicit hook runs, so the vault treats it as a lost session (kept).
  final bool arm;

  /// "Use a different email": the next page is Create account, with the
  /// address still there to correct.
  final bool replacesEmail;

  @override
  bool operator ==(Object other) =>
      other is AuthSignOutRequested &&
      other.reason == reason &&
      other.uid == uid &&
      other.arm == arm &&
      other.replacesEmail == replacesEmail;

  @override
  int get hashCode => Object.hash(reason, uid, arm, replacesEmail);
}

/// Internal: the server ended [uid]'s session (SESSION_ENDED, and again after
/// one forced token refresh; `SessionEndedInterceptor`). Dispatched through
/// `AuthRepository.onServerEndedSession`. Signs [uid] out as
/// [SessionEnd.sessionLost] (the vault is kept), once per burst; ignored when
/// another account (or nobody) is signed in.
final class AuthSessionEndedByServer extends AuthEvent {
  const AuthSessionEndedByServer(this.uid);
  final String uid;
}

/// Internal: the server kept refusing [uid]'s ID token after a forced
/// refresh (UNAUTHENTICATED with no reason; audit P2-3). Dispatched through
/// `AuthRepository.onServerRefusedSignIn`. Signs [uid] out as
/// [SessionEnd.sessionLost] (the vault is kept), once per burst, with the
/// plain lost-session notice; ignored when another account (or nobody) is
/// signed in, or while a device-removal sign-out of [uid] runs.
final class AuthSignInRefusedByServer extends AuthEvent {
  const AuthSignInRefusedByServer(this.uid);
  final String uid;
}

/// Internal: THIS device removed another device of [uid]'s account and the
/// server answered `other_sessions_ended` (H1 revoked every sign-in, this
/// one included). Dispatched through `AuthRepository.onRemovalSignedOutAll`.
/// Signs [uid] out at once as [SessionEnd.sessionLost] (the vault is kept)
/// with the remover's notice, once per burst; ignored when another account
/// (or nobody) is signed in.
final class AuthSignedOutAfterOwnRemoval extends AuthEvent {
  const AuthSignedOutAfterOwnRemoval(this.uid, {this.probed});
  final String uid;

  /// Fix round 2, F1: the answer of the probe the caller already ran
  /// (`AuthRepository.checkOwnRemoval`); null: the bloc probes itself.
  final SignInProbe? probed;
}

/// Clears a transient [AuthState.failure] after the UI has shown it.
final class AuthFailureDismissed extends AuthEvent {
  const AuthFailureDismissed();
}

/// The person dismissed the "sign in the way you did before" note: the
/// refused credential is dropped and nothing is linked.
final class AuthPendingLinkDismissed extends AuthEvent {
  const AuthPendingLinkDismissed();
}
