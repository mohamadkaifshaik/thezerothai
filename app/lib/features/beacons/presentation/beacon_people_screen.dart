import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../graph/data/graph_repository.dart';
import '../data/beacons_repository.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacon_people_cubit.dart';
import 'bloc/beacon_people_state.dart';
import 'bloc/plans_session.dart';
import 'widgets/detail/participant_row.dart';
import '../../../core/widgets/shell/context_pane.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../shared/widgets/post/menus/post_share_menu.dart'
    show targetRectOf;
import '../../../shared/widgets/primitives/display/app_seats.dart'
    show kAppSeatsMax;
import '../domain/beacon_labels.dart';
import 'widgets/detail/plan_seats_card.dart';
import 'widgets/detail/plan_share.dart';

/// `/plans/:id/people` (R38): who is going, and for the organiser the
/// requests with their notes and the controls (Accept; Decline, Decline and
/// block; Remove). One GetBeacon tells whether the viewer manages the plan.
///
/// A completed accept, decline or remove reads the plan again so the seats
/// follow. Where there is room the people going stand beside the requests;
/// elsewhere a switch picks one of the two.
class BeaconPeopleScreen extends StatefulWidget {
  const BeaconPeopleScreen({super.key, required this.beaconId});

  final String beaconId;

  @override
  State<BeaconPeopleScreen> createState() => _BeaconPeopleScreenState();
}

class _BeaconPeopleScreenState extends State<BeaconPeopleScreen> {
  late final BeaconsRepository _repository = context.read<BeaconsRepository>();
  late final BeaconPeopleCubit _going;
  BeaconPeopleCubit? _requests;
  pb.BeaconView? _view;
  AppException? _error;

  /// The organiser and accepted participants may read the list (the proto's
  /// ListParticipants); anyone else is told so without a failing read.
  bool _mayList = false;

  /// Where one list shows at a time: the requests first.
  bool _showRequests = true;

  @override
  void initState() {
    super.initState();
    final graph = context.read<GraphRepository?>();
    _going = BeaconPeopleCubit(
      repository: _repository,
      beaconId: widget.beaconId,
      filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
      graph: graph,
    );
    _loadView(graph);
  }

