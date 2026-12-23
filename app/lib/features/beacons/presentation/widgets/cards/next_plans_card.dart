import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../bloc/my_beacons_cubit.dart';
import '../../bloc/my_beacons_state.dart';
import '../../bloc/plans_session.dart';
import 'plan_line.dart';

/// The side column's "Your next plans": the viewer's next two, whatever
/// their part in them. Shares [PlansSession.yourPlans] with the Plans page,
/// so one call serves both. Draws nothing without plans, while loading or
/// after a failure.
class NextPlansCard extends StatefulWidget {
  const NextPlansCard({super.key, required this.session, this.link = true});

  final PlansSession session;

  /// The way to My plans; the Plans page has it in its header.
  final bool link;

  @override
  State<NextPlansCard> createState() => _NextPlansCardState();
}

class _NextPlansCardState extends State<NextPlansCard> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.session.yourPlans.ensureLoaded());
  }

  /// The column can stay open for hours: a plan that ended since leaves it.
  static bool _over(pb.Beacon b) => b.startAt
      .toDateTime()
      .add(Duration(minutes: b.durationMinutes))
      .isBefore(DateTime.now());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session.changes,
    builder: (context, _) => BlocBuilder<MyBeaconsCubit, MyBeaconsState>(
      bloc: widget.session.yourPlans,
      builder: (context, state) {
        final views = state.views.where((v) => !_over(v.beacon));
        if (views.isEmpty) return const SizedBox.shrink();
        return ContextPaneCard(
          key: const ValueKey('next-plans'),
          title: 'Your next plans',
          actionLabel: widget.link ? 'My plans' : null,
          onAction: widget.link
              ? () => context.push(AppRouter.plansMinePath)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final view in views.take(PlansSession.yourPlansLimit))
                PlanLine(
                  key: ValueKey(view.beacon.beaconId),
                  view: view,
                  onTap: () =>
                      context.push(AppRouter.planPath(view.beacon.beaconId)),
                ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    ),
  );
}
