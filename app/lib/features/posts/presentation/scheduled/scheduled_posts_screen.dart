import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/scroll/scroll_constants.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ScheduledPostStatus;
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../data/posts_repository.dart';
import '../../domain/posts_feature_flag.dart';
import 'scheduled_posts_cubit.dart';
import 'scheduled_posts_state.dart';
import '../post_error_messages.dart';
import 'cancel_scheduled_dialog.dart';
import 'edit_scheduled_post.dart';
import 'scheduled_post_row.dart';
import '../shared/unsent_post_layout.dart';

/// "Nothing scheduled" with its one line of guidance. Heading over a muted
/// body, left aligned near the top, no illustration (X's empty Scheduled
/// tab); our own wording.
const kScheduledEmptyTitle = 'Nothing scheduled';
const kScheduledEmptyBody = 'Schedule a post and it will show up here.';
const _scheduledHint = 'Posts go out at their scheduled time.';

/// Shown instead of the list when the server answers FEATURE_DISABLED
/// (scheduling is switched off for everyone): same layout as the empty state,
/// no Retry (pull down to check again).
const kScheduledUnavailableBody = 'Please check back later.';

/// The Post now confirmation.
const kPostNowTitle = 'Post this now?';
const kPostNowMessage =
    'It goes out right away instead of at its scheduled time.';

/// `/scheduled`: the caller's PENDING and
/// FAILED scheduled posts, oldest first. Cancel a pending one (after a
/// confirmation) or dismiss a failed one; a failed post is never rescheduled.
/// Reached from Settings, the composer's Schedule dialog and the "View" action
/// of the schedule toast. The route needs only the `posts` flag (listing and cancelling
/// need `scheduled_posts` only "not globally off"); the entry points in Settings and the composer show only
/// with both flags.
class ScheduledPostsScreen extends StatelessWidget {
  const ScheduledPostsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ScheduledPostsCubit>(
      create: (context) => ScheduledPostsCubit(
        repository: context.read<PostsRepository>(),
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
      )..load(),
      child: const _ScheduledPostsView(),
    );
  }
}

/// The Scheduled screen: header and [ScheduledPostsBody].
class _ScheduledPostsView extends StatelessWidget {
  const _ScheduledPostsView();

