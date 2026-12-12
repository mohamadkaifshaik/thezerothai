import 'package:flutter/foundation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../domain/community_search.dart';

/// [loading] nothing to show yet (skeleton), [ready] rows or the empty state,
/// [error] the call failed and there is nothing to show.
enum CommunitiesLoad { loading, ready, error }

/// The order of the directory ("Explore"): most members first, or newest
/// first.
enum CommunitiesSort {
  top('Top', pb.CommunityDirectorySort.COMMUNITY_DIRECTORY_SORT_TOP),
  newest('New', pb.CommunityDirectorySort.COMMUNITY_DIRECTORY_SORT_NEW);

  const CommunitiesSort(this.label, this.wire);

  final String label;
  final pb.CommunityDirectorySort wire;
}

/// The `/communities` screen. My Communities and the directory load
/// and fail independently: the directory RPC (ListCommunities) may be missing
/// on the deployed server while ListMyCommunities works, and the reverse.
@immutable
class CommunitiesState {
  const CommunitiesState({
    this.mineStatus = CommunitiesLoad.loading,
    this.mine = const [],
    this.canCreate = false,
    this.mineError,
    this.directoryStatus = CommunitiesLoad.loading,
    this.directory = const [],
    this.directoryError,
    this.joining = const {},
    this.banned = const {},
    this.mineHasMore = false,
    this.directoryHasMore = false,
    this.sort = CommunitiesSort.top,
    this.category = CommunityTopic.forYou,
    this.directoryLoadingMore = false,
  });

  final CommunitiesLoad mineStatus;
  final List<pb.Community> mine;

  /// The server's `can_create`. False until ListMyCommunities answered (and
  /// after it failed): the Create entry fails closed.
  final bool canCreate;
  final AppException? mineError;

  final CommunitiesLoad directoryStatus;
  final List<pb.Community> directory;
  final AppException? directoryError;

  /// Join in flight: the row already shows "Joined" (optimistic).
  final Set<String> joining;

  /// A Join the server refused as banned: the row says so.
  final Set<String> banned;

  /// The server said there is a next page of "mine" / the directory. A
  /// filter over a list with more to load (F37) cannot say nothing matches.
  final bool mineHasMore;
  final bool directoryHasMore;

  /// The directory's order.
  final CommunitiesSort sort;

  /// The directory's category filter ([CommunityTopic.forYou]: all).
  final CommunityTopic category;

  /// The directory's next page is in flight ("Show more" is busy).
  final bool directoryLoadingMore;

  CommunitiesState copyWith({
    CommunitiesLoad? mineStatus,
    List<pb.Community>? mine,
    bool? canCreate,
    AppException? mineError,
    bool clearMineError = false,
    CommunitiesLoad? directoryStatus,
    List<pb.Community>? directory,
    AppException? directoryError,
    bool clearDirectoryError = false,
    Set<String>? joining,
    Set<String>? banned,
    bool? mineHasMore,
    bool? directoryHasMore,
    CommunitiesSort? sort,
    CommunityTopic? category,
    bool? directoryLoadingMore,
  }) => CommunitiesState(
    mineStatus: mineStatus ?? this.mineStatus,
    mine: mine ?? this.mine,
    canCreate: canCreate ?? this.canCreate,
    mineError: clearMineError ? null : (mineError ?? this.mineError),
    directoryStatus: directoryStatus ?? this.directoryStatus,
    directory: directory ?? this.directory,
    directoryError: clearDirectoryError
        ? null
        : (directoryError ?? this.directoryError),
    joining: joining ?? this.joining,
    banned: banned ?? this.banned,
    mineHasMore: mineHasMore ?? this.mineHasMore,
    directoryHasMore: directoryHasMore ?? this.directoryHasMore,
    sort: sort ?? this.sort,
    category: category ?? this.category,
    directoryLoadingMore: directoryLoadingMore ?? this.directoryLoadingMore,
  );
}
