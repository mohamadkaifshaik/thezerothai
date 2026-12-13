import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../posts/data/posts_repository.dart';
import '../data/post_history_repository.dart';
import 'bloc/post_history_cubit.dart';
import 'engagement_error_messages.dart';
import 'widgets/history_post_list.dart';
import 'widgets/saved_phone.dart';

/// Empty list: a heading and one line of guidance (our own wording). It says
/// the list stays on this device and how many posts it keeps.
const kOpenedPostsEmptyTitle = 'No history yet';
const kOpenedPostsEmptyBody =
    'Posts you open are listed here, on this device only. Dzeroth keeps your '
    '100 most recent.';

/// The History tab of `/bookmarks` (`bookmark_history`): the posts this
/// device recorded as opened, newest first, as live post cards.
///
/// - Created the first time the tab is selected. Reads are local until the
///   rows are drawn: one `GetPost` per stored id, no list RPC.
/// - A post that is gone or withheld drops out (and out of the stored list).
/// - "Clear history" asks first, then wipes this account's rows on the
///   device.
/// - Display only: the rows come from [PostHistoryCubit].
class OpenedPostsTab extends StatelessWidget {
  const OpenedPostsTab({super.key, required this.uid, this.phoneCubit});

  /// The signed-in account whose history this shows.
  final String uid;
  final PostHistoryCubit? phoneCubit;

  @override
  Widget build(BuildContext context) {
    if (phoneCubit case final cubit?) {
      return BlocProvider.value(
        value: cubit,
        child: const _OpenedPostsView(phone: true),
      );
    }
    return BlocProvider<PostHistoryCubit>(
      create: (context) => PostHistoryCubit(
        history: context.read<PostHistoryRepository>(),
        posts: context.read<PostsRepository>(),
        uid: uid,
      )..load(),
      child: const _OpenedPostsView(),
    );
  }
}

Future<bool> confirmClearPostHistory(BuildContext context) async =>
    await showAppMaterialDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text(
          'This removes the posts you opened from this device. The posts '
          'themselves are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    ) ==
    true;

class _OpenedPostsView extends StatelessWidget {
  const _OpenedPostsView({this.phone = false});

  final bool phone;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PostHistoryCubit, PostHistoryState>(
      builder: (context, state) {
        final cubit = context.read<PostHistoryCubit>();
        final empty = const AppEmptyView(
          icon: Icons.history,
          title: kOpenedPostsEmptyTitle,
          subtitle: kOpenedPostsEmptyBody,
        );
        final hasRows = state.items.isNotEmpty;
        return HistoryPostList(
          rows: state.items,
          loading: state.status == PostHistoryStatus.loading,
          loadingMore: false,
          hasMore: false,
          error: state.status == PostHistoryStatus.error ? state.error : null,
          rowKeyPrefix: 'opened',
          withheldAction: WithheldAction.removeBookmark,
          loadingLabel: 'Loading history',
          noticeMessage: (error) => listNoticeMessage(error, noun: 'history'),
          empty: phone
              ? const SavedPhoneEmpty(
                  title: kOpenedPostsEmptyTitle,
                  body: kOpenedPostsEmptyBody,
                )
              : empty,
          unavailable: empty,
          savedPhone: phone,
          openedAt: state.openedAt,
          onRemoveOpened: phone ? (id) => unawaited(cubit.remove(id)) : null,
          header: phone
              ? const SavedPhoneHint('Posts you opened on this device.')
              : hasRows
              ? Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () async {
                      if (await confirmClearPostHistory(context) &&
                          !cubit.isClosed) {
                        await cubit.clear();
                      }
                    },
                    child: const Text('Clear history'),
                  ),
                )
              : null,
          onRefresh: cubit.load,
          onLoadMore: () {},
          onReload: () => cubit.load(),
          onRetryNotice: () => cubit.load(),
        );
      },
    );
  }
}
