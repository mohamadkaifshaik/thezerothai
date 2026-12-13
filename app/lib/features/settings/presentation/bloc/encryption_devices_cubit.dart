import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../auth/data/auth_repository.dart' show SignInProbe;
import '../../../messages/domain/e2ee/pipeline/encrypted_messaging.dart';

enum EncryptionDevicesStatus { loading, ready, failed }

/// What [EncryptionDevicesCubit.remove] did: the directory removal answered, it failed, or nothing was attempted
/// (the cubit is closed or another removal is running).
///
/// With a re-sign-in asked for (`confirmItsYou`, every REMOTE removal; lane D
/// PR 4 ruling 3): [cancelled] when the user did not confirm it was them
/// (nothing was sent), [needsReauth] when the removal answered
/// REAUTH_REQUIRED (the call missed the recent-sign-in window; the removal
/// waits, parked, for the user to confirm again).
enum RemoveOutcome { removed, failed, notAttempted, cancelled, needsReauth }

/// The device list of Settings > Encrypted messages. A plain class on purpose: it holds device refs, so it has no
/// `toString` (R14), no `==` and no generated code.
@immutable
class EncryptionDevicesState {
  const EncryptionDevicesState({
    this.status = EncryptionDevicesStatus.loading,
    this.list,
    this.removing,
    this.removalsPending = 0,
    this.error,
    this.confirming = false,
    this.approving,
  });

  final EncryptionDevicesStatus status;
  final OwnDeviceList? list;

  /// The ref being removed.
  final String? removing;

  /// A removal's "Confirm it's you" is open (fix round ruling 5, N7): no
  /// removal can start, so the screen disables every Remove.
  final bool confirming;

  /// The ref being approved (the new-device hold): no removal or second
  /// approval starts meanwhile.
  final String? approving;
  final int removalsPending;
  final AppException? error;
}

/// Loads the own-device list and removes a device. Makes no call until [load]; the screen creates it only while the
/// vault on this device is ready. Nothing caught here is forwarded: an error that is not an [AppException] is reported
/// as a fixed `StateError('<step>')` (a removal's `ArgumentError` carries the ref).
class EncryptionDevicesCubit extends Cubit<EncryptionDevicesState> {
  EncryptionDevicesCubit({
    required EncryptedMessaging messaging,
    this.onUnexpectedError,
    Future<SignInProbe> Function()? checkSignIn,
  }) : _checkSignIn = checkSignIn,
       _messaging = messaging,
       super(
         EncryptionDevicesState(
           removalsPending: messaging.removalsPending.value,
         ),
       ) {
    messaging.removalsPending.addListener(_pendingChanged);
  }

  final EncryptedMessaging _messaging;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  /// Fix round 2, F1: `AuthRepository.checkOwnRemoval` for the signed-in uid
  /// (the auth bloc records the remover's reason, then probes with one
  /// forced refresh that never signs out). Null (tests of other things):
  /// nothing is probed and a true answer counts as this sign-in ended.
  final Future<SignInProbe> Function()? _checkSignIn;

  /// The answer of the check after a run with [sessionsEnded], or null when
  /// no check ran (no [_checkSignIn], or the run stopped before its end, as
  /// at a second "Confirm it's you"). Cleared when a new user action starts.
  SignInProbe? get probed => _probed;
  SignInProbe? _probed;

  /// After a run with [sessionsEnded], whether THIS device's sign-in ended
  /// too: true unless a check actually ran and found it alive (fix round 2,
  /// F2: a true answer is never treated as alive without a probe). The
  /// screen signs out only when it is true.
  bool get thisSignInEnded => _sessionsEnded && _probed != SignInProbe.alive;

  /// Checks once when [sessionsEnded] (fix round 1, R2), while the row still
  /// shows its spinner (the existing busy state).
  Future<void> _probeIfEnded() async {
    if (!_sessionsEnded) return;
    final check = _checkSignIn;
    if (check == null) return;
    try {
      _probed = await check();
    } catch (_) {
      _probed = SignInProbe.unknown;
    }
  }

