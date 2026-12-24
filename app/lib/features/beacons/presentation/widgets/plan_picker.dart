import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../data/beacons_repository.dart';
import '../beacons_error_messages.dart';
import '../bloc/beacons_state.dart' show BeaconsLoad;
import '../bloc/my_beacons_cubit.dart';
import '../bloc/my_beacons_state.dart';
import 'cards/plan_line.dart';

/// "Add a plan": the viewer's plans that have not happened yet, soonest first,
/// of [role] and [offered]. Picking one closes the sheet and returns it. A
/// bottom sheet on phones and desktop; a menu hung from [anchor] on the tablet
/// layout, like "Choose audience". [empty] is said when there is none.
Future<pb.BeaconView?> showPlanPicker(
  BuildContext context, {
  required pb.MyBeaconsRole role,
  required String empty,
  bool Function(pb.BeaconView view)? offered,
  BuildContext? anchor,
}) {
  final repository = context.read<BeaconsRepository>();
  final router = GoRouter.of(context);
  return showAppSheet<pb.BeaconView>(
    context: context,
    material: const MaterialSheetOptions(
      showDragHandle: true,
      isScrollControlled: true,
    ),
    onTablet: AppSheetOnTablet.menu,
    anchor: anchor,
    builder: (_) => BlocProvider(
      create: (_) =>
          MyBeaconsCubit(repository: repository)..select(role: role).ignore(),
      child: PlanPicker(
        offered: offered,
        empty: empty,
        onNewPlan: () => unawaited(router.push(AppRouter.planNewPath)),
      ),
    ),
  );
}

class PlanPicker extends StatelessWidget {
  const PlanPicker({
    super.key,
    required this.empty,
    required this.onNewPlan,
    this.offered,
  });

  final bool Function(pb.BeaconView view)? offered;
  final String empty;

  /// Opens the new plan form over the page.
  final VoidCallback onNewPlan;

  bool _offered(pb.BeaconView view) {
    final plan = view.beacon;
    return !plan.hidden &&
        (plan.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
            plan.status == pb.BeaconStatus.BEACON_STATUS_FULL) &&
        (offered?.call(view) ?? true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.max(
            MediaQuery.sizeOf(context).height * .75,
            AppSpacing.minTapTarget,
          ),
        ),
        child: BlocBuilder<MyBeaconsCubit, MyBeaconsState>(
          builder: (context, state) => ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Semantics(
                  header: true,
                  child: Text('Add a plan', style: theme.textTheme.titleLarge),
                ),
              ),
              ..._body(context, state),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, MyBeaconsState state) {
    final cubit = context.read<MyBeaconsCubit>();
    Widget button(String label, VoidCallback onPressed) => Align(
      child: AppPillButton(
        label: label,
        variant: AppButtonVariant.text,
        onPressed: onPressed,
      ),
    );
    switch (state.status) {
      case BeaconsLoad.loading:
        return const [
          UserListSkeleton(rows: 2, semanticsLabel: 'Loading your plans'),
        ];
      case BeaconsLoad.error:
        return [
          _words(context, beaconsErrorMessage(state.error!)),
          button('Retry', cubit.load),
        ];
      case BeaconsLoad.ready:
        final plans = state.views.where(_offered).toList();
        return [
          for (final view in plans)
            PlanLine(
              key: ValueKey(view.beacon.beaconId),
              view: view,
              onTap: () => Navigator.of(context).pop(view),
            ),
          if (state.error case final error?)
            _words(context, beaconsErrorMessage(error)),
          if (state.hasMore)
            button('Show more', cubit.loadMore)
          else if (plans.isEmpty) ...[
            _words(context, empty),
            button('Make a plan', () {
              Navigator.of(context).pop();
              onNewPlan();
            }),
          ],
        ];
    }
  }

  Widget _words(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
