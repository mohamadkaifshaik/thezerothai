import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/explore_retap_signal.dart';
import '../../../../../core/widgets/layout/responsive_layout.dart';
import '../../../../../shared/media/media_prefetch.dart';
import '../../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../bloc/explore_feed_cubit.dart';
import '../../bloc/explore_feed_state.dart';
import '../../bloc/trending_paged_cubit.dart';
import 'explore_feed_preview.dart';
import 'explore_feed_tile.dart';
import 'explore_media_grid_skeleton.dart';
import '../trends/trending_section_views.dart';

/// Columns of the Explore grid.
const kExploreGridColumns = 3;

/// The gap between tiles, in dp.
const double kExploreGridGap = 2;

/// Building one of this many last tiles asks for the next page.
const kExploreGridLoadMoreAhead = 12;

/// How many tiles ahead of the currently built tile to prefetch thumbnails for.
const _kExploreGridMediaPrefetchAhead = 12;

/// The Explore tab's grid of the composed feed, as a sliver: edge to edge,
/// three columns of 3:4 tiles, with the loading, empty, failed and paging
/// states under it. The feed is started by its owner (the Explore screen).
///
/// A re-tap of Explore ([retapSignal]) scrolls the grid to the top, or
/// refreshes the feed when it is there already; only while [active] (this tab
/// is the one shown). When an expired token restarted the feed from page one
/// ([ExploreFeedState.resetSerial]), the grid and the header jump to the top.
class ExploreFeedBody extends StatefulWidget {
  const ExploreFeedBody({
    super.key,
    required this.cubit,
    required this.onOpenEntry,
    this.active = true,
    this.retapSignal,
    this.outerController,
    this.autoplaySeed = 0,
  });

  /// The feed, owned by the Explore screen (started when the tab is shown).
  final ExploreFeedCubit cubit;

  /// Opens the entry at this index of the feed's entries.
  final void Function(int index) onOpenEntry;

  /// Whether this tab is the one on screen.
  final bool active;

  /// Fires when the viewer taps Explore while Explore is open.
  final ExploreRetapSignal? retapSignal;

  /// The controller of the enclosing `NestedScrollView` (the header the grid
  /// hands its scrolling to first), when there is one. A re-tap counts the
  /// grid as at the top only when the header is too, and returns both.
  final ScrollController? outerController;

  /// This Explore visit's seed for which clips autoplay, handed to every
  /// tile (see `AutoplayTile.autoplaySeed`).
  final int autoplaySeed;

  @override
  State<ExploreFeedBody> createState() => _ExploreFeedBodyState();
}

class _ExploreFeedBodyState extends State<ExploreFeedBody> {
  bool _loadMoreScheduled = false;
  bool _jumpPending = false;

  @override
  void initState() {
    super.initState();
    widget.retapSignal?.addListener(_onRetap);
  }

