import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../data/account_repository.dart';

enum AccountStatus {
  idle,

  /// A call (or the re-authentication in front of it) is in flight.
  working,

  /// DeleteAccount was accepted.
  deleted,

  /// The user backed out of re-authentication. Nothing was sent.
  cancelled,

  /// Failed; see [AccountState.error] / [AccountState.authFailure].
  failed,

  /// An export was requested; see [AccountState.export].
  exportRequested,
}

@immutable
class AccountState {
  const AccountState({
    this.status = AccountStatus.idle,
    this.error,
    this.authFailure,
    this.export,
  });

  final AccountStatus status;
  final AppException? error;
  final AuthFailure? authFailure;
  final AccountExport? export;

  @override
  bool operator ==(Object other) =>
      other is AccountState &&
      other.status == status &&
      other.error == error &&
      other.authFailure == authFailure &&
      other.export == export;

  @override
  int get hashCode => Object.hash(status, error, authFailure, export);
}

/// Asks the user for their password (password accounts only); null means
/// they dismissed the prompt.
typedef PasswordPrompt = Future<String?> Function();

/// Drives DeleteAccount and RequestAccountExport.
///
/// - One idempotency key per intent: generated on the first attempt and
///   reused on every retry; cleared only on success.
/// - [deleteAccount] re-authenticates UP FRONT (re-auth, then DeleteAccount,
///   then the Apple token revoke on iOS/macOS once the deletion is accepted),
///   starting synchronously so a web popup opens inside the tap's user
///   gesture. A deletion that fails leaves the Apple sign-in untouched. Normal path: exactly one
///   DeleteAccount. A `REAUTH_REQUIRED` anyway (clock skew) gets one
///   re-auth + one retry with the same key, never a loop.
/// - [requestExport] also re-authenticates UP FRONT, the same way (the server
///   wants a recent sign-in for it), but never revokes the Apple token (that
///   is delete-only). A `REAUTH_REQUIRED` anyway gets the same single retry.
///   A cancelled re-authentication keeps the key, so the next tap reuses it.
/// - A cancelled re-authentication sends no RPC.
/// - The cubit never stays in `working`: every path ends in a terminal
///   state, and [reset] frees a flow stuck behind a provider UI that never
///   returned.
class AccountCubit extends Cubit<AccountState> {
  AccountCubit({
    required AccountRepository accountRepository,
    required AuthRepository authRepository,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    Uuid? uuid,
  }) : _accounts = accountRepository,
       _auth = authRepository,
       _onUnexpectedError = onUnexpectedError,
       _uuid = uuid ?? const Uuid(),
       super(const AccountState());

  final AccountRepository _accounts;
  final AuthRepository _auth;

  /// Crashlytics non-fatal hook for unexpected errors (never pass URLs).
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;
  final Uuid _uuid;

  String? _deleteKey;

  /// Set when the server said `REAUTH_REQUIRED` (or Firebase wanted a fresher
  /// sign-in): the next delete never skips the provider re-auth, so a stale
  /// "recent" guess cannot loop. Cleared once a re-auth succeeds.
  bool _forceReauth = false;
  String? _exportKey;

  /// The Apple authorization code from the delete flow's latest re-auth,
  /// revoked only once the deletion is accepted ([_revokeAppleIfAny]).
  String? _appleCode;

  /// Bumped by [reset]; results of an abandoned flow are dropped.
  int _generation = 0;

  bool _stale(int generation) => isClosed || generation != _generation;

  /// True while a DeleteAccount RPC is on the wire: its result must not be
  /// dropped (an accepted deletion has to be recorded), so [reset] waits.
  bool _rpcInFlight = false;

  /// Abandons an in-flight flow (e.g. the user left the screen or a provider
  /// UI never returned) and returns to idle. The idempotency keys are kept.
  /// A no-op while the DeleteAccount RPC is in flight.
  void reset() {
    if (isClosed || _rpcInFlight) return;
    _generation++;
    emit(const AccountState());
  }

