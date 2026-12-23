import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../core/widgets/scroll/scroll_constants.dart';
import '../../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/media/media_prefetch.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/post/card/post_card.dart';
import '../../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../../shared/widgets/post/gates/protected_post_box.dart';
import '../../../moderation/domain/reports_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../settings/presentation/bloc/data_usage_cubit.dart';
import '../../domain/engagement_entry.dart';
import '../../domain/engagement_feature_flag.dart';
import '../bloc/bookmarks_cubit.dart';
import '../bloc/engagement_cubit.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../core/session/user_ids.dart';

/// The footer button of a list whose automatic paging is paused.
const kShowMoreResultsLabel = 'Show more results';

/// The scrolling list of one History tab (/): live
/// [PostCard] rows over a `CustomScrollView` with pull to refresh, a skeleton
/// while the first page loads, the error / not-available / empty states, a
/// banner for a failed refresh or page, and prefetching of the next page.
/// Display only: the Bookmarks and Likes tabs map their cubit's state onto it
/// and own everything else (the snackbars, the cubit).
///
/// - A scroll past [kPrefetchFraction] calls [onLoadMore]; so does every
///   rebuild whose rows do not fill the screen (a short page: there is nothing
///   to scroll), once laid out. The cubit guards concurrent calls.
/// - A failed refresh sits on top; a failed next page ([noticeFromPaging]) at
///   the end of the list, where the user is. The banner's Retry exists unless
///   a retry cannot help (`noticeCanRetry`).
/// - A row has a stable `ValueKey('<rowKeyPrefix>-<target id>')`, so a row
///   keeps its identity across a refresh and an unlike.
/// - [endNote] replaces the plain space under the last row once there is no
///   next page.
/// - [onShowMore], when set, pauses automatic paging: neither a scroll nor a
///   short screen calls [onLoadMore], and the footer offers a "Show more
///   results" button that calls [onShowMore] instead.
/// - [where] narrows the rows on the device (a chip or a search of Saved). A
///   narrowed list asks by itself for at most [_blindPages] pages that bring
///   no match, then offers the same button: a rare kind would otherwise read
///   everything the viewer ever saved.
class HistoryPostList extends StatefulWidget {
  const HistoryPostList({
    super.key,
    required this.rows,
    required this.loading,
    required this.loadingMore,
    required this.hasMore,
    required this.rowKeyPrefix,
    required this.loadingLabel,
    required this.noticeMessage,
    required this.empty,
    required this.unavailable,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onReload,
    required this.onRetryNotice,
    required this.withheldAction,
    this.error,
    this.notice,
    this.noticeFromPaging = false,
    this.bookmarkEnabled,
    this.endNote,
    this.header,
    this.rowHeader,
    this.where,
    this.whereKey,
    this.noMatch,
    this.resultRow,
    this.onShowMore,
  });

  /// The rows to draw, newest first.
  final List<pb.PostView> rows;

  /// The first page is on its way: the skeleton.
  final bool loading;

  /// A next page is on its way: the spinner under the rows.
  final bool loadingMore;

  /// More pages exist. With no row yet, the next page is on its way and the
  /// list does not claim to be empty.
  final bool hasMore;

  /// Why the first page failed; [unavailable] when it is a
  /// [FeatureDisabledException].
  final AppException? error;

  /// A refresh or page failed while rows are on screen.
  final AppException? notice;

  /// The failure behind [notice] was a next page.
  final bool noticeFromPaging;

  final String rowKeyPrefix;
  final String loadingLabel;

  /// The words of the banner for an error.
  final String Function(AppException error) noticeMessage;

  /// Shown when the list ends with no row.
  final Widget empty;

  /// Shown instead of the list when the feature is switched off for everyone.
  final Widget unavailable;

  /// Under the last row when there is no next page; null: plain space.
  final Widget? endNote;

  /// Above everything but the refresh notice, in every state (the search
  /// results' people preview); null: nothing.
  final Widget? header;

  /// Above a row's card (when it was opened); null: nothing.
  final Widget Function(pb.PostView view)? rowHeader;

  /// The rows to show of [rows]; null shows them all. [whereKey] tells one
  /// narrowing from the next, and [noMatch] is what the list says when it
  /// ends with rows of which none match.
  final bool Function(pb.PostView view)? where;
  final Object? whereKey;
  final Widget? noMatch;

  /// An alternate presentation for an available post, with the same detail
  /// navigation and stable row identity as the standard card.
  final Widget Function(pb.PostView view, VoidCallback onOpen)? resultRow;

  /// Whether the card shows the bookmark icon: null follows the `bookmarks`
  /// flag, true always (the Bookmarks tab: a caller dropped from the allowlist
  /// can still remove what they saved).
  final bool? bookmarkEnabled;

  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;

  /// Set while automatic paging is paused (more pages exist but the last ones
  /// added nothing): the footer's button; null: paging is automatic.
  final VoidCallback? onShowMore;

