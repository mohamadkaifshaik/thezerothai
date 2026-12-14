import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../data/moderation_admin_repository.dart';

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
  /// matches the selected state, and leaves the list otherwise.
  void caseChanged(pb.ModerationCase c) {
    final keep = c.state == state.filter.state;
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

/// What a moderator just did, for the detail view's snackbar.
enum CaseNotice { claimed, released, resolved, enforced }

@immutable
class CaseDetailState {
  const CaseDetailState({
    this.detail,
    this.loading = true,
    this.busy = false,
    this.error,
    this.notice,
    this.lastEnforcement,
  });

  final pb.GetCaseResponse? detail;
  final bool loading;

  /// A write is in flight: every action is disabled.
  final bool busy;

  /// The last failed read or write. A [ModerationConflictException] has
  /// already triggered a reload.
  final AppException? error;
  final CaseNotice? notice;
  final pb.StaffEnforcement? lastEnforcement;

  pb.ModerationCase? get moderationCase => detail?.case_1;
}

/// One case: read, claim, release, resolve and enforce. Every write sends
/// the version last read; a conflict reloads the case so the moderator sees
/// what changed before trying again. Idempotency keys are one per intent
/// (the same action with the same fields reuses its key on retry).
class CaseDetailCubit extends Cubit<CaseDetailState> {
  CaseDetailCubit({
    required ModerationAdminRepository repository,
    required this.caseId,
    this.onCaseChanged,
    Uuid? uuid,
  }) : _repository = repository,
       _uuid = uuid ?? const Uuid(),
       super(const CaseDetailState());

  final ModerationAdminRepository _repository;
  final String caseId;
  final void Function(pb.ModerationCase c)? onCaseChanged;
  final Uuid _uuid;
  final Map<String, String> _keys = {};

  String _key(String intent) => _keys[intent] ??= _uuid.v4();

  Future<void> load({AppException? keepError}) async {
    emit(
      CaseDetailState(detail: state.detail, loading: true, error: keepError),
    );
    try {
      final detail = await _repository.getCase(caseId);
      if (isClosed) return;
      emit(CaseDetailState(detail: detail, loading: false, error: keepError));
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
    Future<pb.StaffEnforcement?> Function(pb.ModerationCase c) call,
    CaseNotice notice,
  ) async {
    final c = state.moderationCase;
    if (c == null || state.busy) return;
    emit(CaseDetailState(detail: state.detail, loading: false, busy: true));
    try {
      final enforcement = await call(c);
      if (isClosed) return;
      final detail = await _repository.getCase(caseId);
      if (isClosed) return;
      emit(
        CaseDetailState(
          detail: detail,
          loading: false,
          notice: notice,
          lastEnforcement: enforcement,
        ),
      );
      onCaseChanged?.call(detail.case_1);
    } on ModerationConflictException catch (error) {
      if (isClosed) return;
      await load(keepError: error);
    } on AppException catch (error) {
      if (isClosed) return;
      emit(CaseDetailState(detail: state.detail, loading: false, error: error));
    }
  }

  Future<void> claim() => _write((c) async {
    await _repository.claim(c);
    return null;
  }, CaseNotice.claimed);

  Future<void> release() => _write((c) async {
    await _repository.release(c);
    return null;
  }, CaseNotice.released);

  Future<void> resolve({
    required pb.CaseAction action,
    required String ruleCode,
    required String note,
  }) => _write((c) async {
    await _repository.resolve(
      c,
      action: action,
      ruleCode: ruleCode,
      note: note,
      idempotencyKey: _key('resolve|${action.value}|$ruleCode|$note'),
    );
    return null;
  }, CaseNotice.resolved);

  Future<void> enforce({
    required pb.EnforcementKind kind,
    required int durationDays,
    required String ruleCode,
    required String note,
  }) => _write(
    (c) => _repository.enforce(
      c.caseId,
      kind: kind,
      durationDays: durationDays,
      ruleCode: ruleCode,
      note: note,
      idempotencyKey: _key(
        'enforce|${kind.value}|$durationDays|$ruleCode|$note',
      ),
    ),
    CaseNotice.enforced,
  );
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
  AppealQueueCubit({required ModerationAdminRepository repository})
    : _repository = repository,
      super(const AppealQueueState());

  final ModerationAdminRepository _repository;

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
      await _repository.resolveAppeal(
        enforcementId,
        decision: decision,
        note: note,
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