  /// Call straight from the tap handler: no `await` runs before the
  /// re-authentication starts.
  ///
  /// [skipReauth] (Google accounts whose sign-in is recent enough for the
  /// server) goes straight to DeleteAccount; the single `REAUTH_REQUIRED`
  /// retry still re-authenticates. Ignored after a server `REAUTH_REQUIRED`.
  Future<void> deleteAccount({
    required PasswordPrompt promptPassword,
    bool skipReauth = false,
  }) async {
    if (isClosed || state.status == AccountStatus.working) return;
    // The account this flow deletes: the one signed in NOW, before any await
    // (another tab can switch users while a provider UI or the RPC runs).
    final deletingUid = _auth.currentUser?.uid;
    final generation = ++_generation;
    final key = _deleteKey ??= _uuid.v4();
    _appleCode = null;
    emit(const AccountState(status: AccountStatus.working));
    try {
      if (!skipReauth || _forceReauth) {
        await _reauthenticate(promptPassword, revokeApple: true);
      }
      if (_stale(generation)) return;
      try {
        await _withReauth(
          () async {
            _rpcInFlight = true;
            try {
              return await _accounts.deleteAccount(idempotencyKey: key);
            } finally {
              _rpcInFlight = false;
            }
          },
          promptPassword,
          generation,
          revokeApple: true,
        );
        // Accepted: revoke now, also for an abandoned flow (the deletion
        // goes ahead either way), before the screen signs out.
        await _revokeAppleIfAny();
      } on ProfileRequiredException catch (e) {
        // L-5: no profile (or the identity gate refused an unverified
        // caller), so the server has nothing to delete. Only the explicit
        // server reason qualifies, never a code-only FAILED_PRECONDITION.
        if (!e.fromServerReason || _stale(generation)) rethrow;
        // The client delete needs the signed-in user, so revoke first.
        await _revokeAppleIfAny();
        await _deleteAuthUserFromClient();
      }
      // The account is gone: the session's end (the screen's sign-out, or a
      // null user from the revoked token first) is an account deletion,
      // which wipes the encrypted vault. Recorded for the uid captured when
      // the flow started, and only while no OTHER account is signed in now
      // (null: the revoked token already signed that account out).
      final now = _auth.currentUser?.uid;
      if (deletingUid != null && (now == null || now == deletingUid)) {
        _auth.noteAccountDeleted(deletingUid);
      }
      if (_stale(generation)) return;
      _deleteKey = null;
      emit(const AccountState(status: AccountStatus.deleted));
    } catch (error, stack) {
      _fail(generation, error, stack);
    }
  }

  /// Deletes the Firebase Auth user from the device. Firebase's own
  /// `requires-recent-login` is shown as the normal re-auth prompt.
  Future<void> _deleteAuthUserFromClient() async {
    try {
      await _auth.deleteCurrentUser();
    } on AuthRequiresRecentLogin {
      _forceReauth = true;
      throw const ReauthRequiredException('Please sign in again.');
    }
  }

  /// Returns the accepted export even when the flow was abandoned while the
  /// RPC was in flight (the server has already started the job, so the
  /// caller must still be able to record the id); null on failure, cancel or
  /// a blocked double tap.
  ///
  /// Call straight from the tap handler: no `await` runs before the
  /// re-authentication starts.
  Future<AccountExport?> requestExport({
    required PasswordPrompt promptPassword,
    bool zip = false,
  }) async {
    if (isClosed || state.status == AccountStatus.working) return null;
    final generation = ++_generation;
    final key = _exportKey ??= _uuid.v4();
    emit(const AccountState(status: AccountStatus.working));
    try {
      await _reauthenticate(promptPassword, revokeApple: false);
      if (_stale(generation)) return null;
      final export = await _withReauth(
        () => _accounts.requestExport(idempotencyKey: key, zip: zip),
        promptPassword,
        generation,
        revokeApple: false,
      );
      _exportKey = null;
      if (_stale(generation)) return export;
      emit(AccountState(status: AccountStatus.exportRequested, export: export));
      return export;
    } catch (error, stack) {
      _fail(generation, error, stack);
      return null;
    }
  }

