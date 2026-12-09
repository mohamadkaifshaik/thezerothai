import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/drafts_repository.dart';
import '../../data/posts_repository.dart';
import 'drafts_cubit.dart';
import '../scheduled/scheduled_posts_cubit.dart';
import '../scheduled/scheduled_posts_screen.dart';
import 'draft_dialogs.dart';
import 'draft_row.dart';
import '../shared/unsent_post_layout.dart';

const kDraftsEmptyTitle = 'No unsent posts';
const kDraftsEmptyBody = 'Save a post from the composer and it will wait here.';

/// Retention note on the Unsent tab (L-5): drafts are device-local and
/// expire 30 days after the last edit (`kDraftExpiry`). Scheduled posts are
/// server-side, not drafts, and are not affected.
const kDraftsRetentionNote =
    'Unsent posts are kept on this device for 30 days after you last edit them.';

/// Tab labels.
const kDraftsTabUnsent = 'Drafts';
const kDraftsTabScheduled = 'Scheduled';

/// `/drafts`: the Unsent posts tab (drafts kept on this
/// device, 0 RPCs) and the Scheduled tab. `/scheduled`
/// is an alias that opens the Scheduled tab while `drafts` is on.
///
/// - [scheduledTab] opens on Scheduled.
/// - [pickMode]: the screen was pushed from the composer. Opening a draft then
///   pops with its id, so the composer loads it in place instead of stacking a
///   second composer. Otherwise it opens `/compose?draft=<id>`.
/// - [now] is the clock for the relative times (a test seam).
class DraftsScreen extends StatelessWidget {
  const DraftsScreen({
    super.key,
    this.scheduledTab = false,
    this.pickMode = false,
    this.now,
  });

  final bool scheduledTab;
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
          initialTab: scheduledTab ? 1 : 0,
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
    required this.pickMode,
    required this.now,
  });

  final int initialTab;
  final bool pickMode;
  final DateTime Function() now;

  @override
  State<_DraftsView> createState() => _DraftsViewState();
}

class _DraftsViewState extends State<_DraftsView> {
  late int _tab = widget.initialTab;
  bool _editingScheduled = false;

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  void _selectTab(int index) {
    if (index == _tab) return;
    if (_tab == 0) context.read<DraftsCubit>().editFinished();
    setState(() {
      _tab = index;
      _editingScheduled = false;
    });
  }

  void _open(String draftId) {
    if (widget.pickMode) {
      context.pop(draftId);
    } else {
      context.push(AppRouter.composeDraftPath(draftId));
    }
  }

  Future<void> _deleteSelected() async {
    final cubit = context.read<DraftsCubit>();
    final count = cubit.state.selected.length;
    if (count == 0) return;
    final ok = await showDiscardDraftsDialog(context, count: count);
    if (!ok || !mounted) return;
    final removed = await cubit.deleteSelected();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            removed == 0
                ? "Couldn't delete. Please try again."
                : removed == 1
                ? 'Unsent post discarded.'
                : '$removed unsent posts discarded.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final unsent = _tab == 0;
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.light
          ? AppPalette.pearl
          : null,
      body: SafeArea(
        child: AppMainColumn(
          showVerticalBorders: false,
          child: Column(
            children: [
              if (unsent)
                BlocBuilder<DraftsCubit, DraftsViewState>(
                  buildWhen: (a, b) =>
                      a.editing != b.editing || a.status != b.status,
                  builder: (context, state) => _UnsentHeader(
                    onBack: _back,
                    editing: state.editing,
                    onEdit: state.status != DraftsStatus.ready
                        ? null
                        : state.editing
                        ? context.read<DraftsCubit>().editFinished
                        : context.read<DraftsCubit>().editStarted,
                  ),
                )
              else
                _UnsentHeader(
                  onBack: _back,
                  editing: _editingScheduled,
                  onEdit: () =>
                      setState(() => _editingScheduled = !_editingScheduled),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: AppTabBar(
                  segmented: true,
                  compactSegments: true,
                  tabs: const [
                    AppTab(label: kDraftsTabUnsent),
                    AppTab(label: kDraftsTabScheduled),
                  ],
                  selectedIndex: _tab,
                  onChanged: _selectTab,
                  equalWidth: true,
                  semanticLabel: 'Unsent post types',
                ),
              ),
              Expanded(
                child: unsent
                    ? _UnsentTab(
                        now: widget.now,
                        onOpen: _open,
                        onDelete: _deleteSelected,
                      )
                    : ScheduledPostsBody(
                        inUnsentPosts: true,
                        selecting: _editingScheduled,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnsentHeader extends StatelessWidget {
  const _UnsentHeader({
    required this.onBack,
    required this.editing,
    this.onEdit,
  });

  final VoidCallback onBack;
  final bool editing;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppFullBleed(
          interactive: true,
          child: Padding(
            padding: phone
                ? const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8)
                : const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.sm,
                  ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: colors.onSurface,
                    ),
                    onPressed: onBack,
                    icon: CustomPaint(
                      size: const Size.square(22),
                      painter: _BackChevron(
                        colors.onSurface,
                        Directionality.of(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const Text(
                        'Unsent posts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (onEdit != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        foregroundColor: context.appColors.accentText,
                        textStyle: const TextStyle(
                          fontFamily: AppFonts.body,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: onEdit,
                      child: Text(editing ? 'Done' : 'Edit'),
                    ),
                ],
              ),
            ),
          ),
        ),
        AppFullBleed(
          child: Divider(height: 1, thickness: 1, color: unsentRule(context)),
        ),
      ],
    );
  }
}

class _BackChevron extends CustomPainter {
  const _BackChevron(this.color, this.direction);

  final Color color;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(direction == TextDirection.ltr ? 22 / 24 : -22 / 24, 22 / 24);
    canvas.drawPath(
      Path()
        ..moveTo(3, -6)
        ..lineTo(-3, 0)
        ..lineTo(3, 6),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BackChevron oldDelegate) =>
      oldDelegate.color != color || oldDelegate.direction != direction;
}

class _UnsentTab extends StatelessWidget {
  const _UnsentTab({
    required this.now,
    required this.onOpen,
    required this.onDelete,
  });

  final DateTime Function() now;
  final ValueChanged<String> onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DraftsCubit>();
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
        return Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(
                    child: UnsentHint(kDraftsRetentionNote),
                  ),
                  if (state.drafts.isEmpty)
                    const SliverToBoxAdapter(
                      child: UnsentEmpty(
                        title: kDraftsEmptyTitle,
                        body: kDraftsEmptyBody,
                      ),
                    ),
                  SliverList.builder(
                    itemCount: state.drafts.length,
                    findChildIndexCallback: (key) {
                      if (key is! ValueKey<String>) return null;
                      final index = state.drafts.indexWhere(
                        (d) => 'draft-${d.id}' == key.value,
                      );
                      return index < 0 ? null : index;
                    },
                    itemBuilder: (context, index) {
                      final draft = state.drafts[index];
                      return DraftRow(
                        key: ValueKey('draft-${draft.id}'),
                        draft: draft,
                        now: clock,
                        editing: state.editing,
                        selected: state.selected.contains(draft.id),
                        onTap: () => state.editing
                            ? cubit.toggled(draft.id)
                            : onOpen(draft.id),
                      );
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
              ),
            ),
            if (state.editing)
              UnsentSelectionBar(
                allSelected: state.allSelected,
                count: state.selected.length,
                onSelectAll: state.allSelected
                    ? cubit.clearSelection
                    : cubit.selectAll,
                onDelete: onDelete,
              ),
          ],
        );
      },
    );
  }
}
