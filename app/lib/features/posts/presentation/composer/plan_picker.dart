import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../beacons/data/beacons_repository.dart';
import '../../../beacons/presentation/beacons_error_messages.dart';
import '../../../beacons/presentation/bloc/beacons_state.dart' show BeaconsLoad;
import '../../../beacons/presentation/bloc/my_beacons_cubit.dart';
import '../../../beacons/presentation/bloc/my_beacons_state.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../domain/composer_draft.dart';

/// What the composer and its draft keep of a plan.
DraftPlan draftPlanOf(pb.BeaconPreview plan) => DraftPlan(
  id: plan.beaconId,
  title: plan.title,
  activity: plan.activity.value,
  startAt: plan.hasStartAt() ? plan.startAt.toDateTime() : null,
  communityId: plan.communityId,
);

/// The card of [plan] before the post exists.
pb.BeaconPreview previewOfDraftPlan(DraftPlan plan) => pb.BeaconPreview(
  beaconId: plan.id,
  title: plan.title,
  activity: beacons.BeaconActivity.valueOf(plan.activity),
  startAt: plan.startAt == null
      ? null
      : Timestamp.fromDateTime(plan.startAt!.toUtc()),
  status: beacons.BeaconStatus.BEACON_STATUS_OPEN,
  communityId: plan.communityId.isEmpty ? null : plan.communityId,
);

/// "Add a plan": the plans the viewer hosts that have not happened yet (the
/// server takes no other), soonest first. Picking one closes the sheet and
/// returns it. A bottom sheet on phones and desktop; a menu hung from
/// [anchor] on the tablet layout, like "Choose audience".
///
/// A community's plan can only go in a post to that community, so it is
/// offered only while [communities] can be chosen.
Future<DraftPlan?> showPlanPicker(
  BuildContext context, {
  required bool communities,
  BuildContext? anchor,
}) {
  final repository = context.read<BeaconsRepository>();
  final router = GoRouter.of(context);
  return showAppSheet<DraftPlan>(
    context: context,
    material: const MaterialSheetOptions(
      showDragHandle: true,
      isScrollControlled: true,
    ),
    onTablet: AppSheetOnTablet.menu,
    anchor: anchor,
    builder: (_) => BlocProvider(
      create: (_) =>
          MyBeaconsCubit(repository: repository)
            ..select(role: beacons.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER)
                .ignore(),
      child: PlanPicker(
        communities: communities,
        onNewPlan: () => unawaited(router.push(AppRouter.planNewPath)),
      ),
    ),
  );
}

class PlanPicker extends StatelessWidget {
  const PlanPicker({
    super.key,
    required this.communities,
    required this.onNewPlan,
  });

  final bool communities;

  /// Opens the new plan form over the composer.
  final VoidCallback onNewPlan;

  bool _offered(beacons.BeaconView view) {
    final plan = view.beacon;
    return view.viewer.canManage &&
        !plan.hidden &&
        (plan.status == beacons.BeaconStatus.BEACON_STATUS_OPEN ||
            plan.status == beacons.BeaconStatus.BEACON_STATUS_FULL) &&
        (communities || plan.communityId.isEmpty);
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
              onTap: () => Navigator.of(context).pop(
                DraftPlan(
                  id: view.beacon.beaconId,
                  title: view.beacon.title,
                  activity: view.beacon.activity.value,
                  startAt: view.beacon.startAt.toDateTime(),
                  communityId: view.beacon.communityId,
                ),
              ),
            ),
          if (state.error case final error?)
            _words(context, beaconsErrorMessage(error)),
          if (state.hasMore)
            button('Show more', cubit.loadMore)
          else if (plans.isEmpty) ...[
            _words(
              context,
              'You have no plans coming up. Plans you host can be shared here.',
            ),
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
