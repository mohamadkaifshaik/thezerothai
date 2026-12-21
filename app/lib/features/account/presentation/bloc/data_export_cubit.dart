import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pbenum.dart'
    show ExportStatus;
import '../../../auth/domain/auth_failure.dart';
import '../../data/account_repository.dart';
import 'account_cubit.dart';

enum DataExportPhase {
  /// Nothing requested yet (or the user backed out of re-authentication).
  idle,

  /// RequestAccountExport (and any re-authentication in front of it).
  requesting,

  /// Requested; polling GetAccountExport with backoff.
  waiting,

  /// READY: [DataExportState.export] carries a download URL.
  ready,

  /// The polling budget ran out: "check back later".
  checkBackLater,

  /// NOT_FOUND: unknown or expired export (plan Q6).
  expired,

  /// A call failed, or the export job failed; see [DataExportState.error]
  /// and [DataExportState.jobFailed].
  failed,
}

@immutable
class DataExportState {
  const DataExportState({
    this.phase = DataExportPhase.idle,
    this.export,
    this.error,
    this.authFailure,
    this.jobFailed = false,
    this.refreshing = false,
    this.linkRefreshed = false,
    this.unsaved = false,
  });

  final DataExportPhase phase;

  /// Never log: carries the signed download URL once READY.
  final AccountExport? export;
  final AppException? error;
  final AuthFailure? authFailure;

  /// The server reported `EXPORT_STATUS_FAILED` (no [error] in that case).
  final bool jobFailed;

  /// A stale link is being re-fetched (Download shows a spinner).
  final bool refreshing;

  /// The link was stale and has been refreshed; on web the user must tap
  /// Download again (a popup opened after an await is blocked).
  final bool linkRefreshed;
  final bool unsaved;

  DataExportState copyWith({
    DataExportPhase? phase,
    AccountExport? export,
    bool? refreshing,
    bool? linkRefreshed,
    bool? unsaved,
  }) => DataExportState(
    phase: phase ?? this.phase,
    export: export ?? this.export,
    error: error,
    authFailure: authFailure,
    jobFailed: jobFailed,
    refreshing: refreshing ?? this.refreshing,
    linkRefreshed: linkRefreshed ?? this.linkRefreshed,
    unsaved: unsaved ?? this.unsaved,
  );

  @override
  bool operator ==(Object other) =>
      other is DataExportState &&
      other.phase == phase &&
      other.export?.exportId == export?.exportId &&
      other.export?.isZip == export?.isZip &&
      other.export?.expiresAt == export?.expiresAt &&
      other.export?.downloadUrl == export?.downloadUrl &&
      other.error == error &&
      other.authFailure == authFailure &&
      other.jobFailed == jobFailed &&
      other.refreshing == refreshing &&
      other.linkRefreshed == linkRefreshed &&
      other.unsaved == unsaved;

  @override
  int get hashCode => Object.hash(
    phase,
    export?.exportId,
    export?.isZip,
    export?.expiresAt,
    export?.downloadUrl,
    error,
    authFailure,
    jobFailed,
    refreshing,
    linkRefreshed,
    unsaved,
  );

  /// Redacted: never includes the signed URL.
  @override
  String toString() =>
      'DataExportState(${phase.name}, export: ${export?.exportId}, '
      'error: ${error?.runtimeType}, jobFailed: $jobFailed)';
}

/// Request + bounded polling for "Download my data".
///
/// Budget: 1 RequestAccountExport + at most [maxPolls] GetAccountExport per
/// export (<= 11 requests) in one go, a politely bounded amount of polling.
/// A user retry ([resume]) or reopening the screen
/// starts a fresh [maxPolls] budget. Polls back off from [firstDelay] to
/// [maxDelay]. A signed URL close to [urlMaxAge] is re-fetched (1 extra call)
/// when the user taps Download. The URL is only ever held in state and handed
/// to the launcher; it is never logged.
class DataExportCubit extends Cubit<DataExportState> {
  DataExportCubit({
    required AccountCubit accountCubit,
    required AccountRepository accountRepository,
    required AppDatabase database,
    required String uid,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    DateTime Function()? clock,
    bool? tapAfterRefresh,
  }) : assert(uid != '', 'uid must not be empty'),
       _uid = uid,
       _epoch = database.sessionEpoch.value,
       _onUnexpectedError = onUnexpectedError,
       _account = accountCubit,
       _repository = accountRepository,
       _db = database,
       _clock = clock ?? DateTime.now,
       _tapAfterRefresh = tapAfterRefresh ?? kIsWeb,
       super(const DataExportState());

