import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_fab.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../data/beacons_repository.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacons_state.dart' show BeaconsLoad;
import 'bloc/my_beacons_cubit.dart';
import 'bloc/my_beacons_state.dart';
import 'widgets/shared/refresh_on_resume.dart';
import 'widgets/cards/beacon_row.dart';
import 'widgets/shared/plan_skeletons.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// `/plans/mine` (R39): the caller's plans, Upcoming or Past, by role (R12:
/// the designs' role pills and compact rows with the viewer's part in the
/// eyebrow, "ORGANISING · COFFEE").
///
/// In band B of the tablet layout a row opens the plan with `go`: `/plans/:id`
/// there is the list–detail with the all-plans list beside it. Everywhere else
/// it is pushed, as before.
class MyBeaconsScreen extends StatefulWidget {
  const MyBeaconsScreen({super.key});

  @override
  State<MyBeaconsScreen> createState() => _MyBeaconsScreenState();
}

class _MyBeaconsScreenState extends State<MyBeaconsScreen> {
  late final MyBeaconsCubit _cubit =
      MyBeaconsCubit(repository: context.read<BeaconsRepository>())..select(
        role: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
            ? pb.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER
            : pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL,
      );
  int _requestCountRevision = 0;

  static const _roles = [
    (pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL, 'All'),
    (pb.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER, 'Organising'),
    (pb.MyBeaconsRole.MY_BEACONS_ROLE_PARTICIPANT, 'Joined'),
  ];

  @override
  void dispose() {
    _cubit.close();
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
    setState(() => _requestCountRevision++);
    return _cubit.load();
  }

  Future<void> _open(String id, {bool requests = false}) async {
    final geometry = ShellGeometry.maybeOf(context);
    if (!requests &&
        geometry != null &&
        geometry.tablet &&
        geometry.band == ShellBand.expanded) {
      context.go(AppRouter.planPath(id));
      return;
    }
    await context.push(
      requests ? AppRouter.planPeoplePath(id) : AppRouter.planPath(id),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => RefreshOnResume(
    onRefresh: () => unawaited(_refresh()),
    child: Builder(builder: _content),
  );

  Widget _content(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final light = Theme.of(context).brightness == Brightness.light;
    return ShellFab(
      action: ShellFabAction(
        tooltip: 'New plan',
        icon: Icons.add,
        dzIcon: DzIcons.planAdd,
        dzIconSize: 26,
        onPressed: () => context.push(AppRouter.planNewPath),
      ),
      child: Scaffold(
        backgroundColor: !wide && light ? AppPalette.pearl : null,
        body: SafeArea(
          // The floating bar overlays the page: the scroll view runs behind
          // it and ends with the bar's inset.
          bottom: false,
          child: AppMainColumn(
            showVerticalBorders: wide,
            child: BlocBuilder<MyBeaconsCubit, MyBeaconsState>(
              bloc: _cubit,
              builder: (context, state) {
                final tabs = AppTabBar(
                  tabs: const [
                    AppTab(label: 'Upcoming'),
                    AppTab(label: 'Past'),
                  ],
                  selectedIndex:
                      state.window == pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST
                      ? 1
                      : 0,
                  equalWidth: true,
                  semanticLabel: 'When',
                  onChanged: (i) => _cubit.select(
                    window: i == 1
                        ? pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST
                        : pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
                  ),
                );
                final roles = Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Semantics(
                      container: true,
                      explicitChildNodes: true,
                      label: 'Role',
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final (role, label) in _roles)
                            AppFilterPill(
                              label: label,
                              selected: state.role == role,
                              onPressed: () => _cubit.select(role: role),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
                return Column(
                  children: [
                    AppBackHeader(
                      title: 'My plans',
                      onBack: _back,
                      verticalPadding: wide ? AppSpacing.sm : 14,
                      dividerColor: !wide && light
                          ? AppPalette.lightContainerHighest
                          : null,
                      titleContent: wide
                          ? null
                          : Text(
                              'My plans',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.dzTitle(Theme.of(context))
                                  .copyWith(
                                    fontVariations: const [
                                      FontVariation(
                                        'opsz',
                                        AppTypeTokens.opszText,
                                      ),
                                    ],
                                  ),
                            ),
                      leading: wide
                          ? null
                          : SizedBox(
                              width: 50,
                              height: 48,
                              child: IconButton(
                                tooltip: 'Back',
                                onPressed: _back,
                                icon: DzIcon(
                                  DzIcons.back,
                                  size: 22,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ),
                    ),
                    if (wide) ...[
                      roles,
                      tabs,
                    ] else ...[
                      const SizedBox(height: 14),
                      AppTabBar(
                        segmented: true,
                        compactSegments: true,
                        equalWidth: true,
                        semanticLabel: 'Plan groups',
                        tabs: const [
                          AppTab(label: 'Organising'),
                          AppTab(label: 'Joined'),
                          AppTab(label: 'Past'),
                        ],
                        selectedIndex:
                            state.window ==
                                pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST
                            ? 2
                            : state.role ==
                                  pb.MyBeaconsRole.MY_BEACONS_ROLE_PARTICIPANT
                            ? 1
                            : 0,
                        onChanged: (i) => _cubit.select(
                          window: i == 2
                              ? pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST
                              : pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
                          role: switch (i) {
                            0 => pb.MyBeaconsRole.MY_BEACONS_ROLE_ORGANISER,
                            1 => pb.MyBeaconsRole.MY_BEACONS_ROLE_PARTICIPANT,
                            _ => pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL,
                          },
                        ),
                      ),
                    ],
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _refresh,
                        child: _body(state, phone: !wide),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(MyBeaconsState state, {required bool phone}) {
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
          return _scrollable(
            const AppEmptyView(
              icon: Icons.event_outlined,
              title: 'Nothing here yet',
              subtitle: 'Plans you organise or join show up here.',
            ),
          );
        }
        return ScrollPrefetchListener(
          enabled: state.hasMore && !state.loadingMore,
          onPrefetch: _cubit.loadMore,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: phone
                ? EdgeInsets.only(
                    top: 6,
                    bottom: MediaQuery.paddingOf(context).bottom + 18,
                  )
                : null,
            itemCount: state.views.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == state.views.length) {
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: state.loadingMore
                      ? const Center(
                          child: SizedBox(
                            width: AppIconSize.lg,
                            height: AppIconSize.lg,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : TextButton(
                          onPressed: _cubit.loadMore,
                          child: const Text('Load more'),
                        ),
                );
              }
              final view = state.views[i];
              final id = view.beacon.beaconId;
              return BeaconRow(
                key: ValueKey(id),
                view: view,
                compact: true,
                onTap: () => _open(id),
                past: state.window == pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST,
                requestCountRevision: _requestCountRevision,
                onRequests: () => _open(id, requests: true),
              );
            },
          ),
        );
    }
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