  /// The error view's Retry (the first page again).
  final VoidCallback onReload;

  /// The banner's Retry.
  final VoidCallback onRetryNotice;

  /// What a withheld row (`PostView.withheld`) offers: Unlike on the
  /// Likes tab, Remove bookmark on the Bookmarks tab.
  final WithheldAction withheldAction;

  @override
  State<HistoryPostList> createState() => _HistoryPostListState();
}

/// The one action of a withheld History row.
enum WithheldAction {
  /// The Likes tab: `EngagementCubit.setLiked(liked: false)`. Offered with the
  /// `engagement` flag, like the heart on a card.
  unlike('Unlike'),

  /// The Bookmarks tab: `BookmarksCubit.setBookmarked(saved: false)`. Always
  /// offered (a removal works while the flag is not globally off).
  removeBookmark('Remove from Saved');

  const WithheldAction(this.label);

  final String label;

  bool offered(bool engagementEnabled) =>
      this == removeBookmark || engagementEnabled;

  void _run(BuildContext context, pb.PostView view) {
    final target = engagementTargetId(view.post);
    if (target.isEmpty) return;
    switch (this) {
      case WithheldAction.unlike:
        unawaited(
          context.read<EngagementCubit>().setLiked(
            target,
            liked: false,
            shown: EngagementEntry.fromView(view),
          ),
        );
      case WithheldAction.removeBookmark:
        unawaited(
          context.read<BookmarksCubit>().setBookmarked(
            target,
            view,
            saved: false,
          ),
        );
    }
  }
}

/// A row of the caller's own Likes or Bookmarks whose post is by a protected
/// author the caller can no longer see: the author in a
/// [ProtectedPostBox] and one action.
class _WithheldRow extends StatelessWidget {
  const _WithheldRow({
    required this.view,
    required this.action,
    required this.engagementEnabled,
  });

  final pb.PostView view;
  final WithheldAction action;
  final bool engagementEnabled;

  @override
  Widget build(BuildContext context) {
    final offered = action.offered(engagementEnabled);
    final handle = view.post.author.handle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.smd,
        AppSpacing.md,
        AppSpacing.smd,
      ),
      child: ProtectedPostBox(
        author: view.post.author,
        actionLabel: offered ? action.label : null,
        actionSemanticLabel: "${action.label}, @$handle's post",
        onAction: offered ? () => action._run(context, view) : null,
      ),
    );
  }
}

class _HistoryPostListState extends State<HistoryPostList> {
  final ScrollController _controller = ScrollController();

  /// How many pages without a match a narrowed list asks for by itself.
  static const int _blindPages = 3;

  /// Pages asked for since a row last matched.
  int _blind = 0;
  late List<pb.PostView> _rows = _matching();

  List<pb.PostView> _matching() {
    final where = widget.where;
    return where == null ? widget.rows : widget.rows.where(where).toList();
  }

  bool get _searched => widget.where != null && _blind >= _blindPages;

  VoidCallback? get _showMore =>
      widget.onShowMore ??
      (_searched
          ? () {
              _blind = 0;
              _ask();
            }
          : null);