  /// Starts a user action's bookkeeping. [continued] (fix round 2, F2): the
  /// second "Confirm it's you" of the same action keeps what the first run
  /// learned (a true answer before a REAUTH_REQUIRED stays known).
  void _startRun({required bool continued}) {
    if (continued) return;
    _otherSessionsEnded = null;
    _sessionsEnded = false;
    _probed = null;
    _removedCount = 0;
  }

  /// A re-sign-in for a removal is open: no second removal starts.
  bool _confirming = false;

  /// Sets [_confirming] and shows it ([EncryptionDevicesState.confirming]).
  void _setConfirming(bool value) {
    _confirming = value;
    if (isClosed) return;
    final s = state;
    emit(
      EncryptionDevicesState(
        status: s.status,
        list: s.list,
        removing: s.removing,
        removalsPending: s.removalsPending,
        error: s.error,
        confirming: value,
      ),
    );
  }

  void _pendingChanged() {
    if (isClosed) return;
    final s = state;
    emit(
      EncryptionDevicesState(
        status: s.status,
        list: s.list,
        removing: s.removing,
        removalsPending: _messaging.removalsPending.value,
        error: s.error,
        confirming: _confirming,
      ),
    );
  }

  void _report(String step, StackTrace stack) =>
      onUnexpectedError?.call(StateError(step), stack);

  Future<void> load() async {
    if (isClosed) return;
    final before = state;
    emit(
      EncryptionDevicesState(
        status: EncryptionDevicesStatus.loading,
        list: before.list,
        removing: before.removing,
        removalsPending: before.removalsPending,
        confirming: _confirming,
      ),
    );
    try {
      final list = await _messaging.ownDevices();
      if (isClosed) return;
      emit(
        EncryptionDevicesState(
          status: EncryptionDevicesStatus.ready,
          list: list,
          removing: state.removing,
          removalsPending: state.removalsPending,
          confirming: _confirming,
        ),
      );
    } catch (e, stack) {
      if (isClosed) return;
      if (e is! AppException) _report('ownDevices', stack);
      emit(
        EncryptionDevicesState(
          status: EncryptionDevicesStatus.failed,
          removing: state.removing,
          removalsPending: state.removalsPending,
          error: e is AppException ? e : null,
          confirming: _confirming,
        ),
      );
    }
  }

  /// [RemoveOutcome.removed] when the directory removal answered (whatever the reload or the device setup does
  /// after it); [RemoveOutcome.failed] when it did not (the list stays and [EncryptionDevicesState.error] carries
  /// the typed error); [RemoveOutcome.notAttempted] when the cubit is closed or another removal is running.
  ///
  /// [retrySetup] (the screen sets it only at the 5-device limit) asks the port to register this device again after
  /// the removal. Order: [confirmItsYou] (required), remove, retry (when asked), reload.
  ///
  /// [confirmItsYou] (the screen passes it on every Remove tap; lane D PR 4, ruling 3 and fix round ruling 1) is the
  /// re-sign-in. It runs FIRST, before anything is sent or queued and before the row shows its spinner, so the
  /// REMOTE call that follows at once is inside the server's recent-sign-in window (`ACCOUNT_DELETE_REAUTH_MAX_AGE`).
  /// While it runs, [EncryptionDevicesState.confirming] is true. False or a throw: [RemoveOutcome.cancelled], nothing
  /// sent. A REAUTH_REQUIRED answer anyway: [RemoveOutcome.needsReauth], the list kept and no error (the
  /// queue parked the removal; calling this again for the same ref sends it at once).
  Future<RemoveOutcome> remove(
    String ref, {
    bool retrySetup = false,
    required Future<bool> Function() confirmItsYou,
    bool continued = false,
  }) async {
    if (isClosed ||
        state.removing != null ||
        state.approving != null ||
        _confirming) {
      return RemoveOutcome.notAttempted;
    }
    _startRun(continued: continued);
    if (!await _confirm(confirmItsYou)) return RemoveOutcome.cancelled;
    if (isClosed || state.removing != null) return RemoveOutcome.notAttempted;
    final before = state;
    emit(
      EncryptionDevicesState(
        status: before.status,
        list: before.list,
        removing: ref,
        removalsPending: before.removalsPending,
      ),
    );
    try {
      final removal = await _messaging.removeDevice(ref);
      _otherSessionsEnded = removal.otherSessionsEnded;
      _sessionsEnded = _sessionsEnded || removal.otherSessionsEnded == true;
      _removedCount = 1;
    } on ReauthRequiredException {
      // The call missed the window: the queue parked the removal (never
      // dropped). The screen asks the user to confirm again and calls this
      // again for the same ref, which sends it at once.
      _restore(before);
      return RemoveOutcome.needsReauth;
    } catch (e, stack) {
      if (e is! AppException) _report('removeDevice', stack);
      if (!isClosed) {
        emit(
          EncryptionDevicesState(
            status: before.status,
            list: before.list,
            removalsPending: state.removalsPending,
            error: e is AppException ? e : null,
          ),
        );
      }
      return RemoveOutcome.failed;
    }
    // The 5-device latch: registering again is only a request, never part of the removal's answer.
    if (retrySetup) {
      try {
        await _messaging.retryDeviceSetup();
      } catch (_, stack) {
        _report('retryDeviceSetup', stack);
      }
    }
    await _probeIfEnded();
    await _reloadAfterRemoval(before.list);
    return RemoveOutcome.removed;
  }

