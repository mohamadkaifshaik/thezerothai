import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../data/moderation_admin_repository.dart';
import '../../domain/case_decision.dart';
import '../../domain/community_rules.dart';

/// The caller's staff role: null until read, `STAFF_ROLE_UNSPECIFIED` after
/// a failed read (shown as "couldn't check", never as staff).
class StaffRoleCubit extends Cubit<pb.StaffRole?> {
  StaffRoleCubit({
    required ModerationAdminRepository repository,
    required this.uid,
  }) : _repository = repository,
       super(null);

  final ModerationAdminRepository _repository;
  final String uid;

  /// Whether [role] may open the console.
  static bool isStaff(pb.StaffRole? role) =>
      role == pb.StaffRole.STAFF_ROLE_PLATFORM_MODERATOR ||
      role == pb.StaffRole.STAFF_ROLE_ADMIN;

  Future<void> load({bool refresh = false}) async {
    try {
      final role = await _repository.staffRole(uid, refresh: refresh);
      if (!isClosed) emit(role);
    } on AppException {
      // A display hint only: no row, nothing shown. The next open retries.
      if (!isClosed) emit(pb.StaffRole.STAFF_ROLE_UNSPECIFIED);
    }
  }
}

/// The queue's filters. [state] is required by the server; the others narrow.
@immutable
class CaseFilter {
  const CaseFilter({
    this.state = pb.CaseState.CASE_STATE_PENDING,
    this.targetType,
    this.severity,
  });

  final pb.CaseState state;
  final pb.ReportTargetType? targetType;
  final pb.CaseSeverity? severity;

  CaseFilter copyWith({
    pb.CaseState? state,
    pb.ReportTargetType? Function()? targetType,
    pb.CaseSeverity? Function()? severity,
  }) => CaseFilter(
    state: state ?? this.state,
    targetType: targetType == null ? this.targetType : targetType(),
    severity: severity == null ? this.severity : severity(),
  );

  @override
  bool operator ==(Object other) =>
      other is CaseFilter &&
      other.state == state &&
      other.targetType == targetType &&
      other.severity == severity;

  @override
  int get hashCode => Object.hash(state, targetType, severity);
}

/// One paged list's state.
@immutable
class PagedState<T> {
  const PagedState({
    this.items = const [],
    this.nextPageToken = '',
    this.loading = true,
    this.loadingMore = false,
    this.error,
  });

  final List<T> items;
  final String nextPageToken;
  final bool loading;
  final bool loadingMore;
  final AppException? error;

  bool get hasMore => nextPageToken.isNotEmpty;
}

@immutable
class CaseQueueState extends PagedState<pb.ModerationCase> {
  const CaseQueueState({
    this.filter = const CaseFilter(),
    super.items,
    super.nextPageToken,
    super.loading,
    super.loadingMore,
    super.error,
  });

  final CaseFilter filter;
}

/// The case queue, in the server's order (highest priority, then oldest).
/// A filter change discards the pages of the old filter; a page that arrives
/// for a filter no longer selected is dropped.
class CaseQueueCubit extends Cubit<CaseQueueState> {
  CaseQueueCubit({required ModerationAdminRepository repository})
    : _repository = repository,
      super(const CaseQueueState());

  final ModerationAdminRepository _repository;
  int _generation = 0;

  Future<void> load([CaseFilter? filter]) async {
    final f = filter ?? state.filter;
    final generation = ++_generation;
    emit(CaseQueueState(filter: f));
    try {
      final page = await _repository.listCases(
        state: f.state,
        targetType: f.targetType,
        severity: f.severity,
      );
      if (isClosed || generation != _generation) return;
      emit(
        CaseQueueState(
          filter: f,
          items: page.items,
          nextPageToken: page.nextPageToken,
          loading: false,
        ),
      );
    } on AppException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(CaseQueueState(filter: f, loading: false, error: error));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    final generation = _generation;
    final s = state;
    emit(_copy(s, loadingMore: true));
    try {
      final page = await _repository.listCases(
        state: s.filter.state,
        targetType: s.filter.targetType,
        severity: s.filter.severity,
        pageToken: s.nextPageToken,
      );
      if (isClosed || generation != _generation) return;
      final seen = {for (final c in s.items) c.caseId};
      emit(
        CaseQueueState(
          filter: s.filter,
          items: [
            ...s.items,
            for (final c in page.items)
              if (!seen.contains(c.caseId)) c,
          ],
          nextPageToken: page.nextPageToken,
          loading: false,
        ),
      );
    } on AppException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(_copy(s, error: error));
    }
  }

  /// A case changed in the detail view: it replaces its row while it still
  /// matches the selected state (an open one also while somebody reviews it),
  /// and leaves the list otherwise.
  void caseChanged(pb.ModerationCase c) {
    final keep =
        c.state == state.filter.state ||
        (state.filter.state == pb.CaseState.CASE_STATE_PENDING &&
            c.state == pb.CaseState.CASE_STATE_IN_REVIEW);
    emit(
      _copy(
        state,
        items: [
          for (final item in state.items)
            if (item.caseId != c.caseId) item else if (keep) c,
        ],
      ),
    );
  }

  static CaseQueueState _copy(
    CaseQueueState s, {
    List<pb.ModerationCase>? items,
    bool loadingMore = false,
    AppException? error,
  }) => CaseQueueState(
    filter: s.filter,
    items: items ?? s.items,
    nextPageToken: s.nextPageToken,
    loading: false,
    loadingMore: loadingMore,
    error: error,
  );
}