  @override
  void didUpdateWidget(ExploreFeedBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.retapSignal != widget.retapSignal) {
      oldWidget.retapSignal?.removeListener(_onRetap);
      widget.retapSignal?.addListener(_onRetap);
    }
    if (!oldWidget.active && widget.active && _jumpPending) _jumpToTopSoon();
  }

  @override
  void dispose() {
    widget.retapSignal?.removeListener(_onRetap);
    super.dispose();
  }

  /// Explore tapped again: to the top (a jump with reduced motion), or, when
  /// already there, a refresh. The top is both the grid's and the header's.
  void _onRetap() {
    if (!mounted || !widget.active) return;
    final outer = widget.outerController;
    final positions = [
      ?Scrollable.maybeOf(context)?.position,
      if (outer != null && outer.hasClients) ...outer.positions,
    ];
    final away = [
      for (final p in positions)
        if (p.pixels > 1) p,
    ];
    if (away.isEmpty) {
      unawaited(widget.cubit.refresh());
      return;
    }
    final reduced = MediaQuery.disableAnimationsOf(context);
    for (final position in away) {
      if (reduced) {
        position.jumpTo(0);
      } else {
        unawaited(
          position.animateTo(
            0,
            duration: AppMotion.expoOutShort,
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  /// The feed started again from page one (an expired token): its entries
  /// were replaced, so the grid and the header go back to the top, after this
  /// frame and without animation. A hidden grid waits until it is shown: the
  /// header belongs to the tab on screen.
  void _jumpToTopSoon() {
    _jumpPending = !widget.active;
    if (_jumpPending) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final outer = widget.outerController;
      final positions = [
        ?Scrollable.maybeOf(context)?.position,
        if (outer != null && outer.hasClients) ...outer.positions,
      ];
      for (final position in positions) {
        if (position.pixels != 0) position.jumpTo(0);
      }
    });
  }

  /// Asks for the next page after this frame (a build must not emit), once
  /// however many tiles near the end build in it. The cubit ignores it while
  /// busy, stalled or failed.
  void _loadMoreSoon() {
    if (_loadMoreScheduled) return;
    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (mounted) unawaited(widget.cubit.loadMore());
    });
  }

  @override
  Widget build(BuildContext context) {
    final cubit = widget.cubit;
    return BlocListener<ExploreFeedCubit, ExploreFeedState>(
      bloc: cubit,
      listenWhen: (before, after) => before.resetSerial != after.resetSerial,
      listener: (_, _) => _jumpToTopSoon(),
      child: _grid(cubit),
    );
  }

  Widget _grid(ExploreFeedCubit cubit) {
    return BlocBuilder<ExploreFeedCubit, ExploreFeedState>(
      bloc: cubit,
      builder: (context, state) {
        Widget one(Widget child) => SliverToBoxAdapter(child: child);
        switch (state.status) {
          case PagedStatus.initial:
          case PagedStatus.loading:
            return one(const ExploreMediaGridSkeleton());
          case PagedStatus.unavailable:
            // Every source is switched off for the caller: nothing to retry.
            return one(_nothing());
          case PagedStatus.failed:
            return one(
              TrendingFailureView(error: state.error, onRetry: cubit.retry),
            );
          case PagedStatus.ready:
            break;
        }
        if (state.entries.isEmpty) return one(_empty(state));
        final entries = state.entries;
        final indexOfPost = {
          for (final (i, entry) in entries.indexed)
            _tileKey(entry.tile.postId): i,
        };
        final columns = ResponsiveGrid.mediaColumns(
          MediaQuery.sizeOf(context).width,
          mobile: kExploreGridColumns,
          tabletMedium: AppExplorePeopleLayout.mediaTabletColumns,
          tabletExpanded: AppExplorePeopleLayout.mediaTabletColumns,
          desktop: 4,
        );
        return SliverMainAxisGroup(
          slivers: [
            if (state.notice != null)
              one(
                AppNoticeBanner(
                  message: "Couldn't refresh. Showing the last photos.",
                  onRetry: cubit.refresh,
                ),
              ),
            SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: kExploreGridGap,
                crossAxisSpacing: kExploreGridGap,
                childAspectRatio: 3 / 4,
              ),
              itemCount: entries.length,
              // A tile keeps its State (and its playing clip) when posts
              // before it are hidden or a refresh shifts it: its key, the
              // post id, finds its new index.
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                return indexOfPost[key.value];
              },
              itemBuilder: (context, i) {
                if (i >= entries.length - kExploreGridLoadMoreAhead) {
                  _loadMoreSoon();
                }
                _prefetchAhead(context, entries, i);
                final entry = entries[i];
                return ExploreFeedTile(
                  key: ValueKey(_tileKey(entry.tile.postId)),
                  entry: entry,
                  autoplaySeed: widget.autoplaySeed,
                  onOpen: () => widget.onOpenEntry(i),
                  onLongPress: () => unawaited(
                    showExploreFeedPreview(context, entry: entry, cubit: cubit),
                  ),
                );
              },
            ),
            one(_footer(state)),
          ],
        );
      },
    );
  }

  /// Prefetches thumbnails for upcoming Explore tiles so scrolling does not
  /// stall waiting on image fetches.
  void _prefetchAhead(
    BuildContext context,
    List<ExploreFeedEntry> entries,
    int index,
  ) {
    final end = (index + _kExploreGridMediaPrefetchAhead).clamp(
      0,
      entries.length,
    );
    for (var j = index + 1; j < end; j++) {
      final candidate = entries[j];
      if (exploreEntryIsSensitive(candidate)) continue;
      prefetchMediaRef(context, candidate.tile.media);
    }
  }

  /// The grid tile's key value for post [postId].
  static String _tileKey(String postId) => 'explore-feed-$postId';

  /// A feed with no tiles: stalled on empty pages, a failed page, a page still
  /// to come, or really nothing.
  Widget _empty(ExploreFeedState state) {
    if (state.stalled) {
      return TrendingStalledView(
        noun: 'photos',
        onLoadMore: widget.cubit.continueAfterStall,
      );
    }
    if (state.pagingFailed) return _footer(state);
    if (state.hasMore) {
      // Every loaded tile is hidden: no tile builds to ask for the next page.
      _loadMoreSoon();
      return const ExploreMediaGridSkeleton();
    }
    return _nothing();
  }

  Widget _nothing() => TrendingEmptyView(
    icon: DzIcons.image,
    noun: 'photos',
    emptySubtitle: 'Photos people post show up here.',
    tag: null,
    onClearFilter: () {},
  );

  Widget _footer(ExploreFeedState state) => TrendingFooter(
    loadingMore: state.loadingMore,
    pagingFailed: state.pagingFailed,
    stalled: state.stalled,
    failedText: "More photos couldn't be loaded.",
    failedLabel: 'Retry',
    stalledLabel: 'Show more photos',
    onRetry: widget.cubit.retryMore,
    onLoadMore: widget.cubit.continueAfterStall,
  );
}
