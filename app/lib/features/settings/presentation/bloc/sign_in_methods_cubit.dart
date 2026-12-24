import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../onboarding/data/identity_repository.dart';

enum SignInMethodsStatus { loading, ready, failed }

/// Outcome of a confirm or remove action in [SignInMethodsCubit].
enum SignInMethodActionOutcome {
  succeeded,
  cancelled,
  needsReauth,
  unconfirmedSession,
  failed,
  notAttempted,
}

/// The [SignInMethodsState.busyMethodRef] of "Sign out everywhere else".
const kOtherSessionsRef = 'other-sessions';

/// Result of a confirm or remove action in [SignInMethodsCubit].
typedef SignInMethodActionResult = ({
  SignInMethodActionOutcome outcome,
  AppException? error,
  bool otherSessionsEnded,
});

/// State of Settings > Sign-in methods. Plain immutable class (no generated
/// `toString` that could log opaque `methodRef` or email values).
@immutable
class SignInMethodsState {
  const SignInMethodsState({
    this.status = SignInMethodsStatus.loading,
    this.methods = const [],
    this.busyMethodRef,
    this.error,
  });

  final SignInMethodsStatus status;
  final List<identity.SignInMethod> methods;

  /// The `methodRef` currently being confirmed or removed
  /// ([kOtherSessionsRef] while the other sessions are being ended); disables
  /// row actions while non-null.
  final String? busyMethodRef;

  /// Load failure when [status] is [SignInMethodsStatus.failed].
  final AppException? error;

  /// True while any method is still unconfirmed.
  bool get hasUnconfirmed => methods.any(
    (m) => m.state == identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
  );

  /// Provider ids of methods that are already confirmed (used to bias re-auth
  /// toward confirmed methods when confirming or removing).
  List<String> get confirmedProviderIds => [
    for (final m in methods)
      if (m.state == identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED)
        m.providerId,
  ];
}

/// Loads, confirms, and removes sign-in methods for the signed-in account.
class SignInMethodsCubit extends Cubit<SignInMethodsState> {
  SignInMethodsCubit({
    required IdentityRepository identityRepository,
    this.endOtherSessions,
    this.onNeedReviewChanged,
    this.onUnexpectedError,
    Uuid? uuid,
  }) : _identityRepository = identityRepository,
       _uuid = uuid ?? const Uuid(),
       super(const SignInMethodsState());

  final IdentityRepository _identityRepository;

  /// Ends every session of the account but this one; null where that is not
  /// offered.
  final Future<void> Function()? endOtherSessions;
  final void Function(bool needReview)? onNeedReviewChanged;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;
  final Uuid _uuid;

  bool _busy = false;

  void _report(String step, StackTrace stack) =>
      onUnexpectedError?.call(StateError(step), stack);

  Future<void> load() async {
    if (isClosed) return;
    emit(
      SignInMethodsState(
        status: SignInMethodsStatus.loading,
        methods: state.methods,
        busyMethodRef: state.busyMethodRef,
      ),
    );
    try {
      final methods = await _identityRepository.listSignInMethods();
      if (isClosed) return;
      final next = SignInMethodsState(
        status: SignInMethodsStatus.ready,
        methods: List.unmodifiable(methods),
      );
      emit(next);
      onNeedReviewChanged?.call(next.hasUnconfirmed);
    } catch (e, stack) {
      if (isClosed) return;
      if (e is! AppException) _report('listSignInMethods', stack);
      emit(
        SignInMethodsState(
          status: SignInMethodsStatus.failed,
          error: e is AppException ? e : null,
        ),
      );
    }
  }

