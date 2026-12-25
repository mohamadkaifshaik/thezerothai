import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_fab.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../data/beacons_repository.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacons_state.dart' show BeaconsLoad;
import 'bloc/my_beacons_cubit.dart';
import 'bloc/my_beacons_state.dart';
import 'widgets/shared/refresh_on_resume.dart';
import 'widgets/cards/beacon_row.dart';
import 'widgets/shared/plan_skeletons.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../shared/format/calendar_day.dart';
import '../../messages/domain/messaging_feature_flag.dart';
import '../../messages/presentation/open_conversation.dart';
import '../domain/beacon_labels.dart';
import '../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import 'bloc/plan_requests_cubit.dart';
import 'bloc/plans_session.dart';
import 'widgets/cards/plan_day_heading.dart';
import 'widgets/cards/plan_requests.dart';
import 'widgets/cards/upcoming_plans_card.dart';

/// `/plans/mine` (R39): the caller's plans by time. Upcoming has every plan
/// they are part of with the next one large, Organising the ones they host,
/// Past the ones that are over. Requests that wait for an answer are on the
/// card of their plan and, where there is room, in a box beside the list.
class MyBeaconsScreen extends StatefulWidget {
  const MyBeaconsScreen({super.key, this.now = DateTime.now});

  /// The clock behind "Next, in 3 days" and the days.
  final DateTime Function() now;

  @override
  State<MyBeaconsScreen> createState() => _MyBeaconsScreenState();
}

class _MyBeaconsScreenState extends State<MyBeaconsScreen> {
  late final MyBeaconsCubit _cubit = MyBeaconsCubit(
    repository: context.read<BeaconsRepository>(),
  )..load();
  late final PlanRequestsCubit _requests;

  static const _all = pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL;
  static const _hosting = pb.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER;
  static const _upcoming = pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING;
  static const _past = pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST;

  static const _tabs = [
    ('Upcoming', _all, _upcoming),
    ('Organising', _hosting, _upcoming),
    ('Past', _all, _past),
  ];

  /// The narrowest page with a column beside the list, and that column.
  static const double _besideMin = 760;
  static const double _side = 340;

  @override
  void initState() {
    super.initState();
    _requests = PlanRequestsCubit(context.read<BeaconsRepository>());
  }

