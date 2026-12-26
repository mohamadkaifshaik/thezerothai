import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../data/moderation_repository.dart';

/// What Account status renders.
@immutable
class AccountStatusState {
  const AccountStatusState({
    this.loading = true,
    this.enforcements = const [],
    this.error,
  });

  final bool loading;

  /// Newest first, as the server sent them.
  final List<pb.Enforcement> enforcements;

  /// The last failed read; the list stays as it was.
  final AppException? error;

  Iterable<pb.Enforcement> get active => enforcements.where((e) => e.active);
  Iterable<pb.Enforcement> get past => enforcements.where((e) => !e.active);
}

/// The caller's own enforcements: one read per [load].
class AccountStatusCubit extends Cubit<AccountStatusState> {
  AccountStatusCubit({required ModerationRepository repository})
    : _repository = repository,
      super(const AccountStatusState());

  final ModerationRepository _repository;

  int _revision = 0;
  // A lagging replica may still report the row before an appeal or decision.
  pb.Enforcement _latest(pb.Enforcement row, pb.Enforcement? previous) {
    if (previous == null) return row;
    final prior = previous.appealState;
    final decided =
        prior == pb.AppealState.APPEAL_STATE_UPHELD ||
        prior == pb.AppealState.APPEAL_STATE_OVERTURNED;
    final incoming = row.appealState;
    if (decided && incoming == pb.AppealState.APPEAL_STATE_PENDING) {
      return previous;
    }
    if ((decided || prior == pb.AppealState.APPEAL_STATE_PENDING) &&
        (incoming == pb.AppealState.APPEAL_STATE_NONE ||
            incoming == pb.AppealState.APPEAL_STATE_UNSPECIFIED)) {
      return previous;
    }
    return row;
  }

  Future<void> load() => _load(state.enforcements);

  Future<void> _load(List<pb.Enforcement> rows) async {
    if (isClosed) return;
    final revision = ++_revision;
    emit(AccountStatusState(loading: true, enforcements: rows));
    try {
      final list = await _repository.myEnforcements();
      if (isClosed || revision != _revision) return;
      final previous = {for (final row in rows) row.enforcementId: row};
      emit(
        AccountStatusState(
          loading: false,
          enforcements: [
            for (final row in list) _latest(row, previous[row.enforcementId]),
          ],
        ),
      );
    } on AppException catch (error) {
      if (isClosed || revision != _revision) return;
      emit(
        AccountStatusState(
          loading: false,
          enforcements: state.enforcements,
          error: error,
        ),
      );
    }
  }

  /// Puts the server's answer to an appeal in place of its old row.
  Future<void> replaced(pb.Enforcement updated) {
    if (isClosed) return Future.value();
    return _load([
      for (final e in state.enforcements)
        e.enforcementId == updated.enforcementId ? updated : e,
    ]);
  }
}