  /// Confirms [methodRef]. If the server answers `REAUTH_REQUIRED`, prompts
  /// [reauth] and retries with the SAME idempotency key.
  Future<SignInMethodActionResult> confirm(
    String methodRef, {
    required Future<bool> Function({bool again}) reauth,
  }) async {
    if (isClosed || _busy || state.status != SignInMethodsStatus.ready) {
      return (
        outcome: SignInMethodActionOutcome.notAttempted,
        error: null,
        otherSessionsEnded: false,
      );
    }
    _busy = true;
    emit(
      SignInMethodsState(
        status: state.status,
        methods: state.methods,
        busyMethodRef: methodRef,
      ),
    );
    final key = _uuid.v4();
    try {
      final updated = await _runWithReauth(
        call: () => _identityRepository.confirmSignInMethods(
          idempotencyKey: key,
          methodRefs: [methodRef],
        ),
        reauth: reauth,
      );
      if (updated == null) {
        _clearBusy();
        return (
          outcome: SignInMethodActionOutcome.cancelled,
          error: null,
          otherSessionsEnded: false,
        );
      }
      if (!isClosed) {
        final next = SignInMethodsState(
          status: SignInMethodsStatus.ready,
          methods: List.unmodifiable(updated),
        );
        emit(next);
        onNeedReviewChanged?.call(next.hasUnconfirmed);
      }
      return (
        outcome: SignInMethodActionOutcome.succeeded,
        error: null,
        otherSessionsEnded: false,
      );
    } on ReauthRequiredException catch (e) {
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.needsReauth,
        error: e,
        otherSessionsEnded: false,
      );
    } on SignInMethodUnconfirmedException catch (e) {
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.unconfirmedSession,
        error: e,
        otherSessionsEnded: false,
      );
    } catch (e, stack) {
      if (e is! AppException) _report('confirmSignInMethods', stack);
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.failed,
        error: e is AppException ? e : null,
        otherSessionsEnded: false,
      );
    } finally {
      _busy = false;
    }
  }

  /// Removes [methodRef]. Refuses locally when [methodRef] is the current
  /// session's method or the account's last sign-in method. Prompts [reauth]
  /// if `REAUTH_REQUIRED` and retries with the SAME idempotency key.
  Future<SignInMethodActionResult> remove(
    String methodRef, {
    required Future<bool> Function({bool again}) reauth,
  }) async {
    if (isClosed || _busy || state.status != SignInMethodsStatus.ready) {
      return (
        outcome: SignInMethodActionOutcome.notAttempted,
        error: null,
        otherSessionsEnded: false,
      );
    }
    final target = state.methods
        .where((m) => m.methodRef == methodRef)
        .firstOrNull;
    if (target == null || target.current || state.methods.length <= 1) {
      return (
        outcome: SignInMethodActionOutcome.notAttempted,
        error: null,
        otherSessionsEnded: false,
      );
    }
    _busy = true;
    emit(
      SignInMethodsState(
        status: state.status,
        methods: state.methods,
        busyMethodRef: methodRef,
      ),
    );
    final key = _uuid.v4();
    try {
      final response = await _runWithReauth(
        call: () => _identityRepository.removeSignInMethod(
          idempotencyKey: key,
          methodRef: methodRef,
        ),
        reauth: reauth,
      );
      if (response == null) {
        _clearBusy();
        return (
          outcome: SignInMethodActionOutcome.cancelled,
          error: null,
          otherSessionsEnded: false,
        );
      }
      if (!isClosed) {
        final next = SignInMethodsState(
          status: SignInMethodsStatus.ready,
          methods: List.unmodifiable(response.methods),
        );
        emit(next);
        onNeedReviewChanged?.call(next.hasUnconfirmed);
      }
      return (
        outcome: SignInMethodActionOutcome.succeeded,
        error: null,
        otherSessionsEnded: response.otherSessionsEnded,
      );
    } on ReauthRequiredException catch (e) {
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.needsReauth,
        error: e,
        otherSessionsEnded: false,
      );
    } on SignInMethodUnconfirmedException catch (e) {
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.unconfirmedSession,
        error: e,
        otherSessionsEnded: false,
      );
    } catch (e, stack) {
      if (e is! AppException) _report('removeSignInMethod', stack);
      _clearBusy();
      return (
        outcome: SignInMethodActionOutcome.failed,
        error: e is AppException ? e : null,
        otherSessionsEnded: false,
      );
    } finally {
      _busy = false;
    }
  }

  /// Signs the account out on every other device ([endOtherSessions]), asking
  /// [reauth] when the server wants a recent sign-in.
  Future<SignInMethodActionResult> signOutElsewhere({
    required Future<bool> Function({bool again}) reauth,
  }) async {
    final end = endOtherSessions;
    if (end == null ||
        isClosed ||
        _busy ||
        state.status != SignInMethodsStatus.ready) {
      return (
        outcome: SignInMethodActionOutcome.notAttempted,
        error: null,
        otherSessionsEnded: false,
      );
    }
    _busy = true;
    emit(
      SignInMethodsState(
        status: state.status,
        methods: state.methods,
        busyMethodRef: kOtherSessionsRef,
      ),
    );
    var outcome = SignInMethodActionOutcome.failed;
    AppException? error;
    try {
      final done = await _runWithReauth(
        call: () async {
          await end();
          return true;
        },
        reauth: reauth,
      );
      outcome = done == null
          ? SignInMethodActionOutcome.cancelled
          : SignInMethodActionOutcome.succeeded;
    } on ReauthRequiredException catch (e) {
      outcome = SignInMethodActionOutcome.needsReauth;
      error = e;
    } on SignInMethodUnconfirmedException catch (e) {
      outcome = SignInMethodActionOutcome.unconfirmedSession;
      error = e;
    } catch (e, stack) {
      if (e is AppException) {
        error = e;
      } else {
        _report('endOtherSessions', stack);
      }
    } finally {
      _busy = false;
      _clearBusy();
    }
    return (
      outcome: outcome,
      error: error,
      otherSessionsEnded: outcome == SignInMethodActionOutcome.succeeded,
    );
  }

  /// Runs [call]. On `REAUTH_REQUIRED`, asks [reauth] and retries once with
  /// the same idempotency key; on a second `REAUTH_REQUIRED`, asks
  /// `reauth(again: true)` once more. Returns null if the user cancelled.
  Future<T?> _runWithReauth<T>({
    required Future<T> Function() call,
    required Future<bool> Function({bool again}) reauth,
  }) async {
    try {
      return await call();
    } on ReauthRequiredException {
      if (!await reauth(again: false)) return null;
      if (isClosed) return null;
      try {
        return await call();
      } on ReauthRequiredException {
        if (!await reauth(again: true)) return null;
        if (isClosed) return null;
        return await call();
      }
    }
  }

  void _clearBusy() {
    if (isClosed) return;
    emit(
      SignInMethodsState(
        status: state.status,
        methods: state.methods,
      ),
    );
  }
}