  @override
  void dispose() {
    _cubit.close();
    _requests.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.plansPath);
    }
  }

  Future<void> _refresh() {
    _requests.refresh();
    return _cubit.load();
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) await _refresh();
  }

  void _openPlan(String id) => unawaited(_open(AppRouter.planPath(id)));
  void _openRequests(String id) =>
      unawaited(_open(AppRouter.planPeoplePath(id)));

  @override
  Widget build(BuildContext context) => RefreshOnResume(
    onRefresh: () => unawaited(_refresh()),
    child: ShellFab(
      action: ShellFabAction(
        tooltip: 'New plan',
        icon: Icons.add,
        dzIcon: DzIcons.planAdd,
        dzIconSize: 26,
        onPressed: () => context.push(AppRouter.planNewPath),
      ),
      child: Scaffold(
        body: SafeArea(
          // The floating bar overlays the page: the scroll view runs behind
          // it and ends with the bar's inset.
          bottom: false,
          child: Column(
            children: [
              AppBackHeader(title: 'My plans', onBack: _back),
              Expanded(
                child: BlocBuilder<MyBeaconsCubit, MyBeaconsState>(
                  bloc: _cubit,
                  builder: (context, state) => LayoutBuilder(
                    builder: (context, box) => _columns(state, box.maxWidth),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _columns(MyBeaconsState state, double width) {
    final beside = width >= _besideMin;
    final inset = beside ? 0.0 : ShellGeometry.readableInset(context, width);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: Column(
              children: [
                const SizedBox(height: AppSpacing.smd),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: AppSegmentedChoice(
                    label: 'Plan groups',
                    choices: [
                      for (final (i, (label, _, _)) in _tabs.indexed)
                        (i, label),
                    ],
                    selected: state.window == _past
                        ? 2
                        : state.role == _hosting
                        ? 1
                        : 0,
                    onChanged: (i) =>
                        _cubit.select(role: _tabs[i].$2, window: _tabs[i].$3),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: _list(state),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (beside)
          SizedBox(
            width: _side + AppSpacing.md,
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.only(
                top: AppSpacing.md,
                end: AppSpacing.md,
              ).add(shellBottomInsets(context)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WaitingRequestsCard(
                    plans: [
                      for (final v in state.views)
                        if (_hosts(v)) v.beacon,
                    ],
                    requests: _requests,
                    onReview: _openRequests,
                  ),
                  if (context.read<PlansSession?>() case final session?)
                    UpcomingPlansCard(session: session),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Someone may wait for this viewer's answer on [view].
  static bool _hosts(pb.BeaconView view) =>
      view.viewer.canManage && _live(view.beacon);

  static bool _live(pb.Beacon b) =>
      b.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
      b.status == pb.BeaconStatus.BEACON_STATUS_FULL;

  Widget _list(MyBeaconsState state) {
    switch (state.status) {
      case BeaconsLoad.loading:
        return const SingleChildScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          child: PlanCardListSkeleton(semanticsLabel: 'Loading your plans'),
        );
      case BeaconsLoad.error:
        return _scrollable(
          AppEmptyView(
            icon: Icons.error_outline,
            title: beaconsErrorMessage(state.error!),
            action: AppPillButton(
              label: 'Retry',
              compact: true,
              onPressed: _refresh,
            ),
          ),
        );
      case BeaconsLoad.ready:
        // Empty only when there is nothing more to page to: a page the server
        // emptied with a token left shows Load more instead.
        if (state.views.isEmpty && !state.hasMore) {
          return _scrollable(_empty(state));
        }
        final rows = _rows(state);
        return ScrollPrefetchListener(
          enabled: state.hasMore && !state.loadingMore,
          onPrefetch: _cubit.loadMore,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                const EdgeInsets.symmetric(vertical: AppSpacing.sm) +
                shellBottomInsets(context),
            itemCount: rows.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) => i < rows.length
                ? rows[i]
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: state.loadingMore
                        ? const Center(child: AppSpinner(size: AppIconSize.lg))
                        : AppPillButton(
                            label: 'Load more',
                            variant: AppButtonVariant.text,
                            onPressed: _cubit.loadMore,
                          ),
                  ),
          ),
        );
    }
  }

  /// The next plan with its drawing across the card (Upcoming), then every
  /// other plan under its day.
  List<Widget> _rows(MyBeaconsState state) {
    final now = widget.now();
    final next = state.role == _all && state.window == _upcoming
        ? state.views.where((v) => _live(v.beacon)).firstOrNull
        : null;
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    String? day;
    return [
      if (next != null) ...[
        PlanDayHeading(
          nextPlanHeading(next.beacon.startAt.toDateTime().toLocal(), now),
        ),
        _card(next, coverHeight: wide ? 150 : 110),
      ],
      for (final view in state.views)
        if (view != next) ...[
          if (formatDayHeading(view.beacon.startAt.toDateTime(), now)
              case final heading when heading != day)
            PlanDayHeading(day = heading, key: ValueKey('my-plans-$heading')),
          _card(view),
        ],
    ];
  }

  Widget _card(pb.BeaconView view, {double? coverHeight}) {
    final id = view.beacon.beaconId;
    final going =
        view.viewer.participantState ==
        pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED;
    return BeaconRow(
      key: ValueKey(id),
      view: view,
      onTap: () => _openPlan(id),
      coverHeight: coverHeight,
      action: _cubit.state.window == _upcoming && _hosts(view)
          ? PlanRequestsBadge(
              key: ValueKey('requests-$id'),
              planId: id,
              requests: _requests,
              onTap: () => _openRequests(id),
            )
          : coverHeight != null &&
                going &&
                featureEnabledSnapshot(context, kFeatureMessaging)
          ? AppPillButton(
              label: 'Open chat',
              variant: AppButtonVariant.navy,
              compact: true,
              onPressed: () => unawaited(
                openConversationWith(context, view.beacon.organiser),
              ),
            )
          : null,
    );
  }

  Widget _empty(MyBeaconsState state) {
    if (state.window == _past) {
      return const AppEmptyView(
        icon: Icons.event_outlined,
        title: 'No past plans',
        subtitle: 'Plans stay here for 30 days.',
      );
    }
    final hosting = state.role == _hosting;
    return AppEmptyView(
      icon: Icons.event_outlined,
      title: hosting ? 'You’re not organising a plan' : 'Nothing planned yet',
      subtitle: hosting
          ? 'Make one and invite people along.'
          : 'Plans you organise or join show up here.',
      action: AppPillButton(
        label: hosting ? 'New plan' : 'Find a plan',
        compact: true,
        onPressed: () => hosting
            ? context.push(AppRouter.planNewPath)
            : context.go(AppRouter.plansPath),
      ),
    );
  }

  Widget _scrollable(Widget child) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}
