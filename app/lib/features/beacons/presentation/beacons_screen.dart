import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/app_shell_scope.dart';
import '../../../core/widgets/states/app_state_view.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../communities/data/communities_repository.dart';
import '../../location/data/location_repository.dart';
import '../../location/presentation/widgets/area_picture.dart';
import '../data/beacons_repository.dart';
import '../domain/beacon_labels.dart';
import '../domain/beacons_feature_flag.dart';
import '../domain/plan_day.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacons_cubit.dart';
import 'bloc/beacons_state.dart';
import 'bloc/plans_session.dart';
import 'widgets/shared/refresh_on_resume.dart';
import 'widgets/cards/beacon_row.dart';
import 'widgets/shared/plan_skeletons.dart';
import 'widgets/shared/plans_filters.dart';
import 'widgets/cards/next_plans_card.dart';
import 'widgets/cards/plan_card.dart';

/// `/plans`: the plans to come of one place (near you, all public ones or a
/// community), narrowed by day and by activity. One column of cards under the
/// day they are on; two columns on a wide window, beside the area and the
/// viewer's next plans.
///
/// Plans is never turned off (ADR-0034 section 4): with `beacons` off for the
/// caller the page stays and shows [kPlansPausedTitle] instead of the list,
/// with no create action and no RPC. A kill switch in mid-session gets there
/// by itself: the list shows the same paused page as soon as the server
/// answers FEATURE_DISABLED (also when the `GetMe` the gate then asks for
/// fails), and once the flag leaves `enabled_features` this widget rebuilds
/// into the paused state.
class BeaconsScreen extends StatelessWidget {
  const BeaconsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return isFeatureEnabled(context, kFeatureBeacons)
        ? const _PlansRoute()
        : const _PlansPaused();
  }
}

/// The empty state of a narrowed list: "No coffee plans this weekend", "No
/// plans today", "No walk plans yet".
String plansFilteredEmptyTitle(
  pb.BeaconActivity activity, [
  PlanDay day = PlanDay.any,
]) {
  final what = switch (activity) {
    pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED => 'No plans',
    pb.BeaconActivity.BEACON_ACTIVITY_OTHER => 'No plans in Others',
    _ => 'No ${activityLabel(activity).toLowerCase()} plans',
  };
  return '$what ${day == PlanDay.any ? 'yet' : day.label.toLowerCase()}';
}

/// The paused copy (accepted, ADR-0034 section 4).
const kPlansPausedTitle = 'Plans are paused';
const kPlansPausedBody =
    'Your plans and requests are safe. They will show again when Plans is '
    'back.';

/// Back for Plans opened over something (pop) or outside the shell on a phone
/// (home); null at the root of the shell, where the avatar leads on a phone
/// and the rail on wider layouts, like the other tab screens.
VoidCallback? _plansBack(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return null;
  if (router.canPop()) return router.pop;
  // The shell's root: the avatar on a phone, the rail from 600dp.
  if (AppShellScope.maybeOf(context) != null ||
      MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile) {
    return null;
  }
  return () => router.go(AppRouter.homePath);
}

/// `beacons` is off for the caller: the header and the notice, nothing else.
/// It builds no cubit, so it sends nothing.
class _PlansPaused extends StatelessWidget {
  const _PlansPaused();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: _PlansPausedColumn());
  }
}

/// The paused page content: the header with no action, and the notice.
class _PlansPausedColumn extends StatelessWidget {
  const _PlansPausedColumn();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppTopBar.of(
          context,
          style: AppTopBarStyle.primary,
          title: 'Plans',
          onBack: _plansBack(context),
        ),
        // The bar spans the pane; the notice sits in the reading column.
        const Expanded(
          child: AppMainColumn(
            child: AppStateView(
              icon: Icons.event_outlined,
              title: kPlansPausedTitle,
              body: kPlansPausedBody,
            ),
          ),
        ),
      ],
    );
  }
}