  /// Back to where the user came from; with no history (a deep link) to
  /// Settings.
  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.settingsPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: 'Scheduled posts',
                onBack: () => _back(context),
                titleContent: const _ScheduledTitle(),
              ),
              const Expanded(child: ScheduledPostsBody()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Scheduled list without a Scaffold or header: the
/// Scheduled screen puts a back header over it and the Drafts screen puts it
/// under its Scheduled tab. Needs a [ScheduledPostsCubit] above it; owns its
/// one scroll view (refresh, paging, Cancel / Dismiss).
class ScheduledPostsBody extends StatefulWidget {
  const ScheduledPostsBody({
    super.key,
    this.inUnsentPosts = false,
    this.selecting = false,
  });

  final bool inUnsentPosts;
  final bool selecting;

  @override
  State<ScheduledPostsBody> createState() => _ScheduledPostsBodyState();
}

class _ScheduledPostsBodyState extends State<ScheduledPostsBody> {
  final ScrollController _controller = ScrollController();
  final Set<String> _selected = {};
  bool _cancelling = false;

  @override
  void didUpdateWidget(covariant ScheduledPostsBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.selecting) _selected.clear();
  }

  bool _pending(pb.ScheduledPost item) =>
      item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_PENDING;

  void _toggleSelection(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  Future<void> _cancelSelected(
    ScheduledPostsCubit cubit,
    List<pb.ScheduledPost> selected,
  ) async {
    final count = selected.length;
    final confirmed = count == 1
        ? await showCancelScheduledDialog(context)
        : await showAppAlertConfirm(
            context,
            title: 'Cancel $count scheduled posts?',
            message: 'These posts will not be sent.',
            confirmLabel: 'Cancel posts',
            destructive: true,
          );
    if (!confirmed || !mounted || !widget.selecting || _cancelling) return;
    setState(() => _cancelling = true);
    var cancelled = 0;
    var alreadySent = 0;
    AppException? error;
    for (final item in selected) {
      if (cubit.isClosed) break;
      final result = await cubit.remove(item);
      switch (result.outcome) {
        case ScheduledRemovalOutcome.done:
        case ScheduledRemovalOutcome.noLongerScheduled:
          cancelled++;
          _selected.remove(item.scheduledId);
        case ScheduledRemovalOutcome.tooLate:
          alreadySent++;
          _selected.remove(item.scheduledId);
        case ScheduledRemovalOutcome.failed:
          error = result.error;
      }
    }
    if (!mounted) return;
    setState(() => _cancelling = false);
    showAppSnack(
      context,
      [
        if (cancelled > 0)
          cancelled == 1
              ? 'Scheduled post cancelled.'
              : '$cancelled scheduled posts cancelled.',
        if (alreadySent > 0)
          alreadySent == 1
              ? 'One selected post was already sent.'
              : '$alreadySent selected posts were already sent.',
        if (error != null) cancelScheduledErrorMessage(error, dismiss: false),
      ].join(' '),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= kPrefetchFraction * position.maxScrollExtent) {
      unawaited(context.read<ScheduledPostsCubit>().loadMore());
    }
  }

  /// Cancel (after a confirmation) or Dismiss (no confirmation: nothing is
  /// lost) of [item].
  Future<void> _remove(pb.ScheduledPost item) async {
    final failed =
        item.status == ScheduledPostStatus.SCHEDULED_POST_STATUS_FAILED;
    final cubit = context.read<ScheduledPostsCubit>();
    if (!failed) {
      final confirmed = await showCancelScheduledDialog(context);
      if (!confirmed || !mounted) return;
    }
    final result = await cubit.remove(item);
    if (!mounted) return;
    switch (result.outcome) {
      case ScheduledRemovalOutcome.done:
      // Only Post now answers this; a cancel of a gone item is `done`.
      case ScheduledRemovalOutcome.noLongerScheduled:
        if (!failed) showAppSnack(context, 'Scheduled post cancelled.');
      case ScheduledRemovalOutcome.tooLate:
        showAppSnack(context, 'That post was already sent.');
      case ScheduledRemovalOutcome.failed:
        showAppSnack(
          context,
          cancelScheduledErrorMessage(result.error!, dismiss: failed),
        );
    }
  }

  /// Post now, after a confirmation: the post goes out at once instead of
  /// at its time.
  Future<void> _postNow(pb.ScheduledPost item) async {
    final cubit = context.read<ScheduledPostsCubit>();
    final confirmed = await showAppAlertConfirm(
      context,
      title: kPostNowTitle,
      message: kPostNowMessage,
      confirmLabel: 'Post now',
    );
    if (!confirmed || !mounted) return;
    final result = await cubit.postNow(item);
    if (!mounted) return;
    switch (result.outcome) {
      case ScheduledRemovalOutcome.done:
      case ScheduledRemovalOutcome.tooLate:
        showAppSnack(context, 'Your post is out.');
      case ScheduledRemovalOutcome.noLongerScheduled:
        showAppSnack(context, 'That post is no longer scheduled.');
      case ScheduledRemovalOutcome.failed:
        showAppSnack(context, postNowScheduledErrorMessage(result.error!));
    }
  }

  /// The editor; it closes itself once the save is answered.
  Future<void> _edit(pb.ScheduledPost item) async {
    final cubit = context.read<ScheduledPostsCubit>();
    final outcome = await showEditScheduledPost(
      context,
      item: item,
      onSave: ({text, publishAt}) =>
          cubit.edit(item, text: text, publishAt: publishAt),
    );
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case ScheduledEditOutcome.saved:
        showAppSnack(context, 'Scheduled post updated.');
      case ScheduledEditOutcome.tooLate:
        showAppSnack(context, 'That post was already sent.');
      case ScheduledEditOutcome.noLongerScheduled:
        showAppSnack(context, 'That post is no longer scheduled.');
      case ScheduledEditOutcome.failed:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ScheduledPostsCubit>();
    // Edit and Post now need scheduling on for this caller; Cancel and
    // Dismiss only need the list (the route's own rule).
    final canAct = isFeatureEnabled(context, kFeatureScheduledPosts);
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    return BlocBuilder<ScheduledPostsCubit, ScheduledPostsState>(
      builder: (context, state) {
        final scroll = RefreshIndicator(
          onRefresh: cubit.refresh,
          child: CustomScrollView(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (widget.inUnsentPosts)
                SliverToBoxAdapter(
                  child: UnsentHint(
                    canAct
                        ? '$_scheduledHint Post now to send one early.'
                        : _scheduledHint,
                  ),
                ),
              if (state.notice != null &&
                  (!cubit.noticeFromPaging || state.items.isEmpty))
                SliverToBoxAdapter(child: _notice(state, cubit)),
              ..._body(state, cubit, canAct: canAct, wide: wide),
            ],
          ),
        );
        if (!widget.inUnsentPosts) return scroll;
        final pending = state.items.where(_pending).toList();
        final selected = pending
            .where((item) => _selected.contains(item.scheduledId))
            .toList();
        final allSelected =
            pending.isNotEmpty && pending.length == selected.length;
        return Column(
          children: [
            Expanded(child: scroll),
            if (widget.selecting)
              UnsentSelectionBar(
                allSelected: allSelected,
                count: selected.length,
                onSelectAll: _cancelling || pending.isEmpty
                    ? null
                    : () => setState(() {
                        _selected.clear();
                        if (!allSelected) {
                          _selected.addAll(
                            pending.map((item) => item.scheduledId),
                          );
                        }
                      }),
                onDelete: _cancelling
                    ? null
                    : () => _cancelSelected(cubit, selected),
              ),
          ],
        );
      },
    );
  }

  Widget _notice(ScheduledPostsState state, ScheduledPostsCubit cubit) {
    return AppNoticeBanner(
      message: scheduledListNoticeMessage(state.notice!),
      onRetry: noticeCanRetry(state.notice!) ? cubit.retry : null,
    );
  }

  List<Widget> _body(
    ScheduledPostsState state,
    ScheduledPostsCubit cubit, {
    required bool canAct,
    required bool wide,
  }) {
    switch (state.status) {
      case ScheduledPostsStatus.loading:
        return const [
          SliverToBoxAdapter(
            child: PostListSkeleton(
              rows: 4,
              mediaEvery: 0,
              semanticsLabel: 'Loading scheduled posts',
            ),
          ),
        ];
      case ScheduledPostsStatus.error:
        if (state.error is FeatureDisabledException) {
          return const [
            SliverToBoxAdapter(
              child: HeadlineMessage(
                title: kScheduledUnavailableTitle,
                body: kScheduledUnavailableBody,
              ),
            ),
          ];
        }
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: AppErrorView(error: state.error!, onRetry: cubit.load),
          ),
        ];
      case ScheduledPostsStatus.ready:
      case ScheduledPostsStatus.loadingMore:
        if (state.items.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: widget.inUnsentPosts
                  ? const UnsentEmpty(
                      title: kScheduledEmptyTitle,
                      body: kScheduledEmptyBody,
                    )
                  : const HeadlineMessage(
                      title: kScheduledEmptyTitle,
                      body: kScheduledEmptyBody,
                    ),
            ),
          ];
        }
        return [
          SliverPadding(
            padding: widget.inUnsentPosts
                ? EdgeInsets.zero
                : wide
                ? const EdgeInsets.symmetric(
                    vertical: AppScheduledLayout.wideCardGap / 2,
                  )
                : const EdgeInsets.symmetric(
                    horizontal: AppScheduledLayout.phoneListPaddingH,
                    vertical: AppScheduledLayout.phoneListPaddingV,
                  ),
            sliver: SliverList.builder(
              itemCount: state.items.length,
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                final index = state.items.indexWhere(
                  (i) => 'scheduled-${i.scheduledId}' == key.value,
                );
                return index < 0 ? null : index;
              },
              itemBuilder: (context, index) {
                final item = state.items[index];
                final key = ValueKey('scheduled-${item.scheduledId}');
                if (widget.inUnsentPosts) {
                  final pending = _pending(item);
                  return UnsentScheduledRow(
                    key: key,
                    item: item,
                    selected: widget.selecting && pending
                        ? _selected.contains(item.scheduledId)
                        : null,
                    onSelect: widget.selecting && pending && !_cancelling
                        ? () => _toggleSelection(item.scheduledId)
                        : null,
                    onEdit: canAct && pending && !widget.selecting
                        ? () => _edit(item)
                        : null,
                    onPostNow: canAct && pending && !_cancelling
                        ? () => _postNow(item)
                        : null,
                    onDismiss: !pending && !widget.selecting
                        ? () => _remove(item)
                        : null,
                  );
                }
                return Padding(
                  key: key,
                  padding: EdgeInsets.only(
                    top: wide || index == 0
                        ? 0
                        : AppScheduledLayout.phoneCardGap,
                  ),
                  child: ScheduledPostRow(
                    item: item,
                    wide: wide,
                    onRemove: () => _remove(item),
                    onEdit: canAct ? () => _edit(item) : null,
                    onPostNow: canAct ? () => _postNow(item) : null,
                  ),
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: state.status == ScheduledPostsStatus.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Center(
                      child: SizedBox(
                        width: AppIconSize.md,
                        height: AppIconSize.md,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : state.notice != null && cubit.noticeFromPaging
                ? _notice(state, cubit)
                : const SizedBox(height: AppSpacing.lg),
          ),
        ];
    }
  }
}

/// "Scheduled posts" over the count of what is loaded ("2 posts"; "20+
/// posts" while more pages exist), as in the Scheduled mocks. The count
/// shows only once the list is in.
class _ScheduledTitle extends StatelessWidget {
  const _ScheduledTitle();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<ScheduledPostsCubit>().state;
    final ready =
        state.status == ScheduledPostsStatus.ready ||
        state.status == ScheduledPostsStatus.loadingMore;
    final count = state.items.length;
    final more = state.hasMore ? '+' : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Scheduled posts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge,
          ),
        ),
        if (ready && count > 0)
          Text(
            '$count$more ${count == 1 && more.isEmpty ? 'post' : 'posts'}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