  /// The new-device hold (audit P1-14): this device approves the held [ref],
  /// then the list is read again. True when the approval answered (a device
  /// no longer held counts); false when it failed ([EncryptionDevicesState]
  /// keeps the list and carries the typed error) or was not attempted (closed,
  /// or a removal, an approval or a "Confirm it's you" is running).
  Future<bool> approve(String ref) async {
    if (isClosed ||
        state.removing != null ||
        state.approving != null ||
        _confirming) {
      return false;
    }
    final before = state;
    emit(
      EncryptionDevicesState(
        status: before.status,
        list: before.list,
        removalsPending: before.removalsPending,
        approving: ref,
      ),
    );
    try {
      await _messaging.approveDevice(ref);
    } catch (e, stack) {
      if (e is! AppException) _report('approveDevice', stack);
      if (!isClosed) {
        emit(
          EncryptionDevicesState(
            status: before.status,
            list: before.list,
            removalsPending: state.removalsPending,
            error: e is AppException ? e : null,
          ),
        );
      }
      return false;
    }
    await _reloadAfterRemoval(before.list);
    return true;
  }

  /// The list again after a removal answered; a failed read keeps [previous].
  Future<void> _reloadAfterRemoval(OwnDeviceList? previous) async {
    OwnDeviceList? list = previous;
    try {
      list = await _messaging.ownDevices();
    } catch (e, stack) {
      if (e is! AppException) _report('ownDevicesAfterRemove', stack);
    }
    if (!isClosed) {
      emit(
        EncryptionDevicesState(
          status: EncryptionDevicesStatus.ready,
          list: list,
          removalsPending: state.removalsPending,
        ),
      );
    }
  }

  /// The server's `other_sessions_ended` of the last removal that answered:
  /// null when it did not say (and after any removal that did not answer).
  /// The screen uses it only with `device_sign_out` on.
  bool? get otherSessionsEnded => _otherSessionsEnded;
  bool? _otherSessionsEnded;

  /// True when ANY removal of the last run answered `other_sessions_ended`
  /// true, even one followed by a failure ([resumeParked]); false after
  /// every new run starts. H1 then revoked every sign-in of the account,
  /// this device's included, so the screen signs this device out
  /// (controller ruling 2026-11-27, option b). Unlike [otherSessionsEnded]
  /// it is not a per-device summary: one cut ends every session.
  bool get sessionsEnded => _sessionsEnded;
  bool _sessionsEnded = false;

  /// How many removals the last run finished (1 for [remove]). With more
  /// than one, [otherSessionsEnded] is a summary, so the screen makes no
  /// per-device claim.
  int get removedCount => _removedCount;
  int _removedCount = 0;

  /// Runs [confirmItsYou] with [EncryptionDevicesState.confirming] set. A
  /// throw is a cancel, reported as a fixed step.
  Future<bool> _confirm(Future<bool> Function() confirmItsYou) async {
    var confirmed = false;
    _setConfirming(true);
    try {
      confirmed = await confirmItsYou();
    } catch (_, stack) {
      _report('confirmItsYou', stack);
    } finally {
      _setConfirming(false);
    }
    return confirmed;
  }

