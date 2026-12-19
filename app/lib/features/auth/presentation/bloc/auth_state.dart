import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/session/session_end.dart';
import '../../domain/app_user.dart';

export '../../../../core/session/session_end.dart' show SessionEnd;
import '../../domain/auth_failure.dart';

part 'auth_state.freezed.dart';

enum AuthStatus {
  /// Firebase hasn't reported the initial auth state yet. Show a splash.
  unknown,
  unauthenticated,

  /// Signed in with email/password but the address hasn't been confirmed.
  needsEmailVerification,
  authenticated,
}

/// Which sign-in / auth submission is currently in flight, so the UI can show
/// the loader on the active control (email form, Google pill, Apple pill).
enum AuthSubmitAction { email, google, apple, verification }

@freezed
abstract class AuthState with _$AuthState {
  const factory AuthState({
    @Default(AuthStatus.unknown) AuthStatus status,
    AppUser? user,
    @Default(false) bool isSubmitting,
    AuthSubmitAction? submittingAction,
    @Default(false) bool isSigningOut,
    AuthFailure? failure,

    /// How the last signed-in session ended: [SessionEnd.userSignedOut]
    /// after an `AuthSignOutRequested`, [SessionEnd.accountDeleted] after the
    /// account-deletion flow, [SessionEnd.sessionLost] for every other
    /// transition to no user (an auth stream error included). Set in the
    /// same state that drops the user; null until a session has ended.
    SessionEnd? lastSessionEnd,

    /// The last session ended because the server refused it with
    /// SESSION_ENDED (a device was removed from the account on another
    /// device; lane D PR 4, ruling 2): the sign-in screens show
    /// [SessionEndedException.userMessage]. Set in the state that drops the
    /// user, only for that cause; cleared when a user signs in.
    @Default(false) bool signedOutByDeviceRemoval,

    /// The last session ended because THIS device removed another device
    /// and the server signed every session out (`other_sessions_ended`; H1
    /// revokes this device's sign-in too): the app signed out on purpose
    /// ([AuthSignedOutAfterOwnRemoval]) and the sign-in screens show the
    /// remover's notice. The end is [SessionEnd.sessionLost] (the vault is
    /// closed and kept). Never set together with [signedOutByDeviceRemoval];
    /// cleared when a user signs in.
    @Default(false) bool signedOutAfterOwnRemoval,

    /// A sign-in was refused because the email already uses another sign-in
    /// method (auth audit P2-2): the repository keeps the refused credential
    /// and links it once the person signs in the way they did before. The
    /// sign-in screens explain that; cleared when a user signs in or the
    /// person dismisses it ([AuthPendingLinkDismissed]).
    @Default(false) bool linkPending,
  }) = _AuthState;

  const AuthState._();

  bool get isAuthenticated => status == AuthStatus.authenticated;

  /// Nobody is signed in because the last session ended without the user
  /// asking (a sign-in the server kept refusing, a revoked or expired one),
  /// and no device-removal notice explains it (audit P3-14). The sign-in
  /// screens say so instead of opening as if nothing happened.
  bool get signedOutUnexpectedly =>
      user == null &&
      lastSessionEnd == SessionEnd.sessionLost &&
      !signedOutByDeviceRemoval &&
      !signedOutAfterOwnRemoval;

  /// Whether the sign-in screens show a [SessionEnd] notice at all.
  bool get showsSessionEndNotice =>
      signedOutByDeviceRemoval ||
      signedOutAfterOwnRemoval ||
      signedOutUnexpectedly;
}
