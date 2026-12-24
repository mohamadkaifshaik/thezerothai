import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../data/beacons_repository.dart';

/// The plans the caller saved that are still to come, soonest first. Empty
/// until they are read, and where they cannot be: the saved posts around
/// them do not wait for them.
class SavedPlansCubit extends Cubit<List<pb.BeaconView>> {
  SavedPlansCubit(this._repository) : super(const []);

  final BeaconsRepository _repository;

  Future<void> load() async {
    try {
      final plans = await _repository.listSaved();
      if (!isClosed) emit(plans);
    } on AppException {
      // What was read before stays.
    }
  }
}