  Future<void> _loadView(GraphRepository? graph) async {
    try {
      final view = await _repository.getBeacon(widget.beaconId);
      if (!mounted) return;
      setState(() {
        _view = view;
        _mayList =
            view.viewer.canManage ||
            view.viewer.participantState ==
                pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED;
        if (_mayList) _going.load();
        if (view.viewer.canManage && _requests == null) {
          _requests = BeaconPeopleCubit(
            repository: _repository,
            beaconId: widget.beaconId,
            filter: pb.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED,
            graph: graph,
            pendingBlocks: context.read<PlansSession?>()?.pendingBlocks,
          )..load();
        }
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  /// The counts after an action: one GetBeacon; a failure keeps the last
  /// view (the lists themselves already reloaded).
  Future<void> _refreshView() async {
    try {
      final view = await _repository.getBeacon(widget.beaconId);
      if (mounted) setState(() => _view = view);
    } on AppException {
      return;
    }
  }

  /// An accept, decline or remove that went through.
  static bool _actionDone(BeaconPeopleState a, BeaconPeopleState b) =>
      a.busyUserId != null && b.busyUserId == null && b.actionError == null;

  @override
  void dispose() {
    _going.close();
    _requests?.close();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.planPath(widget.beaconId));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final confirmed = await showAppAlertConfirm(
      context,
      title: title,
      message: body,
      confirmLabel: action,
      destructive: true,
    );
    return confirmed && mounted;
  }

  Future<void> _decline(pb.Participant p, {required bool block}) async {
    final handle = p.user.handle;
    final ok = block
        ? await _confirm(
            title: 'Decline and block @$handle?',
            body: "They won't see your plans or profile.",
            action: 'Decline and block',
          )
        : await _confirm(
            title: "Decline @$handle's request?",
            body: 'They can ask again later.',
            action: 'Decline',
          );
    if (!ok) return;
    final requests = _requests!;
    await (block
        ? requests.declineAndBlock(p.user.userId)
        : requests.decline(p.user.userId));
  }

  Future<void> _remove(pb.Participant p) async {
    if (!await _confirm(
      title: 'Remove @${p.user.handle}?',
      body: 'Their seat opens up for someone else.',
      action: 'Remove',
    )) {
      return;
    }
    await _going.remove(p.user.userId);
  }

  void _say(String text, {String? retryBlockFor}) =>
      ScaffoldMessenger.of(context).showAppSnack(
        text,
        duration: retryBlockFor == null
            ? const Duration(seconds: 4)
            : const Duration(seconds: 30),
        action: retryBlockFor == null
            ? null
            : SnackBarAction(
                label: 'Retry block',
                onPressed: () => _requests?.retryBlock(retryBlockFor),
              ),
      );

  /// The narrowest page with the people going beside the requests.
  static const double _besideMin = 760;
  static const double _side = 340;

  @override
  Widget build(BuildContext context) {
    final plan = _view?.beacon;
    final requests = _requests;
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind
        // it and ends with the bar's inset.
        bottom: false,
        child: MultiBlocListener(
          listeners: [
            for (final list in [_going, ?requests]) ...[
              BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                bloc: list,
                listenWhen: (a, b) =>
                    b.actionError != null && a.actionError != b.actionError,
                listener: (_, state) => _say(
                  state.actionError!,
                  retryBlockFor: state.retryBlockUserId,
                ),
              ),
              BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                bloc: list,
                listenWhen: _actionDone,
                listener: (_, _) {
                  _refreshView();
                  // Someone accepted stands among the people going at once.
                  if (list == requests) _going.load();
                },
              ),
            ],
          ],
          child: Column(
            children: [
              AppBackHeader(
                title: plan?.title ?? 'People',
                titleMaxLines: null,
                subtitle: plan == null
                    ? null
                    : planWhenText(
                        plan.startAt.toDateTime().toLocal(),
                        use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
                      ),
                onBack: _back,
              ),
              Expanded(child: _content()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    if (_error case final error?) {
      return Center(
        child: AppEmptyView(
          icon: Icons.error_outline,
          title: beaconsErrorMessage(error),
        ),
      );
    }
    final view = _view;
    if (view == null) {
      return const SingleChildScrollView(
        primary: false,
        child: UserListSkeleton(),
      );
    }
    if (!_mayList) {
      return const Center(
        child: AppEmptyView(
          icon: Icons.lock_outline,
          title: 'Only people who are going can see this list.',
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final beside = box.maxWidth >= _besideMin;
        final inset = beside
            ? 0.0
            : ShellGeometry.readableInset(context, box.maxWidth);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _main(
                view,
                beside: beside,
                margin: EdgeInsets.symmetric(horizontal: AppSpacing.md + inset),
              ),
            ),
            if (beside)
              SizedBox(
                width: _side + AppSpacing.md,
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    0,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                  ).add(shellBottomInsets(context)),
                  child: _sideColumn(view),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _main(
    pb.BeaconView view, {
    required bool beside,
    required EdgeInsets margin,
  }) {
    final requests = _requests;
    final showRequests = requests != null && (beside || _showRequests);
    final heading = Theme.of(context).textTheme.titleMedium;
    return _PeopleList(
      cubit: showRequests ? requests : _going,
      margin: margin,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: margin.copyWith(
              top: AppSpacing.md,
              bottom: AppSpacing.smd,
            ),
            child: _seats(view),
          ),
          if (requests == null || beside)
            Padding(
              padding: margin,
              child: Semantics(
                header: true,
                child: Text(
                  requests == null ? 'Going' : 'Requests',
                  style: heading?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            )
          else
            Padding(
              // The switch brings a side margin of its own.
              padding: margin - const EdgeInsets.symmetric(horizontal: 16),
              child: _switch(view.beacon, requests),
            ),
          if (requests != null) _pendingBlocks(requests),
          const SizedBox(height: AppSpacing.smd),
        ],
      ),
      footer: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'People who aren’t going can’t see who is.',
          style: AppTextStyles.dzMeta(Theme.of(context)),
        ),
      ),
      empty: showRequests ? const _NoRequests() : null,
      before: showRequests ? null : _organiser(view),
      row: showRequests
          ? (p) => Padding(
              key: ValueKey(p.user.userId),
              padding: const EdgeInsets.only(bottom: AppSpacing.smd),
              child: PlanRequestCard(
                participant: p,
                onTap: () => _openProfile(p),
                menu: _requestMenu(p, requests),
                actions: _requestActions(p, requests, view.beacon),
              ),
            )
          : _goingRow,
    );
  }

  /// The seats, filling as requests are accepted, and how many asked.
  Widget _seats(pb.BeaconView view) {
    Widget card({String? asked, bool anyone = false}) =>
        BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
          bloc: _going,
          buildWhen: (a, b) => a.rows != b.rows,
          builder: (context, state) => PlanSeatsCard(
            beacon: view.beacon,
            faces: state.rows.take(kAppSeatsMax - 1).toList(),
            asked: asked,
            lines: [
              if (anyone && _full(view.beacon))
                'You can accept again when a spot opens or you add one.',
            ],
          ),
        );
    final requests = _requests;
    if (requests == null) return card();
    return BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
      bloc: requests,
      buildWhen: (a, b) => a.status != b.status || a.rows != b.rows,
      builder: (context, state) {
        final count = state.rows.length;
        return card(
          asked: state.status != PeopleLoad.ready || count == 0
              ? null
              : count == 1 && !state.hasMore
              ? '1 person asked'
              : '$count${state.hasMore ? '+' : ''} people asked',
          anyone: count > 0,
        );
      },
    );
  }

  static bool _full(pb.Beacon plan) => plan.acceptedCount >= plan.openSpots;

  Widget _switch(pb.Beacon plan, BeaconPeopleCubit requests) =>
      BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
        bloc: requests,
        buildWhen: (a, b) =>
            a.status != b.status ||
            a.rows.length != b.rows.length ||
            a.hasMore != b.hasMore,
        builder: (context, state) => AppTabBar(
          segmented: true,
          compactSegments: true,
          equalWidth: true,
          semanticLabel: 'Plan people',
          tabs: [
            AppTab(
              label: state.status == PeopleLoad.ready
                  ? 'Requests, ${state.rows.length}${state.hasMore ? '+' : ''}'
                  : 'Requests',
            ),
            // The organiser is one of the people going.
            AppTab(label: 'Going, ${plan.acceptedCount + 1}'),
          ],
          selectedIndex: _showRequests ? 0 : 1,
          onChanged: (i) {
            setState(() => _showRequests = i == 0);
            // The other list may have changed under an action here.
            (_showRequests ? requests : _going).load();
          },
        ),
      );

  Widget _pendingBlocks(BeaconPeopleCubit requests) =>
      BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
        bloc: requests,
        buildWhen: (a, b) =>
            a.pendingBlocks != b.pendingBlocks || a.busyUserId != b.busyUserId,
        builder: (context, state) => Column(
          children: [
            for (final e in state.pendingBlocks.entries)
              _PendingBlockRow(
                handle: e.value,
                busy: state.busyUserId != null,
                onRetry: () => requests.retryBlock(e.key),
              ),
          ],
        ),
      );

  Widget _organiser(pb.BeaconView view) {
    final organiser = pb.Participant(user: view.beacon.organiser);
    return ParticipantRow(
      participant: organiser,
      detail: view.viewer.canManage ? 'Organiser, you' : 'Organiser',
      onTap: () => _openProfile(organiser),
    );
  }

  Widget _goingRow(pb.Participant p) => ParticipantRow(
    key: ValueKey(p.user.userId),
    participant: p,
    onTap: () => _openProfile(p),
    trailing: _requests == null ? null : _goingControls(p),
  );

  Widget _sideColumn(pb.BeaconView view) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_requests != null)
        ContextPaneCard(
          title: 'Going',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
              bloc: _going,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _organiser(view),
                  for (final p in state.rows) _goingRow(p),
                  if (state.error case final error?)
                    AppNoticeBanner(
                      message: beaconsErrorMessage(error),
                      onRetry: _going.load,
                    )
                  else if (state.hasMore)
                    AppPillButton(
                      label: 'Show more',
                      variant: AppButtonVariant.text,
                      compact: true,
                      onPressed: state.loadingMore ? null : _going.loadMore,
                    ),
                ],
              ),
            ),
          ),
        ),
      _share(view),
    ],
  );

  /// "Share this plan", while a spot would stay open after everyone who asked.
  Widget _share(pb.BeaconView view) {
    if (view.beacon.status != pb.BeaconStatus.BEACON_STATUS_OPEN ||
        planShareOptions(context, view) == null) {
      return const SizedBox.shrink();
    }
    final open = view.beacon.openSpots - view.beacon.acceptedCount;
    Widget card(int asked) {
      final left = open - asked;
      if (left <= 0) return const SizedBox.shrink();
      final spots = left == 1 ? '1 spot' : '$left spots';
      final stays = left == 1 ? 'stays' : 'stay';
      return ContextPaneCard(
        title: 'Share this plan',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              Text(switch (asked) {
                0 => '$spots ${left == 1 ? 'is' : 'are'} still open.',
                1 => '$spots $stays open if you accept this request.',
                2 => '$spots $stays open if you accept both.',
                _ => '$spots $stays open if you accept everyone.',
              }),
              Builder(
                builder: (context) => AppPillButton(
                  label: 'Share plan',
                  icon: Icons.ios_share,
                  variant: AppButtonVariant.outline,
                  compact: true,
                  stretch: true,
                  onPressed: () => showPlanShareMenu(
                    context,
                    view,
                    anchor: targetRectOf(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final requests = _requests;
    if (requests == null) return card(0);
    return BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
      bloc: requests,
      builder: (context, state) =>
          state.status != PeopleLoad.ready || state.hasMore
          ? const SizedBox.shrink()
          : card(state.rows.length),
    );
  }

  void _openProfile(pb.Participant p) {
    if (isUnavailableUserId(p.user.userId)) return;
    context.push(AppRouter.profileByIdPath(p.user.userId));
  }

  /// A request's Decline and Accept, halves of the card, never cut at large
  /// text. A full plan has nothing to accept into.
  Widget _requestActions(
    pb.Participant p,
    BeaconPeopleCubit requests,
    pb.Beacon plan,
  ) {
    final busy = requests.state.busyUserId != null;
    final busyHere = requests.state.busyUserId == p.user.userId;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppPillButton(
            label: 'Decline',
            variant: AppButtonVariant.outline,
            compact: true,
            stretch: true,
            onPressed: busy ? null : () => _decline(p, block: false),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: AppPillButton(
            label: 'Accept',
            variant: AppButtonVariant.navy,
            compact: true,
            stretch: true,
            busy: busyHere,
            busySemanticsLabel: 'Accepting',
            onPressed: busy || _full(plan)
                ? null
                : () => requests.accept(p.user.userId),
          ),
        ),
      ],
    );
  }

  /// "Decline and block" (the request's menu; with no blocking, no menu).
  /// Decline itself is the pill under the row, so it is not repeated here.
  Widget? _requestMenu(pb.Participant p, BeaconPeopleCubit requests) {
    if (context.read<GraphRepository?>() == null) return null;
    return PopupMenuButton<String>(
      tooltip: 'Request options',
      icon: const Icon(Icons.more_horiz),
      enabled: requests.state.busyUserId == null,
      onSelected: (_) => _decline(p, block: true),
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'block',
          child: AppMenuItemRow(icon: Icons.block, label: 'Decline and block'),
        ),
      ],
    );
  }

  Widget _goingControls(pb.Participant p) => PopupMenuButton<String>(
    tooltip: 'Participant options',
    icon: const Icon(Icons.more_horiz),
    enabled: _going.state.busyUserId == null,
    onSelected: (_) => _remove(p),
    itemBuilder: (context) => const [
      PopupMenuItem(
        value: 'remove',
        child: AppMenuItemRow(
          icon: Icons.person_remove_outlined,
          label: 'Remove',
        ),
      ),
    ],
  );
}

