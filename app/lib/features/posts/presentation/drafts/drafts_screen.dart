import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../../shared/widgets/post/pending/pending_posts_section.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/drafts_repository.dart';
import '../../domain/composer_draft.dart';
import '../../data/posts_repository.dart';
import '../composer/post_sender.dart';
import 'drafts_cubit.dart';
import '../scheduled/scheduled_posts_cubit.dart';
import '../scheduled/scheduled_posts_list.dart';
import '../scheduled/scheduled_post_row.dart';
import 'draft_dialogs.dart';
import 'draft_row.dart';
import 'pending_posts_cubit.dart';
import '../shared/unsent_post_layout.dart';

const kDraftsEmptyTitle = 'No unsent posts';
const kDraftsEmptyBody = 'Save a post from the composer and it will wait here.';

/// The note that ends the drafts (L-5): drafts are device-local and
/// expire 30 days after the last edit (`kDraftExpiry`). Scheduled posts are
/// server-side, not drafts, and are not affected.
const kDraftsRetentionNote =
    'Unsent posts are kept on this device for 30 days after you last edit them.';

/// Tab labels.
const kDraftsTabUnsent = 'Drafts';
const kDraftsTabScheduled = 'Scheduled';

/// `/drafts`, Unsent posts: what waits on this device (posts that could not be
/// sent, then drafts; 0 RPCs) and, on the second tab, what is scheduled.
/// `/scheduled` opens the second tab.
///
/// - [scheduledTab] opens on Scheduled.
/// - [draftsOn] false (the `drafts` flag is off for this caller): the
///   scheduled posts alone, without the tabs.
/// - [pickMode]: the screen was pushed from the composer. Opening a draft then
///   pops with its id, so the composer loads it in place instead of stacking a
///   second composer. Otherwise it opens `/compose?draft=<id>`.
/// - [now] is the clock for the relative times (a test seam).
class DraftsScreen extends StatelessWidget {
  const DraftsScreen({
    super.key,
    this.scheduledTab = false,
    this.draftsOn = true,
    this.pickMode = false,
    this.now,
  });

  final bool scheduledTab;
  final bool draftsOn;
  final bool pickMode;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<DraftsCubit>(
          create: (context) => DraftsCubit(
            repository: context.read<DraftsRepository>(),
            uid: context.read<AuthBloc>().state.user?.uid,
            onUnexpectedError: context.read<UnexpectedErrorReporter>(),
          ),
        ),
        // Created (and loaded) when the Scheduled tab is first shown: the
        // Unsent tab costs no RPC.
        BlocProvider<ScheduledPostsCubit>(
          create: (context) => ScheduledPostsCubit(
            repository: context.read<PostsRepository>(),
            onUnexpectedError: context.read<UnexpectedErrorReporter>(),
          )..load(),
        ),
      ],
      // Another account on this device never sees these rows.
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (prev, curr) => prev.user?.uid != curr.user?.uid,
        listener: (context, state) =>
            context.read<DraftsCubit>().watchUid(state.user?.uid),
        child: _DraftsView(
          initialTab: scheduledTab || !draftsOn ? 1 : 0,
          draftsOn: draftsOn,
          pickMode: pickMode,
          now: now ?? DateTime.now,
        ),
      ),
    );
  }
}

class _DraftsView extends StatefulWidget {
  const _DraftsView({
    required this.initialTab,
    required this.draftsOn,
    required this.pickMode,
    required this.now,
  });

  final int initialTab;
  final bool draftsOn;
  final bool pickMode;
  final DateTime Function() now;

  @override
  State<_DraftsView> createState() => _DraftsViewState();
}

