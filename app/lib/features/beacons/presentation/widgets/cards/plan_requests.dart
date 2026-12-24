import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../data/beacons_repository.dart';
import '../../bloc/plan_requests_cubit.dart';
import '../detail/participant_row.dart';

/// On the card of a plan the viewer hosts: how many wait for an answer, the
/// way to them; "Organising" while nobody does.
class PlanRequestsBadge extends StatefulWidget {
  const PlanRequestsBadge({
    super.key,
    required this.planId,
    required this.requests,
    required this.onTap,
  });

  final String planId;
  final PlanRequestsCubit requests;
  final VoidCallback onTap;

  @override
  State<PlanRequestsBadge> createState() => _PlanRequestsBadgeState();
}

class _PlanRequestsBadgeState extends State<PlanRequestsBadge> {
  @override
  void initState() {
    super.initState();
    widget.requests.ensure(widget.planId);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PlanRequestsCubit, Map<String, ParticipantsPage>>(
        bloc: widget.requests,
        buildWhen: (a, b) => a[widget.planId] != b[widget.planId],
        builder: (context, state) {
          final page = state[widget.planId];
          if (page == null || page.participants.isEmpty) {
            return const AppStatusPill(
              label: 'Organising',
              tone: AppStatusTone.info,
            );
          }
          return AppTapArea(
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              child: AppTintBadge(
                label: planRequestsText(page),
                icon: Icons.person_outline,
              ),
            ),
          );
        },
      );
}

/// "Waiting for your answer" beside My plans: the first people who asked to
/// join [plans], the soonest plan first. Draws nothing while nobody waits.
class WaitingRequestsCard extends StatefulWidget {
  const WaitingRequestsCard({
    super.key,
    required this.plans,
    required this.requests,
    required this.onReview,
  });

  /// Plans the viewer hosts, soonest first.
  final List<pb.Beacon> plans;
  final PlanRequestsCubit requests;
  final ValueChanged<String> onReview;

  /// The plans looked at for the box, and the people it names.
  static const _plans = 3;
  static const _people = 4;

  @override
  State<WaitingRequestsCard> createState() => _WaitingRequestsCardState();
}

class _WaitingRequestsCardState extends State<WaitingRequestsCard> {
  Iterable<pb.Beacon> get _plans =>
      widget.plans.take(WaitingRequestsCard._plans);

  void _ensure() {
    for (final plan in _plans) {
      widget.requests.ensure(plan.beaconId);
    }
  }

  @override
  void initState() {
    super.initState();
    _ensure();
  }

  @override
  void didUpdateWidget(WaitingRequestsCard old) {
    super.didUpdateWidget(old);
    _ensure();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PlanRequestsCubit, Map<String, ParticipantsPage>>(
        bloc: widget.requests,
        builder: (context, state) {
          final waiting = [
            for (final plan in _plans)
              for (final p
                  in state[plan.beaconId]?.participants ??
                      const <pb.Participant>[])
                (plan, p),
          ];
          if (waiting.isEmpty) return const SizedBox.shrink();
          return ContextPaneCard(
            title: 'Waiting for your answer',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Column(
                children: [
                  for (final (plan, person) in waiting.take(
                    WaitingRequestsCard._people,
                  ))
                    ParticipantRow(
                      key: ValueKey((plan.beaconId, person.user.userId)),
                      participant: person,
                      detail: plan.title,
                      trailing: AppPillButton(
                        label: 'Review',
                        variant: AppButtonVariant.navy,
                        compact: true,
                        onPressed: () => widget.onReview(plan.beaconId),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
}