  /// Re-authenticates and nothing else (no RPC, never revokes the Apple
  /// token): the export download link is only handed to a recent sign-in.
  /// Returns true on success; a cancel or failure lands in [state] and
  /// returns false.
  ///
  /// Call straight from the tap handler: no `await` runs before the
  /// re-authentication starts.
  Future<bool> reauthenticate({required PasswordPrompt promptPassword}) async {
    if (isClosed || state.status == AccountStatus.working) return false;
    final generation = ++_generation;
    emit(const AccountState(status: AccountStatus.working));
    try {
      await _reauthenticate(promptPassword, revokeApple: false);
      if (_stale(generation)) return false;
      emit(const AccountState());
      return true;
    } catch (error, stack) {
      _fail(generation, error, stack);
      return false;
    }
  }

  /// Runs [call]; on [ReauthRequiredException] re-authenticates once and
  /// retries once.
  Future<T> _withReauth<T>(
    Future<T> Function() call,
    PasswordPrompt promptPassword,
    int generation, {
    required bool revokeApple,
  }) async {
    try {
      return await call();
    } on ReauthRequiredException {
      _forceReauth = true;
      // Only reached for clock skew: both flows re-authenticate up front. A
      // web popup opened from this continuation is outside the tap's user
      // gesture and would be blocked: surface the error instead; the next
      // tap re-authenticates up front and reuses the same key.
      if (_stale(generation) || _auth.reauthNeedsGesture) rethrow;
      // A fresh Apple code from this second re-auth replaces the first.
      await _reauthenticate(promptPassword, revokeApple: revokeApple);
      if (_stale(generation)) rethrow;
      return call();
    }
  }

  /// Re-authenticates; a cancel becomes [_Cancelled]. In the delete flow the
  /// Apple authorization code is kept for [_revokeAppleIfAny], which runs
  /// only after the deletion is accepted.
  Future<void> _reauthenticate(
    PasswordPrompt promptPassword, {
    required bool revokeApple,
  }) async {
    final ReauthResult result;
    try {
      result = await _auth.reauthenticate(promptPassword: promptPassword);
    } on AuthCancelled {
      throw const _Cancelled();
    }
    _forceReauth = false;
    final code = result.appleAuthorizationCode;
    if (revokeApple && code != null && code.isNotEmpty) _appleCode = code;
  }

  /// Revokes the Sign in with Apple token with the kept code (Apple's
  /// account-deletion rule, plan Q7), once. Best-effort: a failure is
  /// reported and never undoes or blocks the accepted deletion.
  Future<void> _revokeAppleIfAny() async {
    final code = _appleCode;
    _appleCode = null;
    if (code == null) return;
    try {
      await _auth.revokeAppleToken(code);
    } catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
    }
  }

  /// Drops a shown failure or cancel (the user is editing the form again).
  void dismissMessage() {
    if (isClosed) return;
    if (state.status == AccountStatus.failed ||
        state.status == AccountStatus.cancelled) {
      emit(const AccountState());
    }
  }

  void _fail(int generation, Object error, StackTrace stack) {
    if (_stale(generation)) return;
    if (error is _Cancelled) {
      emit(const AccountState(status: AccountStatus.cancelled));
    } else if (error is AuthFailure) {
      emit(AccountState(status: AccountStatus.failed, authFailure: error));
    } else if (error is AppException) {
      if (error is UnknownApiException) _onUnexpectedError?.call(error, stack);
      emit(AccountState(status: AccountStatus.failed, error: error));
    } else {
      _onUnexpectedError?.call(error, stack);
      emit(
        const AccountState(
          status: AccountStatus.failed,
          error: UnknownApiException('Something went wrong. Please try again.'),
        ),
      );
    }
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
