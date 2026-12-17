import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../data/notifications_repository.dart';
import '../../domain/notification_prefs.dart';

part 'notification_prefs_cubit.freezed.dart';

enum NotificationPrefsStatus {
  /// `GetNotificationPrefs` is running (a placeholder of the same shape).
  loading,

  /// [NotificationPrefsState.prefs] holds the server's values.
  ready,

  /// The load failed: the error view with Retry, no switches.
  failed,

  /// The server (or the flag set) says the preferences are off for the
  /// caller: a "not available" line, no switches.
  unavailable,
}

/// State of Settings > Notifications.
///
/// [prefs] is always the server's answer; the switches show it. While a save
/// runs, [saving] is the group being changed and every switch is disabled
/// (a full-replace save must start from the server's values, so changes go
/// one at a time). [error] is the last save failure, [serial] makes each one
/// a new snackbar event; [loadError] explains [NotificationPrefsStatus.failed].
@freezed
abstract class NotificationPrefsState with _$NotificationPrefsState {
  const NotificationPrefsState._();

  const factory NotificationPrefsState({
    @Default(NotificationPrefsStatus.loading) NotificationPrefsStatus status,
    NotificationPushPrefs? prefs,
    NotificationPrefsGroup? saving,

    /// Quiet hours or the pause is being saved.
    @Default(false) bool savingSchedule,
    AppException? loadError,
    AppException? error,
    @Default(0) int serial,
  }) = _NotificationPrefsState;

  /// A save is running: every control is disabled until it answers.
  bool get busy => saving != null || savingSchedule;
}

/// Loads and saves the caller's push preferences (F6).
///
/// - [load] sends one `GetNotificationPrefs`; no switch can be used before it
///   answered, so a save never starts from defaults.
/// - [setGroup] sends `UpdateNotificationPrefs` with every group: the
///   server's last values with one group changed. One `idempotency_key` per
///   target value set, reused on a retry of the same change and dropped once
///   it succeeded.
/// - A FEATURE_DISABLED answer makes the page "not available" and calls
///   [onFeatureDisabled] (the screen refreshes the flag set).
/// - Bound to one account ([uid], security review M1): while [currentUid]
///   names another account no save is sent and no answer is taken, so one
///   account's values can never be shown to, or saved for, another. The
///   screen also keys the cubit by uid, so a switch builds a fresh one.
class NotificationPrefsCubit extends Cubit<NotificationPrefsState> {
  NotificationPrefsCubit({
    required NotificationsRepository repository,
    required String uid,
    String? Function()? currentUid,
    void Function()? onFeatureDisabled,
    Uuid? uuid,
  }) : _repository = repository,
       _uid = uid,
       _currentUid = currentUid,
       _onFeatureDisabled = onFeatureDisabled,
       _uuid = uuid ?? const Uuid(),
       super(const NotificationPrefsState());

  final NotificationsRepository _repository;
  final String _uid;
  final String? Function()? _currentUid;

  /// The session still belongs to [_uid] (and this cubit is open).
  bool get _mine => !isClosed && (_currentUid == null || _currentUid() == _uid);
  final void Function()? _onFeatureDisabled;
  final Uuid _uuid;
  final Map<NotificationPushPrefs, String> _keys = {};
  bool _loading = false;

  Future<void> load() async {
    if (_loading || state.busy || !_mine) return;
    _loading = true;
    emit(
      state.copyWith(status: NotificationPrefsStatus.loading, loadError: null),
    );
    try {
      final prefs = await _repository.getPushPrefs();
      if (!_mine) return;
      emit(state.copyWith(status: NotificationPrefsStatus.ready, prefs: prefs));
    } on FeatureDisabledException {
      if (isClosed) return;
      emit(state.copyWith(status: NotificationPrefsStatus.unavailable));
      _onFeatureDisabled?.call();
    } on AppException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: NotificationPrefsStatus.failed,
          loadError: error,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: NotificationPrefsStatus.failed,
          loadError: const UnknownApiException('Something went wrong.'),
        ),
      );
    } finally {
      _loading = false;
    }
  }

  /// Turns push for [group] on or off.
  Future<void> setGroup(
    NotificationPrefsGroup group, {
    required bool on,
  }) async {
    final current = _editable;
    if (current == null || current.isOn(group) == on) return;
    await _save(current.withGroup(group, on), group: group);
  }

  /// Sets the quiet hours (null turns them off).
  Future<void> setQuietHours(QuietHours? quiet) async {
    final current = _editable;
    if (current == null || current.quietHours == quiet) return;
    await _save(current.withQuietHours(quiet));
  }

  /// Pauses push for [duration] from [now] (null resumes). Capped at the
  /// server's limit, [kMaxNotificationPause].
  Future<void> setPause(Duration? duration, {DateTime? now}) async {
    final current = _editable;
    if (current == null) return;
    if (duration == null) {
      if (current.pausedUntil == null) return;
      await _save(current.withPausedUntil(null));
      return;
    }
    final capped = duration > kMaxNotificationPause
        ? kMaxNotificationPause
        : duration;
    await _save(current.withPausedUntil((now ?? DateTime.now()).add(capped)));
  }

  /// The loaded values when a change may start now, else null.
  NotificationPushPrefs? get _editable {
    final current = state.prefs;
    if (!_mine ||
        state.status != NotificationPrefsStatus.ready ||
        current == null ||
        state.busy) {
      return null;
    }
    return current;
  }

  Future<void> _save(
    NotificationPushPrefs target, {
    NotificationPrefsGroup? group,
  }) async {
    final key = _keys[target] ??= _uuid.v4();
    emit(state.copyWith(saving: group, savingSchedule: group == null));
    try {
      final saved = await _repository.updatePushPrefs(
        idempotencyKey: key,
        prefs: target,
      );
      _keys.remove(target);
      if (!_mine) return;
      emit(state.copyWith(prefs: saved, saving: null, savingSchedule: false));
    } on FeatureDisabledException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: NotificationPrefsStatus.unavailable,
          saving: null,
          savingSchedule: false,
          error: error,
          serial: state.serial + 1,
        ),
      );
      _onFeatureDisabled?.call();
    } on AppException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          saving: null,
          savingSchedule: false,
          error: error,
          serial: state.serial + 1,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          saving: null,
          savingSchedule: false,
          error: const UnknownApiException('Something went wrong.'),
          serial: state.serial + 1,
        ),
      );
    }
  }
}