/// Asks who is there; false when they did not say.
typedef ConfirmStaff = Future<bool> Function({bool again});

/// Runs a decision. The server takes one only from a recent sign-in: on
/// REAUTH_REQUIRED [confirm] asks, and the same [call] runs once more.
Future<void> _confirmed(
  Future<void> Function() call,
  ConfirmStaff? confirm,
) async {
  try {
    await call();
  } on ReauthRequiredException {
    if (confirm == null || !await confirm()) rethrow;
    await call();
  }
}

/// What a moderator just did, for the detail view's snackbar.
enum CaseNotice {
  claimed,
  released,
  decided,

  /// The account was acted on but the case is still open: apply it again.
  halfDecided,
}

@immutable
class CaseDetailState {
  const CaseDetailState({
    this.detail,
    this.loading = true,
    this.busy = false,
    this.error,
    this.notice,
  });

  final pb.GetCaseResponse? detail;
  final bool loading;

  /// A write is in flight: every action is disabled.
  final bool busy;

  /// The last failed read or write. A [ModerationConflictException] has
  /// already triggered a reload.
  final AppException? error;
  final CaseNotice? notice;

  pb.ModerationCase? get moderationCase => detail?.case_1;
}

/// One case: read, claim, release and decide. Every write sends
/// the version last read; a conflict reloads the case so the moderator sees
/// what changed before trying again. Idempotency keys are one per intent
/// (the same action with the same fields reuses its key on retry).
class CaseDetailCubit extends Cubit<CaseDetailState> {
  CaseDetailCubit({
    required ModerationAdminRepository repository,
    required this.caseId,
    this.onCaseChanged,
    this.confirmStaff,
    Uuid? uuid,
  }) : _repository = repository,
       _uuid = uuid ?? const Uuid(),
       super(const CaseDetailState());

  final ModerationAdminRepository _repository;
  final String caseId;
  final void Function(pb.ModerationCase c)? onCaseChanged;
  final ConfirmStaff? confirmStaff;
  final Uuid _uuid;
  final Map<String, String> _keys = {};

  String _key(String intent) => _keys[intent] ??= _uuid.v4();

  Future<void> load({AppException? keepError, CaseNotice? notice}) async {
    emit(
      CaseDetailState(detail: state.detail, loading: true, error: keepError),
    );
    try {
      final detail = await _repository.getCase(caseId);
      if (isClosed) return;
      emit(
        CaseDetailState(
          detail: detail,
          loading: false,
          error: keepError,
          notice: notice,
        ),
      );
      onCaseChanged?.call(detail.case_1);
    } on AppException catch (error) {
      if (isClosed) return;
      emit(
        CaseDetailState(
          detail: state.detail,
          loading: false,
          error: keepError ?? error,
        ),
      );
    }
  }

  Future<void> _write(
    Future<void> Function(pb.ModerationCase c) call,
    CaseNotice notice, {
    CaseNotice? Function()? onError,
  }) async {
    final c = state.moderationCase;
    if (c == null || state.busy) return;
    emit(CaseDetailState(detail: state.detail, loading: false, busy: true));
    try {
      await call(c);
      if (isClosed) return;
      final detail = await _repository.getCase(caseId);
      if (isClosed) return;
      emit(CaseDetailState(detail: detail, loading: false, notice: notice));
      onCaseChanged?.call(detail.case_1);
    } on ModerationConflictException catch (error) {
      if (isClosed) return;
      await load(keepError: error, notice: onError?.call());
    } on AppException catch (error) {
      if (isClosed) return;
      emit(
        CaseDetailState(
          detail: state.detail,
          loading: false,
          error: error,
          notice: onError?.call(),
        ),
      );
    }
  }

