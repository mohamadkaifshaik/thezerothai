import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_section_header.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../graph/data/graph_repository.dart';
import '../data/beacons_repository.dart';
import 'beacons_error_messages.dart';
import 'bloc/beacon_people_cubit.dart';
import 'bloc/beacon_people_state.dart';
import 'bloc/plans_session.dart';
import 'widgets/detail/participant_row.dart';

/// `/plans/:id/people` (R38): who is going, and for the organiser the
/// requests with their notes and the controls (Accept; Decline, Decline and
/// block; Remove). One GetBeacon tells whether the viewer manages the plan.
///
/// A completed accept, decline or remove reads the plan again so the counts
/// follow. On phones the organiser sees the Requests screen.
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
  bool? _showRequests;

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
    final confirmed = await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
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
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: retryBlockFor == null
                ? const Duration(seconds: 4)
                : const Duration(seconds: 30),
            action: retryBlockFor == null
                ? null
                : SnackBarAction(
                    label: 'Retry block',
                    onPressed: () => _requests?.retryBlock(retryBlockFor),
                  ),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final manages = _view?.viewer.canManage ?? false;
    final plan = _view?.beacon;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final phoneOrganiser = phone && manages;
    final showRequests = manages && (_showRequests ?? phone);
    final requestsIndex = phone ? 0 : 1;
    final requests = _requests;
    // The service counts seats beyond the organiser. The phone roster
    // includes the organiser, so its count and capacity each include one more.
    final goingCount = (plan?.acceptedCount ?? 0) + (phoneOrganiser ? 1 : 0);
    final Widget tabs = manages && requests != null
        ? BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
            bloc: requests,
            buildWhen: (a, b) =>
                a.status != b.status ||
                a.rows.length != b.rows.length ||
                a.hasMore != b.hasMore,
            builder: (context, state) {
              final going = AppTab(label: 'Going · $goingCount');
              final pending = AppTab(
                label: state.status == PeopleLoad.ready
                    ? 'Requests · ${state.rows.length}${state.hasMore ? '+' : ''}'
                    : 'Requests',
              );
              return AppTabBar(
                segmented: phoneOrganiser,
                compactSegments: phoneOrganiser,
                tabs: phoneOrganiser ? [pending, going] : [going, pending],
                selectedIndex: showRequests ? requestsIndex : 1 - requestsIndex,
                equalWidth: true,
                semanticLabel: phoneOrganiser ? 'Plan people' : 'People lists',
                onChanged: (i) {
                  final selectedRequests = i == requestsIndex;
                  setState(() => _showRequests = selectedRequests);
                  // The other tab may have changed under an action here.
                  (selectedRequests ? requests : _going).load();
                },
              );
            },
          )
        : const AppSectionHeader(title: 'Going');
    final retries = requests == null
        ? null
        : BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
            bloc: requests,
            buildWhen: (a, b) =>
                a.pendingBlocks != b.pendingBlocks ||
                a.busyUserId != b.busyUserId,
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
    final phoneLead = phoneOrganiser && plan != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: _RequestsSummary(
                  key: const ValueKey('plan-people-summary'),
                  plan: plan,
                  goingCount: goingCount,
                ),
              ),
              tabs,
              ?retries,
            ],
          )
        : null;
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the scroll view runs behind
        // it and ends with the bar's inset.
        bottom: false,
        child: AppMainColumn(
          child: MultiBlocListener(
            listeners: [
              BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                bloc: _going,
                listenWhen: (a, b) =>
                    b.actionError != null && a.actionError != b.actionError,
                listener: (_, state) => _say(state.actionError!),
              ),
              BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                bloc: _going,
                listenWhen: _actionDone,
                listener: (_, _) => _refreshView(),
              ),
              if (requests != null)
                BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                  bloc: requests,
                  listenWhen: _actionDone,
                  listener: (_, _) => _refreshView(),
                ),
              if (requests != null)
                BlocListener<BeaconPeopleCubit, BeaconPeopleState>(
                  bloc: requests,
                  listenWhen: (a, b) =>
                      b.actionError != null && a.actionError != b.actionError,
                  listener: (_, state) => _say(
                    state.actionError!,
                    retryBlockFor: state.retryBlockUserId,
                  ),
                ),
            ],
            child: Column(
              children: [
                if (phoneOrganiser)
                  _RequestsHeader(onBack: _back)
                else ...[
                  AppBackHeader(
                    title: 'People',
                    subtitle: plan?.title,
                    onBack: _back,
                  ),
                  if (_view case final view?)
                    _PeopleSummary(
                      view: view,
                      requests: manages ? requests : null,
                      showNote: _mayList,
                    ),
                  tabs,
                  ?retries,
                ],
                Expanded(
                  child: _error != null
                      ? Center(
                          child: AppEmptyView(
                            icon: Icons.error_outline,
                            title: beaconsErrorMessage(_error!),
                          ),
                        )
                      : _view == null
                      ? const SingleChildScrollView(
                          primary: false,
                          child: UserListSkeleton(),
                        )
                      : !_mayList
                      ? const Center(
                          child: AppEmptyView(
                            icon: Icons.lock_outline,
                            title:
                                'Only people who are going can see this list.',
                          ),
                        )
                      : showRequests && requests != null
                      ? _List(
                          cubit: requests,
                          empty: 'No requests yet',
                          header: phoneLead,
                          phoneRequests: phoneOrganiser,
                          showNote: true,
                          trailing: (p) => _requestMenu(p, requests),
                          footer: (p) => _requestActions(p, requests),
                          onTap: _openProfile,
                        )
                      : _List(
                          cubit: _going,
                          empty: 'No one yet',
                          header: phoneLead,
                          organiser: phoneLead == null
                              ? null
                              : pb.Participant(user: plan!.organiser),
                          trailing: manages ? _goingControls : null,
                          onTap: _openProfile,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openProfile(pb.Participant p) {
    if (isUnavailableUserId(p.user.userId)) return;
    context.push(AppRouter.profileByIdPath(p.user.userId));
  }

  /// A request's Decline and Accept, side by side under the row (the
  /// designs' PlanPeople): halves of the row, never cut at large text.
  Widget _requestActions(pb.Participant p, BeaconPeopleCubit requests) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final size = phone ? AppButtonSize.planRequest : AppButtonSize.regular;
    final busy = requests.state.busyUserId != null;
    final busyHere = requests.state.busyUserId == p.user.userId;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppPillButton(
            label: 'Decline',
            size: size,
            variant: AppButtonVariant.outline,
            onPressed: busy ? null : () => _decline(p, block: false),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: AppPillButton(
            label: 'Accept',
            size: size,
            variant: phone ? AppButtonVariant.navy : AppButtonVariant.primary,
            busy: busyHere,
            busySemanticsLabel: 'Accepting',
            onPressed: busy ? null : () => requests.accept(p.user.userId),
          ),
        ),
      ],
    );
  }

  /// "Decline and block" (the request's menu; with no blocking, no menu).
  /// Decline itself is the pill under the row, so it is not repeated here.
  Widget? _requestMenu(pb.Participant p, BeaconPeopleCubit requests) {
    if (context.read<GraphRepository?>() == null) return null;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return PopupMenuButton<String>(
      tooltip: 'Request options',
      icon: phone
          ? Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Icon(
                Icons.more_horiz,
                size: 18,
                color: context.appColors.text2,
              ),
            )
          : const Icon(Icons.more_horiz),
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

class _RequestsHeader extends StatelessWidget {
  const _RequestsHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => AppBackHeader(
    title: 'Requests',
    titleContent: const Text(
      'Requests',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: AppFonts.body,
        fontSize: AppFontSize.pageTitle,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
    ),
    onBack: onBack,
    leading: Padding(
      padding: const EdgeInsetsDirectional.only(start: 2),
      child: IconButton(
        tooltip: 'Back',
        icon: Icon(
          Icons.chevron_left,
          size: 22,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: onBack,
      ),
    ),
    verticalPadding: 14,
    dividerColor: Theme.of(context).brightness == Brightness.light
        ? AppPalette.lightContainerHighest
        : context.appColors.hairline,
  );
}

class _RequestsSummary extends StatelessWidget {
  const _RequestsSummary({
    super.key,
    required this.plan,
    required this.goingCount,
  });

  final pb.Beacon plan;
  final int goingCount;

  @override
  Widget build(BuildContext context) {
    final start = plan.startAt.toDateTime().toLocal();
    final locale = Localizations.localeOf(context).toString();
    final time = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(locale).format(start)
        : (start.minute == 0 ? DateFormat.j(locale) : DateFormat.jm(locale))
              .format(start);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppPalette.navy,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'You’re organising',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.small,
                height: 16 / 13,
                color: AppPalette.mutedOnDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              plan.title,
              style: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.title,
                height: 20 / 17,
                fontWeight: FontWeight.w800,
                color: AppPalette.white,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SummaryChip(
                  label:
                      "${DateFormat('EEE d MMM', locale).format(start)} · $time",
                ),
                _SummaryChip(
                  label: '$goingCount/${plan.openSpots + 1} going',
                  highlighted: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: highlighted ? AppPalette.phoneNavSelection : AppPalette.navy2,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppFontSize.small,
          height: 16 / 13,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
          color: highlighted ? AppPalette.tealElectric : AppPalette.white,
        ),
      ),
    ),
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

class _List extends StatelessWidget {
  const _List({
    required this.cubit,
    required this.empty,
    required this.onTap,
    this.showNote = false,
    this.trailing,
    this.footer,
    this.header,
    this.phoneRequests = false,
    this.organiser,
  });

  final BeaconPeopleCubit cubit;
  final String empty;
  final bool showNote;
  final Widget? Function(pb.Participant)? trailing;
  final Widget Function(pb.Participant)? footer;
  final void Function(pb.Participant) onTap;
  final Widget? header;
  final bool phoneRequests;
  final pb.Participant? organiser;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
      bloc: cubit,
      builder: (context, state) {
        final organiser = this.organiser;
        final noRows = state.rows.isEmpty && !state.hasMore;
        final errorView = state.status == PeopleLoad.error
            ? AppEmptyView(
                icon: Icons.error_outline,
                title: beaconsErrorMessage(state.error!),
                action: AppPillButton(
                  label: 'Retry',
                  compact: true,
                  onPressed: cubit.load,
                ),
              )
            : null;
        if (header == null) {
          if (errorView != null) return Center(child: errorView);
          if (state.status == PeopleLoad.ready && noRows) {
            return Center(
              child: AppEmptyView(icon: Icons.people_outline, title: empty),
            );
          }
        }
        final slivers = switch (state.status) {
          PeopleLoad.loading => const [
            SliverToBoxAdapter(child: UserListSkeleton()),
          ],
          PeopleLoad.error => [SliverToBoxAdapter(child: errorView)],
          PeopleLoad.ready => [
            if (organiser != null)
              SliverToBoxAdapter(
                child: ParticipantRow(
                  participant: organiser,
                  rosterRole: 'Organiser',
                ),
              ),
            if (phoneRequests && noRows)
              const SliverToBoxAdapter(child: _NoRequests()),
            SliverList.builder(
              itemCount: state.rows.length,
              itemBuilder: (context, i) {
                final p = state.rows[i];
                return ParticipantRow(
                  key: ValueKey(p.user.userId),
                  participant: p,
                  showNote: showNote,
                  phoneRequest: phoneRequests,
                  rosterRole: organiser == null ? null : 'Going',
                  onTap: () => onTap(p),
                  trailing: trailing?.call(p),
                  footer: footer?.call(p),
                );
              },
            ),
            if (state.hasMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: state.loadingMore
                      ? const Center(
                          child: SizedBox(
                            width: AppIconSize.lg,
                            height: AppIconSize.lg,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : Center(
                          child: TextButton(
                            onPressed: cubit.loadMore,
                            child: const Text('Load more'),
                          ),
                        ),
                ),
              ),
          ],
        };
        return RefreshIndicator(
          onRefresh: cubit.load,
          child: ScrollPrefetchListener(
            enabled: state.hasMore && !state.loadingMore,
            onPrefetch: cubit.loadMore,
            child: CustomScrollView(
              key: PageStorageKey(cubit),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (header case final header?)
                  SliverToBoxAdapter(child: header),
                ...slivers,
                if (header != null)
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        );
      },
    );
  }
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

/// The plan's counts under the People header (the desktop PlanPeople's side
/// box, at every width: going, requests, open spots, and who may see the
/// list). Requests are the organiser's only, counted from the loaded Requests
/// list ("20+" while more pages exist); there is no count on the wire.
class _PeopleSummary extends StatelessWidget {
  const _PeopleSummary({
    required this.view,
    required this.requests,
    required this.showNote,
  });

  final pb.BeaconView view;
  final BeaconPeopleCubit? requests;
  final bool showNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final countsStyle = theme.textTheme.bodyMedium;
    final b = view.beacon;
    final open = (b.openSpots - b.acceptedCount).clamp(0, b.openSpots);
    String counts(String? requested) => [
      '${b.acceptedCount} going',
      ?requested,
      open == 1 ? '1 open spot' : '$open open spots',
    ].join(' · ');
    final requests = this.requests;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        key: const ValueKey('plan-people-summary'),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.smd,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (requests == null)
              Text(counts(null), style: countsStyle)
            else
              BlocBuilder<BeaconPeopleCubit, BeaconPeopleState>(
                bloc: requests,
                buildWhen: (a, c) =>
                    a.status != c.status ||
                    a.rows.length != c.rows.length ||
                    a.hasMore != c.hasMore,
                builder: (context, state) {
                  final requested = state.status != PeopleLoad.ready
                      ? null
                      : '${state.rows.length}${state.hasMore ? '+' : ''} '
                            '${state.rows.length == 1 && !state.hasMore ? 'request' : 'requests'}';
                  return Text(counts(requested), style: countsStyle);
                },
              ),
            if (showNote) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                kPeopleListNote,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Who may see the Going list (the design's PlanPeople note).
const kPeopleListNote = 'Only people who are going can see the Going list.';