  static const maxPolls = 10;
  static const firstDelay = Duration(seconds: 10);
  static const maxDelay = Duration(seconds: 60);
  static const urlMaxAge = Duration(minutes: 15);

  /// A URL is treated as stale this long before it really is.
  static const staleMargin = Duration(minutes: 1);

  /// The server keeps an export for 7 days (plan Q6, `expireAt`).
  static const exportLifetime = Duration(days: 7);

  final AccountCubit _account;
  final AccountRepository _repository;
  final AppDatabase _db;
  final DateTime Function() _clock;
  final bool _tapAfterRefresh;

  final String _uid;

  /// Crashlytics non-fatal hook (never pass URLs).
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  Timer? _timer;
  final int _epoch;
  ExportJob? _job;

  ExportJob _owner(String id, int generation) =>
      (uid: _uid, epoch: _epoch, generation: generation, exportId: id);

  bool _current(int generation) =>
      _db.sessionEpoch.allows(_epoch) && _db.exportGeneration == generation;

  bool _owns(ExportJob job) =>
      !isClosed && _job == job && _current(job.generation);

  DateTime? _savedExpiresAt;
  DateTime? _requestedAt;
  bool _unsaved = false;
  bool _saving = false;

  void _show(DataExportState next) => emit(next.copyWith(unsaved: _unsaved));

  Future<void> _save(ExportJob job) async {
    _saving = true;
    try {
      await _db.saveExport(
        exportId: job.exportId,
        uid: job.uid,
        requestedAt: _requestedAt!,
        expiresAt: _savedExpiresAt!,
        epoch: job.epoch,
        generation: job.generation,
      );
      if (_job == job) _unsaved = _db.sessionOnly;
    } catch (_, stack) {
      if (_job == job && _current(job.generation)) {
        _unsaved = true;
        _onUnexpectedError?.call(StateError('Export storage failed.'), stack);
      }
    } finally {
      if (_job == job) _saving = false;
    }
  }

  Future<void> retrySaving() async {
    final job = _job;
    if (job == null || !_owns(job) || !_unsaved || _saving) return;
    await _save(job);
    if (_owns(job)) _show(state);
  }

  /// An unexpected error was already reported in this poll budget.
  bool _reported = false;
  int _polls = 0;
  DateTime? _urlFetchedAt;
  bool _busy = false;

  /// 10 s, 15 s, 22 s, 33 s, 50 s, then 60 s (x1.5 growth, capped).
  static Duration delayForPoll(int pollIndex) {
    var ms = firstDelay.inMilliseconds;
    for (var i = 0; i < pollIndex; i++) {
      ms = (ms * 1.5).round();
      if (ms >= maxDelay.inMilliseconds) return maxDelay;
    }
    return Duration(milliseconds: ms);
  }

  /// Resumes a saved, non-expired export (screen opened again): waits with
  /// a fresh poll budget, first poll right away.
  Future<void> init() async {
    if (isClosed || !_db.sessionEpoch.allows(_epoch)) return;
    final generation = _db.exportGeneration;
    final SavedAccountExport? saved;
    try {
      saved = await _db.savedExport(_uid);
    } catch (_, stack) {
      if (!isClosed && _current(generation)) {
        _onUnexpectedError?.call(StateError('Export lookup failed.'), stack);
      }
      return;
    }
    if (isClosed ||
        !_current(generation) ||
        saved == null ||
        state.phase != DataExportPhase.idle) {
      return;
    }
    final job = _owner(saved.exportId, generation);
    if (!_clock().isBefore(saved.expiresAt)) {
      try {
        await _db.clearSavedExport(job);
      } catch (_, stack) {
        if (!isClosed && _current(generation)) {
          _onUnexpectedError?.call(StateError('Export cleanup failed.'), stack);
        }
      }
      return;
    }
    _job = job;
    _savedExpiresAt = saved.expiresAt;
    _requestedAt = saved.requestedAt;
    _unsaved = _db.sessionOnly;
    _show(const DataExportState(phase: DataExportPhase.waiting));
    _polls = 0;
    _reported = false;
    _schedule(job, Duration.zero);
  }

  /// True when an export id is known, so a retry should [resume] polling
  /// rather than send a new RequestAccountExport.
  bool get canResume {
    final job = _job;
    return job != null && _owns(job);
  }

  /// Retry for a known export: a fresh poll budget, no new request.
  void resume() {
    final job = _job;
    if (job == null || !_owns(job) || _busy) return;
    _polls = 0;
    _reported = false;
    _show(
      DataExportState(phase: DataExportPhase.waiting, export: state.export),
    );
    _schedule(job, Duration.zero);
  }

