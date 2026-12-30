import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/scroll/scroll_constants.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/display/headline_message.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../data/drafts_repository.dart';
import '../../domain/composer_draft.dart';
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

/// Shown instead of the list when the server answers FEATURE_DISABLED
/// (scheduling is switched off for everyone): same layout as the empty state,
/// no Retry (pull down to check again).
const kScheduledUnavailableBody = 'Please check back later.';

/// The Post now confirmation.
const kPostNowTitle = 'Post this now?';
const kPostNowMessage =
    'It goes out right away instead of at its scheduled time.';

/// The confirmation before a failed post that still has its text is dismissed:
/// unlike any other failed post, there is something to lose.
const kDismissKeptTextTitle = 'Dismiss this post?';
const kDismissKeptTextMessage =
    "Its text will be deleted. This can't be undone.";

/// Save as draft with no room left: the oldest draft is never dropped for it.
const kDraftsFullMessage =
    'You have $kMaxDrafts drafts, the most this device keeps. Delete one, '
    'then save this post.';

/// The caller's PENDING and FAILED scheduled posts: the failed first, then by
/// day, oldest first. Cancel a pending one (after a confirmation) or dismiss a
/// failed one; a failed post is never rescheduled. Needs a
/// [ScheduledPostsCubit] above it; owns its one scroll view (refresh, paging)
/// and, with [selecting], the bar that cancels several.
class ScheduledPostsList extends StatefulWidget {
  const ScheduledPostsList({
    super.key,
    this.selecting = false,
    this.now = DateTime.now,
  });

  final bool selecting;

  /// The clock behind "Today" and "Tomorrow" (a test seam).
  final DateTime Function() now;

  @override
  State<ScheduledPostsList> createState() => _ScheduledPostsListState();
}

class _ScheduledPostsListState extends State<ScheduledPostsList> {
  final ScrollController _controller = ScrollController();
  final Set<String> _selected = {};
  bool _cancelling = false;

