import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../data/beacons_repository.dart';

/// Who waits for an answer on the plans the caller hosts, by plan id. Each
/// plan is read once, when something first shows it, and shared: the
/// server's limit on reads is small.
class PlanRequestsCubit extends Cubit<Map<String, ParticipantsPage>> {
  PlanRequestsCubit(this._repository) : super(const {});

  /// The most the server hands over at once; more reads "50+".
  static const _page = 50;

  final BeaconsRepository _repository;
  final Set<String> _asked = {};

  void ensure(String planId) {
    if (_asked.add(planId)) _read(planId);
  }

  /// Reads the plans asked for again (an answer given elsewhere).
  void refresh() => _asked.forEach(_read);

  Future<void> _read(String planId) async {
    try {
      final page = await _repository.listParticipants(
        beaconId: planId,
        filter: pb.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED,
        limit: _page,
      );
      if (!isClosed) emit({...state, planId: page});
    } on AppException {
      // The plan stays without a count; coming back asks again.
    }
  }
}

/// "2 requests".
String planRequestsText(ParticipantsPage page) {
  final count = page.participants.length;
  if (page.nextPageToken.isNotEmpty) return '$count+ requests';
  return count == 1 ? '1 request' : '$count requests';
}