  Future<void> claim() => _write(_repository.claim, CaseNotice.claimed);

  Future<void> release() => _write(_repository.release, CaseNotice.released);

  /// Settles the case: first what happens to the account ([message] is what
  /// the person reads, [note] stays with the moderators), then the content and
  /// the reports. Trying the same decision again after a failure repeats
  /// neither step.
  Future<void> decide(
    CaseDecision decision, {
    required String ruleCode,
    required String note,
    required String message,
  }) {
    var enforced = false;
    return _write(
      (c) => _confirmed(() async {
        final rule = decision.breaksNoRule ? kNoRuleBroken : ruleCode;
        final what =
            '${decision.action.value}|${decision.kind?.value}|${decision.days}'
            '|$rule|$note|$message';
        if (decision.kind case final kind?) {
          await _repository.enforce(
            c.caseId,
            kind: kind,
            durationDays: decision.days,
            ruleCode: rule,
            note: note,
            message: message,
            idempotencyKey: _key('enforce|$what'),
          );
          enforced = true;
        }
        await _repository.resolve(
          c,
          action: decision.action,
          ruleCode: rule,
          note: note,
          idempotencyKey: _key('resolve|$what'),
        );
      }, confirmStaff),
      CaseNotice.decided,
      onError: () => enforced ? CaseNotice.halfDecided : null,
    );
  }
}

@immutable
class AppealQueueState extends PagedState<pb.StaffEnforcement> {
  const AppealQueueState({
    super.items,
    super.nextPageToken,
    super.loading,
    super.loadingMore,
    super.error,
    this.busyId,
  });

  /// The appeal being decided now.
  final String? busyId;
}

/// Pending appeals, oldest first. A decided appeal leaves the list.
class AppealQueueCubit extends Cubit<AppealQueueState> {
  AppealQueueCubit({
    required ModerationAdminRepository repository,
    this.confirmStaff,
  }) : _repository = repository,
       super(const AppealQueueState());

  final ModerationAdminRepository _repository;
  final ConfirmStaff? confirmStaff;

  Future<void> load() async {
    emit(const AppealQueueState());
    try {
      final page = await _repository.listAppeals();
      if (isClosed) return;
      emit(
        AppealQueueState(
          items: page.items,
          nextPageToken: page.nextPageToken,
          loading: false,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      emit(AppealQueueState(loading: false, error: error));
    }
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore) return;
    emit(_copy(s, loadingMore: true));
    try {
      final page = await _repository.listAppeals(pageToken: s.nextPageToken);
      if (isClosed) return;
      final seen = {for (final a in s.items) a.enforcement.enforcementId};
      emit(
        AppealQueueState(
          items: [
            ...s.items,
            for (final a in page.items)
              if (!seen.contains(a.enforcement.enforcementId)) a,
          ],
          nextPageToken: page.nextPageToken,
          loading: false,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      emit(_copy(s, error: error));
    }
  }

  /// Decides one appeal. Answers true when it was decided (or already was,
  /// the same way); the row leaves the list either way except on a failure.
  Future<bool> decide(
    String enforcementId,
    pb.AppealDecision decision,
    String note,
  ) async {
    if (state.busyId != null) return false;
    emit(_copy(state, busyId: enforcementId));
    try {
      await _confirmed(
        () => _repository.resolveAppeal(
          enforcementId,
          decision: decision,
          note: note,
        ),
        confirmStaff,
      );
      if (isClosed) return true;
      emit(
        _copy(
          state,
          items: [
            for (final a in state.items)
              if (a.enforcement.enforcementId != enforcementId) a,
          ],
        ),
      );
      return true;
    } on AppException catch (error) {
      if (isClosed) return false;
      emit(_copy(state, error: error));
      return false;
    }
  }

  static AppealQueueState _copy(
    AppealQueueState s, {
    List<pb.StaffEnforcement>? items,
    bool loadingMore = false,
    AppException? error,
    String? busyId,
  }) => AppealQueueState(
    items: items ?? s.items,
    nextPageToken: s.nextPageToken,
    loading: false,
    loadingMore: loadingMore,
    error: error,
    busyId: busyId,
  );
}