  /// Requests an export (call straight from the tap handler: the account
  /// cubit may re-authenticate, and a web popup must stay in the gesture).
  Future<void> request({
    required PasswordPrompt promptPassword,
    bool zip = false,
  }) async {
    if (isClosed ||
        !_db.sessionEpoch.allows(_epoch) ||
        state.phase == DataExportPhase.requesting) {
      return;
    }
    _timer?.cancel();
    var generation = _db.advanceExportGeneration();
    _job = null;
    _unsaved = false;
    _busy = false;
    _show(const DataExportState(phase: DataExportPhase.requesting));
    final accepted = await _account.requestExport(
      promptPassword: promptPassword,
      zip: zip,
    );
    if (!_current(generation)) return;
    // Save BEFORE any isClosed check: the server has already started the
    // job, so the id must survive the screen having been closed meanwhile
    // (the SessionEpoch guard still drops it after a sign-out).
    if (accepted != null &&
        accepted.status != ExportStatus.EXPORT_STATUS_FAILED) {
      // A second screen may have resumed the previous row while the
      // request was in flight, even if the server reuses its ID.
      generation = _db.advanceExportGeneration();
      final job = _owner(accepted.exportId, generation);
      _job = job;
      _requestedAt = _clock();
      _savedExpiresAt = accepted.expiresAt ?? _requestedAt!.add(exportLifetime);
      await _save(job);
    }
    if (isClosed || !_current(generation)) return;
    // The returned export is the source of truth (it survives the account
    // cubit having been reset mid-RPC); its state only explains failures.
    if (accepted != null) {
      _polls = 0;
      _reported = false;
      _urlFetchedAt = null;
      if (accepted.status == ExportStatus.EXPORT_STATUS_FAILED) {
        _show(
          const DataExportState(phase: DataExportPhase.failed, jobFailed: true),
        );
        return;
      }
      final job = _job!;
      _show(DataExportState(phase: DataExportPhase.waiting, export: accepted));
      // A READY answer still needs a GetAccountExport for the URL.
      _schedule(
        job,
        accepted.status == ExportStatus.EXPORT_STATUS_READY
            ? Duration.zero
            : delayForPoll(0),
      );
      return;
    }
    final result = _account.state;
    if (result.status == AccountStatus.failed) {
      _show(
        DataExportState(
          phase: DataExportPhase.failed,
          error: result.error,
          authFailure: result.authFailure,
        ),
      );
    } else {
      _show(const DataExportState());
    }
  }

  void _schedule(ExportJob job, Duration delay) {
    if (!_owns(job)) return;
    _timer?.cancel();
    _timer = Timer(delay, () => _poll(job));
  }

  Future<void> _forget(ExportJob job, DataExportPhase phase) async {
    if (!_owns(job)) return;
    try {
      await _db.clearSavedExport(job);
    } catch (_, stack) {
      _onUnexpectedError?.call(StateError('Export cleanup failed.'), stack);
    }
    if (!_owns(job)) return;
    _job = null;
    _unsaved = false;
    _busy = false;
    _show(
      DataExportState(phase: phase, jobFailed: phase == DataExportPhase.failed),
    );
  }

  Future<void> _poll(ExportJob job) async {
    if (!_owns(job) || _busy) return;
    _busy = true;
    _polls++;
    Duration? minNext;
    try {
      final export = await _repository.getExport(exportId: job.exportId);
      if (!_owns(job)) return;
      if (export.exportId != job.exportId) {
        throw const UnknownApiException('Unexpected export ID');
      }
      if (export.status == ExportStatus.EXPORT_STATUS_FAILED) {
        await _forget(job, DataExportPhase.failed);
        return;
      }
      final expiry = export.expiresAt;
      // Drift stores DateTime as unix seconds.
      if (expiry != null &&
          expiry.millisecondsSinceEpoch ~/ 1000 !=
              (_savedExpiresAt?.millisecondsSinceEpoch ?? 0) ~/ 1000) {
        _savedExpiresAt = expiry;
        if (!_unsaved || _saving) {
          try {
            final updated = await _db.updateExportExpiry(job, expiry);
            if (!_owns(job)) return;
            if (!updated) _unsaved = true;
          } catch (_, stack) {
            if (!_owns(job)) return;
            _unsaved = true;
            _onUnexpectedError?.call(
              StateError('Export expiry update failed.'),
              stack,
            );
          }
          _show(state);
        }
      }
      if (export.status == ExportStatus.EXPORT_STATUS_READY) {
        // The server withholds the link unless the sign-in is recent, so a
        // READY export without a URL is ready too: the Download tap
        // re-authenticates to get it. A URL that came with the poll (inside
        // the window) is kept so that tap can open it right away.
        _urlFetchedAt = _parse(export.downloadUrl) == null ? null : _clock();
        _show(DataExportState(phase: DataExportPhase.ready, export: export));
        return;
      }
      if (state.export?.isZip != export.isZip) {
        _show(DataExportState(phase: DataExportPhase.waiting, export: export));
      }
    } on NotFoundException {
      await _forget(job, DataExportPhase.expired);
      return;
    } on AppException catch (error) {
      if (!_owns(job)) return;
      if (error is UnknownApiException && !_reported) {
        _reported = true;
        _onUnexpectedError?.call(error, StackTrace.current);
      }
      if (error is RateLimitedException && !error.isDaily) {
        // Transient limit: wait at least what the server asked for.
        minNext = error.retryAfter;
      } else if (error is! NetworkException && error is! UnknownApiException) {
        // Daily limits, quota and degraded mode will not fix themselves in
        // seconds: stop (retry via [resume] is the user's call).
        _show(DataExportState(phase: DataExportPhase.failed, error: error));
        return;
      }
    } finally {
      if (_owns(job)) _busy = false;
    }
    if (!_owns(job)) return;
    if (_polls >= maxPolls) {
      _show(
        DataExportState(
          phase: DataExportPhase.checkBackLater,
          export: state.export,
        ),
      );
      return;
    }
    var next = delayForPoll(_polls);
    if (minNext != null && minNext > next) next = minNext;
    _schedule(job, next);
  }

