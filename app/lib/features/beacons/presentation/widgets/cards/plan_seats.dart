import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/network/app_exception.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../data/beacons_repository.dart';

/// The seats of a plan. The host always has a face; the people going have one
/// only for the host and for each other, as the server decides: their names
/// are read when such a card is shown, and never asked for otherwise.
class PlanSeats extends StatefulWidget {
  const PlanSeats({super.key, required this.view, this.size = 22});

  final pb.BeaconView view;

  /// See [AppSeats.size].
  final double size;

  @override
  State<PlanSeats> createState() => _PlanSeatsState();
}

class _PlanSeatsState extends State<PlanSeats> {
  List<pb.Participant> _going = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PlanSeats old) {
    super.didUpdateWidget(old);
    final before = old.view.beacon;
    final now = widget.view.beacon;
    if (before.beaconId != now.beaconId ||
        before.acceptedCount != now.acceptedCount ||
        before.updatedAt != now.updatedAt) {
      if (before.beaconId != now.beaconId || !_maySee) _going = const [];
      _load();
    }
  }

  /// Someone who left the plan may no longer see who is going.
  bool get _maySee =>
      widget.view.viewer.canManage || widget.view.viewer.canLeave;

  Future<void> _load() async {
    final view = widget.view;
    if (!_maySee || view.beacon.acceptedCount == 0) return;
    try {
      final page = await context.read<BeaconsRepository>().listParticipants(
        beaconId: view.beacon.beaconId,
        filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
        // The seats drawn beside the host's.
        limit: kAppSeatsMax - 1,
      );
      if (!mounted ||
          !_maySee ||
          widget.view.beacon.beaconId != view.beacon.beaconId) {
        return;
      }
      setState(() => _going = page.participants);
    } on AppException {
      // The seats stay without faces.
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.view.beacon;
    String nameOf(String name, String handle) => name.isEmpty ? handle : name;
    return AppSeats(
      size: widget.size,
      // The host's seat is not one of the plan's open spots.
      total: plan.openSpots + 1,
      taken: plan.acceptedCount + 1,
      faces: [
        AppFacepileItem(
          url: plan.organiser.avatarUrl,
          name: nameOf(plan.organiser.displayName, plan.organiser.handle),
        ),
        for (final p in _going)
          AppFacepileItem(
            url: p.user.avatarUrl,
            name: nameOf(p.user.displayName, p.user.handle),
          ),
      ],
    );
  }
}
