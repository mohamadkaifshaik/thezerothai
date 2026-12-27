import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../account/data/account_repository.dart';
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

/// The [SignInMethodsState.busyMethodRef] while the password is changed.
const kPasswordChangeRef = 'password-change';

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
    this.sessions = const [],
    this.busyMethodRef,
    this.error,
  });

  final SignInMethodsStatus status;
  final List<identity.SignInMethod> methods;

  /// Where the account is signed in, this session first; empty when that is
  /// not known.
  final List<identity.AccountSession> sessions;

  /// The `methodRef` currently being confirmed or removed, or the id of the
  /// session being ended ([kOtherSessionsRef] for all of them); disables
  /// row actions while non-null.
  final String? busyMethodRef;

  /// Load failure when [status] is [SignInMethodsStatus.failed].
  final AppException? error;

  /// True while any method is still unconfirmed.
  bool get hasUnconfirmed => methods.any(
    (m) =>
        m.state == identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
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
    this.accounts,
    this.onNeedReviewChanged,
    this.onUnexpectedError,
    Uuid? uuid,
  }) : _identityRepository = identityRepository,
       _uuid = uuid ?? const Uuid(),
       super(const SignInMethodsState());

  final IdentityRepository _identityRepository;

  /// Lists and ends the account's other sessions; null where that is not
  /// offered.
  final AccountRepository? accounts;
  final void Function(bool needReview)? onNeedReviewChanged;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;
  final Uuid _uuid;

  bool _busy = false;

  void _report(String step, StackTrace stack) =>
      onUnexpectedError?.call(StateError(step), stack);

  /// Runs [change] with the page's actions disabled, so a second tap cannot
  /// start another one.
  Future<void> whilePasswordChanges(Future<void> Function() change) async {
    void busy(String? ref) {
      if (isClosed) return;
      emit(
        SignInMethodsState(
          status: state.status,
          methods: state.methods,
          sessions: state.sessions,
          busyMethodRef: ref,
        ),
      );
    }

    busy(kPasswordChangeRef);
    try {
      await change();
    } finally {
      busy(null);
    }
  }

  Future<void> load() async {
    if (isClosed) return;
    emit(
      SignInMethodsState(
        status: SignInMethodsStatus.loading,
        methods: state.methods,
        sessions: state.sessions,
        busyMethodRef: state.busyMethodRef,
      ),
    );
    try {
      final (methods, sessions) = await (
        _identityRepository.listSignInMethods(),
        _listSessions(),
      ).wait;
      if (isClosed) return;
      final next = SignInMethodsState(
        status: SignInMethodsStatus.ready,
        methods: List.unmodifiable(methods),
        sessions: List.unmodifiable(sessions),
      );
      emit(next);
      onNeedReviewChanged?.call(next.hasUnconfirmed);
    } catch (failure, trace) {
      if (isClosed) return;
      final (e, stack) = failure is ParallelWaitError
          ? (
              failure.errors.$1.error as Object,
              failure.errors.$1.stackTrace as StackTrace,
            )
          : (failure, trace);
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
        sessions: state.sessions,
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
          sessions: state.sessions,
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
        sessions: state.sessions,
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
          sessions: response.otherSessionsEnded
              ? _onlyThis(state.sessions)
              : state.sessions,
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

  /// The page is as good without the list: a failure leaves it empty.
  Future<List<identity.AccountSession>> _listSessions() async {
    try {
      return await accounts?.listSessions() ?? const [];
    } catch (e, stack) {
      if (e is! AppException) _report('listSessions', stack);
      return const [];
    }
  }

  static List<identity.AccountSession> _onlyThis(
    List<identity.AccountSession> sessions,
  ) => [...sessions.where((s) => s.current)];

  /// Signs the account out on every other device, asking [reauth] when the
  /// server wants a recent sign-in.
  Future<SignInMethodActionResult> signOutElsewhere({
    required Future<bool> Function({bool again}) reauth,
  }) => _endSessions(
    kOtherSessionsRef,
    (accounts) => accounts.endOtherSessions(
      reason: identity.EndSessionsReason.END_SESSIONS_REASON_USER_REQUESTED,
    ),
    _onlyThis,
    reauth,
  );

  /// Signs the account out of the session [id], as [signOutElsewhere].
  Future<SignInMethodActionResult> signOutOf(
    String id, {
    required Future<bool> Function({bool again}) reauth,
  }) => _endSessions(
    id,
    (accounts) => accounts.endSession(id),
    (sessions) => [...sessions.where((s) => s.id != id)],
    reauth,
  );

  Future<SignInMethodActionResult> _endSessions(
    String busyRef,
    Future<void> Function(AccountRepository accounts) end,
    List<identity.AccountSession> Function(
      List<identity.AccountSession> sessions,
    )
    left,
    Future<bool> Function({bool again}) reauth,
  ) async {
    final accounts = this.accounts;
    if (accounts == null ||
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
        sessions: state.sessions,
        busyMethodRef: busyRef,
      ),
    );
    var outcome = SignInMethodActionOutcome.failed;
    var sessions = state.sessions;
    AppException? error;
    try {
      final done = await _runWithReauth(
        call: () async {
          await end(accounts);
          return true;
        },
        reauth: reauth,
      );
      if (done == null) {
        outcome = SignInMethodActionOutcome.cancelled;
      } else {
        outcome = SignInMethodActionOutcome.succeeded;
        sessions = List.unmodifiable(left(sessions));
      }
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
        _report('endSessions', stack);
      }
    } finally {
      _busy = false;
      if (!isClosed) {
        emit(
          SignInMethodsState(
            status: state.status,
            methods: state.methods,
            sessions: sessions,
          ),
        );
      }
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
        sessions: state.sessions,
      ),
    );
  }
}