class _NoRequests extends StatelessWidget {
  const _NoRequests();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 48),
      child: Column(
        children: [
          Text(
            'No requests yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'People who ask to join will show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: AppFontSize.label,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// One list of people under [header], loading more as it scrolls.
class _PeopleList extends StatelessWidget {
  const _PeopleList({
    required this.cubit,
    required this.margin,
    required this.header,
    required this.footer,
    required this.row,
    this.before,
    this.empty,
  });

  final BeaconPeopleCubit cubit;
  final EdgeInsets margin;
  final Widget header;
  final Widget footer;
  final Widget Function(pb.Participant) row;

  /// The row before the first (the organiser).
  final Widget? before;

  /// In place of the rows when there are none.
  final Widget? empty;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
        bloc: cubit,
        builder: (context, state) => RefreshIndicator(
          onRefresh: cubit.load,
          child: ScrollPrefetchListener(
            enabled: state.hasMore && !state.loadingMore,
            onPrefetch: cubit.loadMore,
            child: CustomScrollView(
              key: PageStorageKey(cubit),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverPadding(
                  padding: margin,
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      ..._people(state),
                      SliverToBoxAdapter(child: footer),
                    ],
                  ),
                ),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        ),
      );

  List<Widget> _people(BeaconPeopleState state) => switch (state.status) {
    PeopleLoad.loading => const [SliverToBoxAdapter(child: UserListSkeleton())],
    PeopleLoad.error => [
      SliverToBoxAdapter(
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
    ],
    PeopleLoad.ready => [
      if (before case final before?) SliverToBoxAdapter(child: before),
      if (state.rows.isEmpty && !state.hasMore)
        if (empty case final empty?) SliverToBoxAdapter(child: empty),
      SliverList.builder(
        itemCount: state.rows.length,
        itemBuilder: (context, i) => row(state.rows[i]),
      ),
      if (state.hasMore)
        SliverToBoxAdapter(
          child: Center(
            child: state.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: AppSpinner(size: AppIconSize.lg),
                  )
                : AppPillButton(
                    label: 'Load more',
                    variant: AppButtonVariant.text,
                    onPressed: cubit.loadMore,
                  ),
          ),
        ),
    ],
  };
}

/// Stays while a declined person is still unblocked, so the retry outlives
/// the snackbar.
class _PendingBlockRow extends StatelessWidget {
  const _PendingBlockRow({
    required this.handle,
    required this.busy,
    required this.onRetry,
  });

  final String handle;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final who = handle.isEmpty ? 'this person' : '@$handle';
    // The designs' status banner: the shared notice with its 48 dp Retry
    // (none while an action is in flight).
    return AppNoticeBanner(
      message: 'Blocking $who failed.',
      onRetry: busy ? null : onRetry,
    );
  }
}