  bool _stale(AccountExport export) {
    final fetchedAt = _urlFetchedAt;
    final expiresAt = export.downloadUrlExpiresAt;
    final now = _clock();
    return fetchedAt == null ||
        now.difference(fetchedAt) >= urlMaxAge - staleMargin ||
        (expiresAt != null && !now.isBefore(expiresAt.subtract(staleMargin)));
  }

  /// Returns the URL to open right now, or null (nothing to open: not
  /// ready, a refresh is running, the export expired, the re-authentication
  /// was cancelled or failed, or the link was just refreshed and the user
  /// must tap again on web; state says which).
  ///
  /// A fresh link already in state opens with no prompt. Otherwise the user
  /// re-authenticates UP FRONT (the server only hands out the link to a
  /// recent sign-in) and then the link is fetched. Call straight from the tap
  /// handler: no `await` runs before the re-authentication starts, so a web
  /// popup stays inside the user gesture.
  Future<Uri?> downloadUrl({required PasswordPrompt promptPassword}) async {
    final current = state.export;
    final job = _job;
    if (job == null ||
        !_owns(job) ||
        state.phase != DataExportPhase.ready ||
        current == null ||
        state.refreshing) {
      return null;
    }
    if (!_stale(current)) {
      final cached = _parse(current.downloadUrl);
      if (cached != null) return cached;
    }
    _show(state.copyWith(refreshing: true, linkRefreshed: false));
    final reauthed = await _account.reauthenticate(
      promptPassword: promptPassword,
    );
    if (!_owns(job)) return null;
    if (!reauthed) {
      final result = _account.state;
      if (result.status == AccountStatus.failed) {
        _show(
          DataExportState(
            phase: DataExportPhase.failed,
            export: current,
            error: result.error,
            authFailure: result.authFailure,
          ),
        );
      } else {
        // Cancelled (or a double tap): the export is still ready.
        _show(DataExportState(phase: DataExportPhase.ready, export: current));
      }
      return null;
    }
    try {
      final fresh = await _repository.getExport(exportId: current.exportId);
      if (!_owns(job)) return null;
      if (fresh.exportId != job.exportId) {
        throw const UnknownApiException('Unexpected export ID');
      }
      final url = _parse(fresh.downloadUrl);
      if (fresh.status != ExportStatus.EXPORT_STATUS_READY || url == null) {
        // m5: nothing to open yet; go back to polling.
        _show(DataExportState(phase: DataExportPhase.waiting, export: current));
        resume();
        return null;
      }
      _urlFetchedAt = _clock();
      _show(
        DataExportState(
          phase: DataExportPhase.ready,
          export: fresh,
          linkRefreshed: _tapAfterRefresh,
        ),
      );
      return _tapAfterRefresh ? null : url;
    } on NotFoundException {
      await _forget(job, DataExportPhase.expired);
    } on AppException catch (error) {
      if (_owns(job)) {
        _show(
          DataExportState(
            phase: DataExportPhase.failed,
            export: current,
            error: error,
          ),
        );
      }
    }
    return null;
  }

  Uri? _parse(String? url) =>
      url == null || url.isEmpty ? null : Uri.tryParse(url);

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
