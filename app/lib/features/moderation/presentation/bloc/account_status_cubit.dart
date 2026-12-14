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

  bool get hasActive => enforcements.any((e) => e.active);
}

/// The caller's own enforcements: one read per [load], never cached.
class AccountStatusCubit extends Cubit<AccountStatusState> {
  AccountStatusCubit({required ModerationRepository repository})
    : _repository = repository,
      super(const AccountStatusState());

  final ModerationRepository _repository;

  Future<void> load() async {
    emit(AccountStatusState(loading: true, enforcements: state.enforcements));
    try {
      final list = await _repository.myEnforcements();
      if (isClosed) return;
      emit(AccountStatusState(loading: false, enforcements: list));
    } on AppException catch (error) {
      if (isClosed) return;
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
  void replaced(pb.Enforcement updated) {
    emit(
      AccountStatusState(
        loading: state.loading,
        enforcements: [
          for (final e in state.enforcements)
            e.enforcementId == updated.enforcementId ? updated : e,
        ],
        error: state.error,
      ),
    );
  }
}