  @override
  void didUpdateWidget(covariant ScheduledPostsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.selecting) _selected.clear();
  }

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

  /// Puts the text the server kept for [item] into the drafts of this device,
  /// and only then dismisses it. The draft has the item's own id, so a second
  /// try after a failed dismiss neither doubles it nor undoes an edit made to
  /// it meanwhile.
  Future<void> _saveAsDraft(pb.ScheduledPost item) async {
    final drafts = context.read<DraftsRepository>();
    final report = context.read<UnexpectedErrorReporter>();
    final uid = context.read<AuthBloc>().state.user?.uid;
    if (uid == null) return;
    String? problem;
    try {
      await drafts.purgeExpired(uid);
      if (await drafts.read(uid, item.scheduledId) == null) {
        if (await drafts.count(uid) >= kMaxDrafts) {
          problem = kDraftsFullMessage;
        } else {
          final now = DateTime.now();
          final saved = await drafts.upsert(
            ComposerDraft(
              id: item.scheduledId,
              uid: uid,
              text: item.text,
              createdAt: now,
              updatedAt: now,
            ),
          );
          // Signed out meanwhile: nothing was written, so keep the row.
          if (saved == DraftSaveResult.skipped) return;
        }
      }
    } catch (error, stack) {
      report(error, stack);
      problem = "Couldn't save that draft. Please try again.";
    }
    if (!mounted) return;
    if (problem != null) {
      showAppSnack(context, problem);
      return;
    }
    final result = await context.read<ScheduledPostsCubit>().remove(item);
    if (!mounted) return;
    showAppSnack(
      context,
      result.outcome == ScheduledRemovalOutcome.failed
          ? 'Saved to drafts. ${cancelScheduledErrorMessage(result.error!, dismiss: true)}'
          : 'Saved to drafts.',
    );
  }

  /// Where drafts are off there is nowhere to save it, but the words are still
  /// the person's.
  Future<void> _copyText(pb.ScheduledPost item) async {
    await Clipboard.setData(ClipboardData(text: item.text));
    if (mounted) showAppSnack(context, 'Text copied.');
  }

  /// Cancel (after a confirmation) or Dismiss (no confirmation: nothing is
  /// lost, unless the server kept its text) of [item].
  Future<void> _remove(pb.ScheduledPost item) async {
    final failed = scheduledPostFailed(item);
    final cubit = context.read<ScheduledPostsCubit>();
    if (!failed) {
      final confirmed = await showCancelScheduledDialog(context);
      if (!confirmed || !mounted) return;
    } else if (scheduledPostKeptText(item)) {
      final confirmed = await showAppAlertConfirm(
        context,
        title: kDismissKeptTextTitle,
        message: kDismissKeptTextMessage,
        confirmLabel: 'Dismiss',
        destructive: true,
      );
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
    final draftsOn = isFeatureEnabled(context, kFeatureDrafts);
    return BlocBuilder<ScheduledPostsCubit, ScheduledPostsState>(
      builder: (context, state) {
        final scroll = RefreshIndicator(
          onRefresh: cubit.refresh,
          child: CustomScrollView(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (state.notice != null &&
                  (!cubit.noticeFromPaging || state.items.isEmpty))
                SliverToBoxAdapter(child: _notice(state, cubit)),
              ..._body(state, cubit, canAct: canAct, draftsOn: draftsOn),
            ],
          ),
        );
        final pending = [
          for (final item in state.items)
            if (!scheduledPostFailed(item)) item,
        ];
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
    required bool draftsOn,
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
            const SliverToBoxAdapter(
              child: AppEmptyView(
                title: kScheduledEmptyTitle,
                subtitle: kScheduledEmptyBody,
                centered: true,
              ),
            ),
          ];
        }
        final lines = _lines(state.items);
        return [
          SliverList.builder(
            itemCount: lines.length,
            findChildIndexCallback: (key) {
              final index = lines.indexWhere((l) => l.key == key);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) => switch (lines[index]) {
              _Heading(:final key, :final text) => UnsentHeading(
                text,
                key: key,
              ),
              _Row(:final key, :final item) => _row(
                key,
                item,
                canAct: canAct,
                draftsOn: draftsOn,
              ),
            },
          ),
          SliverToBoxAdapter(
            child: state.status == ScheduledPostsStatus.loadingMore
                ? const AppLoadMoreFooter.loading()
                : state.notice != null && cubit.noticeFromPaging
                ? _notice(state, cubit)
                : const SizedBox(height: AppSpacing.lg),
          ),
        ];
    }
  }

  Widget _row(
    Key key,
    pb.ScheduledPost item, {
    required bool canAct,
    required bool draftsOn,
  }) {
    final failed = scheduledPostFailed(item);
    final selecting = widget.selecting && !failed;
    return ScheduledPostRow(
      key: key,
      item: item,
      selected: selecting ? _selected.contains(item.scheduledId) : null,
      onSelect: selecting && !_cancelling
          ? () => _toggleSelection(item.scheduledId)
          : null,
      onRemove: () => _remove(item),
      onEdit: canAct ? () => _edit(item) : null,
      onPostNow: canAct && !_cancelling ? () => _postNow(item) : null,
      onSaveText: () => draftsOn ? _saveAsDraft(item) : _copyText(item),
      saveTextLabel: draftsOn ? 'Save as draft' : 'Copy text',
    );
  }

  /// [items] with a heading over the failed ones and over each day. They come
  /// in the order of their time, so a day is one run.
  List<_Line> _lines(List<pb.ScheduledPost> items) {
    final now = widget.now();
    final failed = [
      for (final item in items)
        if (scheduledPostFailed(item)) item,
    ];
    final lines = <_Line>[
      if (failed.isNotEmpty) const _Heading('Not sent'),
      for (final item in failed) _Row(item),
    ];
    String? day;
    for (final item in items) {
      if (scheduledPostFailed(item)) continue;
      final heading = item.hasPublishAt()
          ? formatDayHeading(item.publishAt.toDateTime(), now)
          : 'Scheduled';
      if (heading != day) lines.add(_Heading(heading));
      day = heading;
      lines.add(_Row(item));
    }
    return lines;
  }
}

sealed class _Line {
  const _Line();

  Key get key;
}

class _Heading extends _Line {
  const _Heading(this.text);

  final String text;

  @override
  Key get key => ValueKey('scheduled-day-$text');
}

class _Row extends _Line {
  const _Row(this.item);

  final pb.ScheduledPost item;

  @override
  Key get key => ValueKey('scheduled-${item.scheduledId}');
}
