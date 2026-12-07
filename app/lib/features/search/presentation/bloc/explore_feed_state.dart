import 'package:flutter/foundation.dart';

import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;
import '../../domain/explore_feed.dart';
import '../../domain/explore_media.dart';
import 'trending_paged_cubit.dart';

/// One tile of the Explore grid: the post, its tile and the feed it came from.
@immutable
class ExploreFeedEntry {
  const ExploreFeedEntry({
    required this.post,
    required this.tile,
    required this.source,
  });

  final PostView post;
  final ExploreMediaTile tile;
  final ExploreFeedSource source;

  // The tile is derived from the post.
  @override
  bool operator ==(Object other) =>
      other is ExploreFeedEntry &&
      other.post == post &&
      other.source == source &&
      other.tile.index == tile.index;

  @override
  int get hashCode => Object.hash(post.post.postId, source, tile.index);
}

/// The Explore grid: [entries] in feed order, with the paging facts of
/// [PagedSnapshot].
@immutable
class ExploreFeedState {
  const ExploreFeedState({
    this.status = PagedStatus.initial,
    this.entries = const [],
    this.loadingMore = false,
    this.hasMore = false,
    this.pagingFailed = false,
    this.refreshing = false,
    this.stalled = false,
    this.error,
    this.notice,
    this.resetSerial = 0,
  });

  final PagedStatus status;
  final List<ExploreFeedEntry> entries;

  /// A further page is in flight.
  final bool loadingMore;

  /// A next page token is held.
  final bool hasMore;

  /// The last page request failed (the entries stay); [error] says why.
  final bool pagingFailed;

  /// A pull to refresh is on its way (the entries stay).
  final bool refreshing;

  /// A round found nothing on empty pages; only "Load more" asks again.
  final bool stalled;
  final Object? error;

  /// A failed refresh with the entries kept.
  final Object? notice;

  /// Changes when an expired token restarted the list from page one.
  final int resetSerial;

  @override
  bool operator ==(Object other) =>
      other is ExploreFeedState &&
      other.status == status &&
      listEquals(other.entries, entries) &&
      other.loadingMore == loadingMore &&
      other.hasMore == hasMore &&
      other.pagingFailed == pagingFailed &&
      other.refreshing == refreshing &&
      other.stalled == stalled &&
      other.error == error &&
      other.notice == notice &&
      other.resetSerial == resetSerial;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(entries),
    loadingMore,
    hasMore,
    pagingFailed,
    refreshing,
    stalled,
    error,
    notice,
    resetSerial,
  );
}