  /// Sends the removals that REAUTH_REQUIRED parked ([EncryptedMessaging
  /// .parkedRemovals]) once the user confirmed it is them. [confirmItsYou] is
  /// required and runs first, once, before any `removeDevice` call (review
  /// gate G2: a parked removal is never sent without a fresh re-sign-in);
  /// false or a throw is [RemoveOutcome.cancelled] and nothing is sent. Each
  /// parked ref is then sent in turn; a REAUTH_REQUIRED answer stops with
  /// [RemoveOutcome.needsReauth] (the rest stay parked), another failure with
  /// [RemoveOutcome.failed] and the typed error. [otherSessionsEnded] is true
  /// only when every answer said true, false when any said false, else null.
  /// Refs are opaque: never shown or logged.
  Future<RemoveOutcome> resumeParked({
    required Future<bool> Function() confirmItsYou,
    bool continued = false,
  }) async {
    if (isClosed || state.removing != null || _confirming) {
      return RemoveOutcome.notAttempted;
    }
    final asked = List<String>.of(_messaging.parkedRemovals.value);
    if (asked.isEmpty) return RemoveOutcome.notAttempted;
    _startRun(continued: continued);
    if (!await _confirm(confirmItsYou)) return RemoveOutcome.cancelled;
    if (isClosed || state.removing != null) return RemoveOutcome.notAttempted;
    // Only what the user was asked about AND is still parked now: a removal
    // that left the list while the dialog was open (dropped, or sent by
    // another path) is not sent, and one parked meanwhile was never confirmed.
    final parkedNow = _messaging.parkedRemovals.value;
    final refs = [
      for (final r in asked)
        if (parkedNow.contains(r)) r,
    ];
    if (refs.isEmpty) return RemoveOutcome.notAttempted;
    final before = state;
    final answers = <bool?>[];
    for (final ref in refs) {
      if (isClosed) return RemoveOutcome.notAttempted;
      emit(
        EncryptionDevicesState(
          status: before.status,
          list: before.list,
          removing: ref,
          removalsPending: state.removalsPending,
        ),
      );
      try {
        final ended = (await _messaging.removeDevice(ref)).otherSessionsEnded;
        answers.add(ended);
        if (ended == true) _sessionsEnded = true;
      } on ReauthRequiredException {
        _restore(before);
        return RemoveOutcome.needsReauth;
      } catch (e, stack) {
        if (e is! AppException) _report('resumeRemoval', stack);
        // Earlier removals answered: the list must not keep those devices.
        await _probeIfEnded();
        if (answers.isNotEmpty) await _reloadAfterRemoval(before.list);
        if (!isClosed) {
          emit(
            EncryptionDevicesState(
              status: state.status,
              list: state.list ?? before.list,
              removalsPending: state.removalsPending,
              error: e is AppException ? e : null,
            ),
          );
        }
        return RemoveOutcome.failed;
      }
    }
    _removedCount = answers.length;
    _otherSessionsEnded = answers.contains(false)
        ? false
        : answers.every((a) => a == true)
        ? true
        : null;
    await _probeIfEnded();
    await _reloadAfterRemoval(before.list);
    return RemoveOutcome.removed;
  }

  /// The user gives up every parked removal ("Don't remove"): each is dropped
  /// with no call to the server, so the device stays. A refusal (a ref that
  /// is no longer parked, or one in flight) is reported as a fixed step.
  Future<void> dropParked() async {
    for (final ref in List<String>.of(_messaging.parkedRemovals.value)) {
      try {
        await _messaging.dropRemoval(ref);
      } catch (_, stack) {
        _report('dropRemoval', stack);
      }
    }
  }

  /// Back to [before]'s list and status, with nothing being removed and no
  /// error (the pending count stays live).
  void _restore(EncryptionDevicesState before) {
    if (isClosed) return;
    emit(
      EncryptionDevicesState(
        status: before.status,
        list: before.list,
        removalsPending: state.removalsPending,
      ),
    );
  }

  @override
  Future<void> close() {
    _messaging.removalsPending.removeListener(_pendingChanged);
    return super.close();
  }
}