/// `/plans` with `beacons` on. It loads the list (and, on wide windows, the
/// viewer's next plans) once per open, over the app-level [PlansSession] (a
/// session of its own when none is provided, which is then closed with the
/// page).
class _PlansRoute extends StatefulWidget {
  const _PlansRoute();

  @override
  State<_PlansRoute> createState() => _PlansRouteState();
}

class _PlansRouteState extends State<_PlansRoute> {
  PlansSession? _own;
  late final PlansSession _session;
  bool _opened = false;

  /// The narrowest content that fits two columns of cards beside the area.
  static const double _twoColumns = 840;

  /// The area and the next plans beside the cards.
  static const double _side = 274;

  @override
  void initState() {
    super.initState();
    final hoisted = context.read<PlansSession?>();
    _session =
        hoisted ??
        (_own = PlansSession(
          repository: context.read<BeaconsRepository>(),
          communities: context.read<CommunitiesRepository?>(),
          location: context.read<LocationRepository?>(),
        ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    // One open, one load; the rows of an earlier visit stay on screen
    // meanwhile.
    unawaited(_session.list.refresh());
    if (_wide) unawaited(_session.yourPlans.refresh());
  }

  /// The viewer's next plans have a place from 600 dp.
  bool get _wide => MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  /// Opens [path] and reloads the page when it comes back: a plan created or
  /// cancelled there shows on return (the places are cached).
  Future<void> _push(String path) async {
    await context.push(path);
    if (!mounted) return;
    if (_wide) unawaited(_session.yourPlans.refresh());
    await _session.list.load();
  }

  void _newPlan() => unawaited(_push(AppRouter.planNewPath));
  void _myPlans() => unawaited(_push(AppRouter.plansMinePath));

  @override
  Widget build(BuildContext context) => Scaffold(
    // The floating bar overlays the page: the scroll view runs behind it and
    // ends with the bar's inset. The top bar handles the top safe area.
    body: RefreshOnResume(
      onRefresh: () => unawaited(_session.list.refresh()),
      child: ListenableBuilder(
        listenable: _session.changes,
        builder: (context, _) => BlocBuilder<BeaconsCubit, BeaconsState>(
          bloc: _session.list,
          // The server said the feature is off while the flag still lists it
          // (a kill switch before the next `GetMe`, or that `GetMe` failing):
          // the same paused page, with no action and no retry, so nothing more
          // is sent from here. Whatever the status: a first load (error) and a
          // Load more (ready, rows kept) end the same way.
          builder: (context, state) => state.error is FeatureDisabledException
              ? const _PlansPausedColumn()
              : LayoutBuilder(
                  builder: (context, box) =>
                      _list(context, state, box.maxWidth),
                ),
        ),
      ),
    ),
  );

  Widget _list(BuildContext context, BeaconsState state, double width) {
    final cubit = _session.list;
    final phone = !_wide;
    final two = width >= _twoColumns;
    // Room for the words of the header's buttons beside the title: not on a
    // very narrow phone, nor with large text.
    final roomy = width / MediaQuery.textScalerOf(context).scale(1) >= 360;
    // One column of cards reads in the reading column; two fill the pane.
    final inset = two ? 0.0 : ShellGeometry.readableInset(context, width);
    Widget col(Widget sliver) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      sliver: AppMainColumnBleed(bleed: inset, child: sliver),
    );
    final cards = SliverMainAxisGroup(
      slivers: _cards(state, columns: two ? 2 : 1),
    );
    final beside = SliverConstrainedCrossAxis(
      maxExtent: _side + AppSpacing.md,
      sliver: SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(top: 6, end: AppSpacing.md),
          child: _besideCards(state),
        ),
      ),
    );
    return RefreshIndicator(
      onRefresh: () {
        if (!phone) unawaited(_session.yourPlans.refresh());
        return cubit.load();
      },
      child: ScrollPrefetchListener(
        enabled: state.hasMore && !state.loadingMore && state.error == null,
        onPrefetch: cubit.loadMore,
        child: CustomScrollView(
          key: PageStorageKey<String>(
            'plans-list-${state.selected.id}-${state.day.name}-'
            '${state.activity.value}',
          ),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            AppTopBar.sliver(
              style: AppTopBarStyle.primary,
              title: 'Plans',
              actions: [
                if (phone || !roomy)
                  AppRoundAction(
                    icon: DzIcons.calendarCheck,
                    tooltip: 'My plans',
                    onPressed: _myPlans,
                  )
                else
                  AppPillButton(
                    label: 'My plans',
                    icon: Icons.event_available_outlined,
                    variant: AppButtonVariant.outline,
                    compact: true,
                    onPressed: _myPlans,
                  ),
                const SizedBox(width: AppSpacing.sm),
                if (roomy)
                  AppPillButton(
                    label: 'New plan',
                    icon: Icons.add,
                    compact: true,
                    onPressed: _newPlan,
                  )
                else
                  AppRoundAction.material(
                    icon: Icons.add,
                    tooltip: 'New plan',
                    onPressed: _newPlan,
                  ),
              ],
              onBack: _plansBack(context),
            ),
            // Location on, no saved area (audit P1-2): the way to plans near
            // you, over the public list.
            if (state.areaPrompt && state.selected.isPublic)
              col(
                SliverToBoxAdapter(
                  child: AppNoticeBanner(
                    message: kPlansAreaPrompt,
                    actionLabel: kPlansChooseArea,
                    onAction: () => unawaited(_chooseArea(context, cubit)),
                  ),
                ),
              ),
            col(
              SliverToBoxAdapter(
                child: PlansFilters(
                  state: state,
                  cubit: cubit,
                  onChooseArea:
                      state.areaPrompt || state.audiences.any((a) => a.isNearby)
                      ? () => unawaited(_chooseArea(context, cubit))
                      : null,
                ),
              ),
            ),
            if (two)
              SliverCrossAxisGroup(
                // The group places its slivers from the left, whatever the
                // reading direction.
                slivers: Directionality.of(context) == TextDirection.rtl
                    ? [beside, cards]
                    : [cards, beside],
              )
            else ...[
              if (!phone)
                col(
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: NextPlansCard(session: _session, link: false),
                    ),
                  ),
                ),
              col(cards),
            ],
            if (phone) const SliverToBoxAdapter(child: SizedBox(height: 32)),
            const ShellBottomInsetSliver(),
          ],
        ),
      ),
    );
  }

  /// The area with how many plans it has, and the viewer's next plans.
  Widget _besideCards(BeaconsState state) {
    final near = state.selected.isNearby ? state.selected.areaName : null;
    final count = state.nearbyCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (near != null) ...[
          AreaPicture(name: near),
          const SizedBox(height: AppSpacing.sm),
          if (count != null && (count.few || count.plans > 0))
            Text(
              plansNearText(count, near),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
        NextPlansCard(session: _session, link: false),
      ],
    );
  }

  /// The cards, or the loading, error and empty states, as slivers (a
  /// pull-to-refresh needs the scroll view around a static view too).
  List<Widget> _cards(BeaconsState state, {int columns = 1}) {
    final cubit = _session.list;
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    switch (state.status) {
      case BeaconsLoad.loading:
        return [box(PlanCardListSkeleton())];
      case BeaconsLoad.error:
        return [
          box(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: AppEmptyView(
                icon: Icons.error_outline,
                title: beaconsErrorMessage(state.error!),
                action: AppPillButton(
                  label: 'Retry',
                  compact: true,
                  onPressed: cubit.load,
                ),
              ),
            ),
          ),
        ];
      case BeaconsLoad.ready:
        // A filtered page an older server left empty still has its token:
        // Load more, not the empty state.
        if (state.views.isEmpty && !state.hasMore) {
          return [box(_empty(state))];
        }
        final rows = _rows(state, columns);
        return [
          if (state.error != null)
            box(
              AppNoticeBanner(
                message: beaconsErrorMessage(state.error!),
                onRetry: cubit.load,
              ),
            ),
          SliverList.builder(
            itemCount: rows.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) => i == rows.length
                ? PlansLoadMore(state: state, onLoadMore: cubit.loadMore)
                : rows[i],
          ),
        ];
    }
  }

  Widget _empty(BeaconsState state) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
    child: state.filtered
        ? AppEmptyView(
            icon: Icons.event_outlined,
            title: plansFilteredEmptyTitle(state.activity, state.day),
            subtitle: 'Try another day or activity, or make one.',
            action: AppPillButton(
              label: 'See all plans',
              variant: AppButtonVariant.text,
              onPressed: _session.list.clearFilters,
            ),
          )
        : AppEmptyView(
            icon: Icons.event_outlined,
            title: 'No plans yet',
            subtitle: 'Create one and invite people along.',
            action: AppPillButton(label: 'Create a plan', onPressed: _newPlan),
          ),
  );

  /// The rows of the list: in one column each card under the heading of its
  /// day, in two columns the cards in pairs (each says its day).
  List<Widget> _rows(BeaconsState state, int columns) {
    final views = state.views;
    Widget card(
      pb.BeaconView view, [
      EdgeInsetsGeometry margin = PlanCard.defaultMargin,
    ]) => BeaconRow(
      margin: margin,
      key: ValueKey(view.beacon.beaconId),
      view: view,
      scope: state.selected.name,
      onJoined: _session.refreshAfterWrite,
      onTap: () => unawaited(_push(AppRouter.planPath(view.beacon.beaconId))),
    );
    if (columns == 2) {
      return [
        for (var i = 0; i < views.length; i += 2)
          Row(
            key: ValueKey('plans-row-${views[i].beacon.beaconId}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: card(
                  views[i],
                  const EdgeInsetsDirectional.fromSTEB(16, 6, 7, 6),
                ),
              ),
              Expanded(
                child: i + 1 < views.length
                    ? card(
                        views[i + 1],
                        const EdgeInsetsDirectional.fromSTEB(7, 6, 16, 6),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ];
    }
    final now = DateTime.now();
    String? day;
    return [
      for (final view in views) ...[
        if (formatDayHeading(view.beacon.startAt.toDateTime(), now)
            case final heading when heading != day)
          _DayHeading(day = heading, key: ValueKey('plans-day-$heading')),
        card(view),
      ],
    ];
  }
}

/// "Today, Dec 23" over the cards of that day.
class _DayHeading extends StatelessWidget {
  const _DayHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        2,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// "12 plans in and around Indiranagar", "A few plans ..." under five.
String plansNearText(pb.NearbyCount count, String area) {
  final what = count.few ? 'A few plans' : '${count.plans} plans';
  return '$what in and around $area';
}

/// The Plans list's prompt when location is on but no area is saved.
const kPlansAreaPrompt = 'Choose an area to see plans near you.';
const kPlansChooseArea = 'Choose area';

/// Opens Settings > Location; the list reloads on return (and on the saved
/// area's change, through the cubit's area stream).
Future<void> _chooseArea(BuildContext context, BeaconsCubit cubit) async {
  await context.push(AppRouter.locationSettingsPath);
  if (!cubit.isClosed) unawaited(cubit.refresh());
}

/// The end of a plans list: "Load more", its spinner, or the failed page's
/// message (shared with Explore's Plans tab).
class PlansLoadMore extends StatelessWidget {
  const PlansLoadMore({
    super.key,
    required this.state,
    required this.onLoadMore,
  });

  final BeaconsState state;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                beaconsErrorMessage(state.error!),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          if (state.loadingMore)
            Semantics(
              label: 'Loading more plans',
              child: AppSpinner(size: AppIconSize.lg),
            )
          else
            AppPillButton(
              label: 'Load more',
              variant: AppButtonVariant.text,
              onPressed: onLoadMore,
            ),
        ],
      ),
    );
  }
}