  void _ask() {
    if (widget.where != null &&
        widget.hasMore &&
        !widget.loading &&
        !widget.loadingMore) {
      _blind++;
    }
    widget.onLoadMore();
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_maybeLoadMore);
  }

  @override
  void didUpdateWidget(HistoryPostList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = _rows.length;
    _rows = _matching();
    if (widget.whereKey != oldWidget.whereKey) {
      _blind = 0;
      if (_controller.hasClients) _controller.jumpTo(0);
    } else if (_rows.length > before) {
      _blind = 0;
    }
    // After every change of the rows, once laid out: fill a screen the rows
    // do not fill.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_maybeLoadMore)
      ..dispose();
    super.dispose();
  }

  /// Asks for the next page when the user is near the end, or when the rows
  /// do not fill the screen.
  void _maybeLoadMore() {
    if (!mounted || !_controller.hasClients) return;
    // Paused: only the footer's button asks for more.
    if (_showMore != null) return;
    final position = _controller.position;
    final max = position.maxScrollExtent;
    if (max <= 0 || position.pixels >= kPrefetchFraction * max) {
      _ask();
    }
  }

  static String _targetOf(pb.PostView view) => engagementTargetId(view.post);

  String _rowKey(pb.PostView view) =>
      '${widget.rowKeyPrefix}-${_targetOf(view)}';

  @override
  Widget build(BuildContext context) {
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final engagementEnabled = isFeatureEnabled(context, kFeatureEngagement);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    final notice = widget.notice;
    final cacheExtent = scrollCacheExtentFor(context);
    final allowFullImages = context.select<DataUsageCubit?, bool>(
      (cubit) => cubit?.state.feedMayLoadFull ?? true,
    );
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        scrollCacheExtent: cacheExtent,
        slivers: [
          // A failed refresh sits on top; a failed next page at the end of
          // the list, where the user is.
          if (notice != null && (!widget.noticeFromPaging || _rows.isEmpty))
            SliverToBoxAdapter(child: _notice(notice)),
          if (widget.header case final header?)
            SliverToBoxAdapter(child: header),
          ..._body(
            viewerUserId,
            engagementEnabled,
            reportsEnabled,
            allowFullImages,
          ),
          const ShellBottomInsetSliver(),
        ],
      ),
    );
  }

  Widget _notice(AppException notice) {
    return AppNoticeBanner(
      message: widget.noticeMessage(notice),
      onRetry: noticeCanRetry(notice) ? widget.onRetryNotice : null,
    );
  }

  List<Widget> _body(
    String? viewerUserId,
    bool engagementEnabled,
    bool reportsEnabled,
    bool allowFullImages,
  ) {
    if (widget.loading) {
      return [
        SliverToBoxAdapter(
          child: PostListSkeleton(
            rows: 4,
            mediaEvery: 0,
            semanticsLabel: widget.loadingLabel,
          ),
        ),
      ];
    }
    final error = widget.error;
    if (error != null) {
      if (error is FeatureDisabledException) {
        return [SliverToBoxAdapter(child: widget.unavailable)];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: AppErrorView(error: error, onRetry: widget.onReload),
        ),
      ];
    }
    final rows = _rows;
    if (rows.isEmpty) {
      // No row yet but more pages (the server dropped a whole page): the next
      // page is on its way, so no "empty" claim.
      if (widget.hasMore) {
        return [SliverToBoxAdapter(child: _footer(pending: true))];
      }
      final none = widget.rows.isEmpty ? widget.empty : widget.noMatch;
      return [SliverToBoxAdapter(child: none ?? widget.empty)];
    }
    return [
      SliverList.builder(
        itemCount: rows.length,
        findChildIndexCallback: (key) {
          if (key is! ValueKey<String>) return null;
          final index = rows.indexWhere((v) => _rowKey(v) == key.value);
          return index < 0 ? null : index;
        },
        itemBuilder: (context, index) {
          final end = (index + 6).clamp(0, rows.length);
          for (var j = index + 1; j < end; j++) {
            prefetchPostMedia(context, rows[j], includeFull: allowFullImages);
          }
          final view = rows[index];
          // The server withheld this row: its post is by a protected author
          // the caller can no longer see. The box and its one undo
          // action; nothing opens, there is no card and no action row.
          if (view.withheld) {
            return Column(
              key: ValueKey(_rowKey(view)),
              mainAxisSize: MainAxisSize.min,
              children: [
                _WithheldRow(
                  view: view,
                  action: widget.withheldAction,
                  engagementEnabled: engagementEnabled,
                ),
                const Divider(height: 1),
              ],
            );
          }
          final resultRow = widget.resultRow;
          if (resultRow != null) {
            return KeyedSubtree(
              key: ValueKey(_rowKey(view)),
              child: resultRow(
                view,
                () => context.push(AppRouter.postPath(_targetOf(view))),
              ),
            );
          }
          return Column(
            key: ValueKey(_rowKey(view)),
            mainAxisSize: MainAxisSize.min,
            children: [
              ?widget.rowHeader?.call(view),
              InkWell(
                onTap: () => context.push(AppRouter.postPath(_targetOf(view))),
                child: PostCard(
                  view: view,
                  viewerUserId: viewerUserId,
                  // Block / Mute / Delete have no place on a saved list.
                  graphActionsEnabled: false,
                  reportsEnabled: reportsEnabled,
                  engagementEnabled: engagementEnabled,
                  bookmarkEnabled: widget.bookmarkEnabled,
                ),
              ),
              const Divider(height: 1),
            ],
          );
        },
      ),
      SliverToBoxAdapter(child: _footer()),
    ];
  }

  /// Under the rows: a failed next page's banner, a spinner while a page is
  /// on its way ([pending]: there are no rows yet, more pages exist), the end
  /// note once there is no next page, else plain space.
  Widget _footer({bool pending = false}) {
    final notice = widget.notice;
    if (notice != null && widget.noticeFromPaging) {
      // With no row the banner already sits on top (see build): not twice.
      return pending ? const SizedBox.shrink() : _notice(notice);
    }
    final showMore = _showMore;
    if (showMore != null && widget.hasMore && !widget.loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Center(
          child: AppPillButton(
            label: kShowMoreResultsLabel,
            variant: AppButtonVariant.text,
            onPressed: showMore,
          ),
        ),
      );
    }
    if (widget.loadingMore || pending) {
      return const AppLoadMoreFooter.loading();
    }
    final note = widget.endNote;
    if (note != null && !widget.hasMore) return note;
    return const SizedBox(height: AppSpacing.lg);
  }
}
