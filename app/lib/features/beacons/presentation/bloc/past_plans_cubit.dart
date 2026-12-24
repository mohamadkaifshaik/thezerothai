import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../data/beacons_repository.dart';

/// The public plans one person hosted that are over, newest first.
@immutable
class PastPlansState {
  const PastPlansState({this.loading = true, this.views = const [], this.error});

  /// Nothing has been answered yet.
  final bool loading;
  final List<pb.BeaconView> views;

  /// The failure of the last read; the plans of an earlier one stay.
  final AppException? error;
}

class PastPlansCubit extends Cubit<PastPlansState> {
  PastPlansCubit(this._repository, this.userId) : super(const PastPlansState());

  final BeaconsRepository _repository;
  final String userId;

  Future<void> load() async {
    try {
      final past = await _repository.listHosted(userId, past: true);
      if (!isClosed) emit(PastPlansState(loading: false, views: past.views));
    } on AppException catch (error) {
      if (isClosed) return;
      emit(PastPlansState(loading: false, views: state.views, error: error));
    }
  }
}