class _DraftsViewState extends State<_DraftsView> {
  late int _tab = widget.initialTab;
  bool _selectingScheduled = false;
  late bool _scheduledShown = widget.initialTab == 1;

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(widget.draftsOn ? AppRouter.homePath : AppRouter.settingsPath);
    }
  }

  void _selectTab(int index) {
    if (index == _tab) return;
    if (_tab == 0) context.read<DraftsCubit>().editFinished();
    setState(() {
      _tab = index;
      if (index == 1) _scheduledShown = true;
      _selectingScheduled = false;
    });
  }

  void _open(String draftId) {
    if (widget.pickMode) {
      context.pop(draftId);
    } else {
      context.push(AppRouter.composeDraftPath(draftId));
    }
  }

  Future<void> _delete(List<String> ids) async {
    final cubit = context.read<DraftsCubit>();
    if (ids.isEmpty) return;
    final ok = await showDiscardDraftsDialog(context, count: ids.length);
    if (!ok || !mounted) return;
    final removed = await cubit.delete(ids);
    if (!mounted) return;
    showAppSnack(
      context,
      removed == 0
          ? "Couldn't delete. Please try again."
          : removed == 1
          ? 'Unsent post discarded.'
          : '$removed unsent posts discarded.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final unsent = _tab == 0;
    final drafts = _DraftsTabRows.of(context);
    final drafted = context.select(
      (DraftsCubit c) => c.state.status == DraftsStatus.ready,
    );
    final selectingDrafts = context.select((DraftsCubit c) => c.state.editing);
    // Not watched on the Drafts tab: the list is asked for (1 RPC) when its
    // own tab is first shown, and its number is known only then.
    final scheduled = _scheduledShown
        ? context.watch<ScheduledPostsCubit>().state
        : null;
    return Scaffold(
      body: SafeArea(
        child: AppMainColumn(
          showVerticalBorders: false,
          child: Column(
            children: [
              if (unsent)
                _Header(
                  title: 'Unsent posts',
                  onBack: _back,
                  selecting: selectingDrafts,
                  onSelect: drafted && drafts.drafts.isNotEmpty
                      ? selectingDrafts
                            ? context.read<DraftsCubit>().editFinished
                            : context.read<DraftsCubit>().editStarted
                      : null,
                )
              else
                _Header(
                  title: widget.draftsOn ? 'Unsent posts' : 'Scheduled posts',
                  onBack: _back,
                  selecting: _selectingScheduled,
                  onSelect:
                      _selectingScheduled ||
                          scheduled!.items.any((i) => !scheduledPostFailed(i))
                      ? () => setState(
                          () => _selectingScheduled = !_selectingScheduled,
                        )
                      : null,
                ),
              if (widget.draftsOn)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
                  child: AppTabBar(
                    segmented: true,
                    compactSegments: true,
                    tabs: [
                      AppTab(
                        label: _counted(
                          kDraftsTabUnsent,
                          drafted ? drafts.count : 0,
                        ),
                      ),
                      AppTab(
                        label: _counted(
                          kDraftsTabScheduled,
                          scheduled?.items.length ?? 0,
                          more: scheduled?.hasMore ?? false,
                        ),
                      ),
                    ],
                    selectedIndex: _tab,
                    onChanged: _selectTab,
                    equalWidth: true,
                    semanticLabel: 'Unsent post types',
                  ),
                ),
              Expanded(
                child: unsent
                    ? _DraftsTab(
                        rows: drafts,
                        pickMode: widget.pickMode,
                        now: widget.now,
                        onOpen: _open,
                        onDelete: _delete,
                      )
                    : ScheduledPostsList(
                        selecting: _selectingScheduled,
                        now: widget.now,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Drafts, 3"; the word alone with none (or while the number is not known).
  static String _counted(String label, int count, {bool more = false}) =>
      count == 0 ? label : '$label, $count${more ? '+' : ''}';
}

/// What the Drafts tab lists: the posts on their way out that have not gone,
/// then the drafts that are not one of those.
class _DraftsTabRows {
  const _DraftsTabRows({required this.pending, required this.drafts});

  factory _DraftsTabRows.of(BuildContext context) {
    final pending = [
      for (final p
          in context.watch<PendingPostsCubit?>()?.state ??
              const <PendingPost>[])
        if (p.status != PendingPostStatus.posted) p,
    ];
    final sent = {for (final p in pending) ?p.draftId};
    // The failed ones first: they wait for the user.
    return _DraftsTabRows(
      pending: [
        ...pending.where((p) => p.status == PendingPostStatus.failed),
        ...pending.where((p) => p.status != PendingPostStatus.failed),
      ],
      drafts: [
        for (final d in context.watch<DraftsCubit>().state.drafts)
          if (!sent.contains(d.id)) d,
      ],
    );
  }

  final List<PendingPost> pending;
  final List<ComposerDraft> drafts;

  int get count => pending.length + drafts.length;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onBack,
    required this.selecting,
    this.onSelect,
  });

  final String title;
  final VoidCallback onBack;
  final bool selecting;

  /// Null with nothing to select.
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) => AppBackHeader(
    title: title,
    onBack: onBack,
    actions: [
      if (onSelect != null)
        AppPillButton(
          label: selecting ? 'Done' : 'Select',
          variant: AppButtonVariant.text,
          compact: true,
          onPressed: onSelect,
        ),
    ],
  );
}

class _DraftsTab extends StatelessWidget {
  const _DraftsTab({
    required this.rows,
    required this.pickMode,
    required this.now,
    required this.onOpen,
    required this.onDelete,
  });

  final _DraftsTabRows rows;
  final bool pickMode;
  final DateTime Function() now;
  final ValueChanged<String> onOpen;
  final ValueChanged<List<String>> onDelete;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DraftsCubit>();
    final sender = context.read<PostSender?>();
    final drafts = rows.drafts;
    return BlocBuilder<DraftsCubit, DraftsViewState>(
      builder: (context, state) {
        switch (state.status) {
          case DraftsStatus.loading:
            return const SingleChildScrollView(
              physics: NeverScrollableScrollPhysics(),
              child: PostListSkeleton(
                rows: 3,
                mediaEvery: 0,
                semanticsLabel: 'Loading unsent posts',
              ),
            );
          case DraftsStatus.error:
            return AppErrorView(
              error: const UnknownApiException(
                "Your unsent posts couldn't be loaded.",
              ),
              onRetry: cubit.retry,
            );
          case DraftsStatus.ready:
            break;
        }
        final clock = now();
        final allSelected =
            drafts.isNotEmpty &&
            drafts.every((d) => state.selected.contains(d.id));
        return Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  if (rows.count == 0)
                    const SliverToBoxAdapter(
                      child: AppEmptyView(
                        title: kDraftsEmptyTitle,
                        subtitle: kDraftsEmptyBody,
                        centered: true,
                      ),
                    ),
                  SliverList.list(
                    children: [
                      for (final p in rows.pending)
                        PendingUnsentRow(
                          key: ValueKey('pending-${p.localId}'),
                          post: p,
                          onRetry: sender == null
                              ? null
                              : () => unawaited(sender.retry(p.localId)),
                          onEdit: sender == null || pickMode
                              ? null
                              : () => unawaited(
                                  editPendingPost(context, sender, p),
                                ),
                          onDismiss: sender == null
                              ? null
                              : () => unawaited(sender.release(p.localId)),
                          onVerify: sender == null
                              ? null
                              : () => verifyForPendingPost(context, p),
                        ),
                    ],
                  ),
                  SliverList.builder(
                    itemCount: drafts.length,
                    findChildIndexCallback: (key) {
                      final index = drafts.indexWhere(
                        (d) => ValueKey('draft-${d.id}') == key,
                      );
                      return index < 0 ? null : index;
                    },
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      return DraftRow(
                        key: ValueKey('draft-${draft.id}'),
                        draft: draft,
                        now: clock,
                        editing: state.editing,
                        selected: state.selected.contains(draft.id),
                        onTap: () => state.editing
                            ? cubit.toggled(draft.id)
                            : onOpen(draft.id),
                        onDelete: () => onDelete([draft.id]),
                      );
                    },
                  ),
                  const SliverToBoxAdapter(
                    child: UnsentNote(kDraftsRetentionNote),
                  ),
                ],
              ),
            ),
            if (state.editing)
              UnsentSelectionBar(
                allSelected: allSelected,
                count: state.selected.length,
                onSelectAll: allSelected
                    ? cubit.clearSelection
                    : () => cubit.selectAll(drafts.map((d) => d.id)),
                onDelete: () => onDelete(state.selected.toList()),
              ),
          ],
        );
      },
    );
  }
}
