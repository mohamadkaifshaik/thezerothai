import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../domain/saved_view.dart';
import 'bloc/post_history_cubit.dart';
import 'engagement_error_messages.dart';
import 'widgets/history_post_list.dart';
import 'widgets/saved_rows.dart';

/// Empty list: a heading and one line of guidance (our own wording). It says
/// the list stays on this device and how many posts it keeps.
const kOpenedPostsEmptyTitle = 'No history yet';
const kOpenedPostsEmptyBody =
    'Posts you open are listed here, on this device only. DZEROTH keeps your '
    '100 most recent.';

/// History on `/bookmarks` (`bookmark_history`): the posts this
/// device recorded as opened, newest first, as live post cards.
///
/// - Created the first time the tab is selected. Reads are local until the
///   rows are drawn: one `GetPost` per stored id, no list RPC.
/// - A post that is gone or withheld drops out (and out of the stored list).
/// - "Clear history" asks first, then wipes this account's rows on the
///   device.
/// - Display only: the rows come from [PostHistoryCubit].
class OpenedPostsTab extends StatelessWidget {
  const OpenedPostsTab({super.key, required this.cubit, this.query = ''});

  /// The signed-in account's history; the screen owns it.
  final PostHistoryCubit cubit;

  /// What the viewer searches for; empty shows every row.
  final String query;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PostHistoryCubit, PostHistoryState>(
      bloc: cubit,
      builder: (context, state) {
        const empty = AppEmptyView(
          icon: DzIcons.clock,
          title: kOpenedPostsEmptyTitle,
          subtitle: kOpenedPostsEmptyBody,
        );
        final wanted = query.trim();
        return HistoryPostList(
          rows: state.items,
          where: wanted.isEmpty ? null : (post) => savedMatches(post, wanted),
          whereKey: wanted,
          noMatch: const SavedNoMatches(),
          loading: state.status == PostHistoryStatus.loading,
          loadingMore: false,
          hasMore: false,
          error: state.status == PostHistoryStatus.error ? state.error : null,
          rowKeyPrefix: 'opened',
          withheldAction: WithheldAction.removeBookmark,
          loadingLabel: 'Loading history',
          noticeMessage: (error) => listNoticeMessage(error, noun: 'history'),
          empty: empty,
          unavailable: empty,
          rowHeader: (view) {
            final id = view.post.postId;
            final openedAt = state.openedAt[id];
            return openedAt == null
                ? const SizedBox.shrink()
                : OpenedPostLine(
                    openedAt: openedAt,
                    onRemove: () => unawaited(cubit.remove(id)),
                  );
          },
          onRefresh: cubit.load,
          onLoadMore: () {},
          onReload: cubit.load,
          onRetryNotice: cubit.load,
        );
      },
    );
  }
}

Future<bool> confirmClearPostHistory(BuildContext context) =>
    showAppAlertConfirm(
      context,
      title: 'Clear history?',
      message:
          'This removes the posts you opened from this device. The posts '
          'themselves are not affected.',
      confirmLabel: 'Clear',
      destructive: true,
    );
