import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../data/communities_repository.dart';
import '../../domain/community_role.dart';
import '../../domain/community_search.dart';
import 'communities_state.dart';

/// `/communities`: the caller's communities and the directory, one
/// RPC each per [load] (ListMyCommunities, ListCommunities; nothing else on
/// open). The directory pages on [loadMoreDirectory] and switches order on
/// [setSort] (one ListCommunities each).
///
/// - **Independent.** Each list has its own status and error; one failing (or
///   not being served yet) never blanks the other.
/// - **Join.** Optimistic: the row reads "Joined" at once ([joining]); the
///   answer replaces the row with the server's `Community` (its `viewer_role`
///   and `member_count`; the client derives no role). On error the row goes
///   back, and a `banned` refusal makes it say so. One idempotency key per
///   community, reused when the same Join is retried (rule 4).
class CommunitiesCubit extends Cubit<CommunitiesState> {
  CommunitiesCubit({
    required CommunitiesRepository repository,
    Future<Map<String, String>> Function()? seenPosts,
  }) : _repository = repository,
       _seenPosts = seenPosts,
       super(const CommunitiesState()) {
    _changesSub = communityChangesOf(_repository)?.listen(_onCommunityChanged);
  }

  static const _uuid = Uuid();
  static const _pageSize = 50;

  final CommunitiesRepository _repository;

  /// The newest post seen of each community, for "6 new posts"; null asks for
  /// no numbers at all.
  final Future<Map<String, String>> Function()? _seenPosts;
  final Map<String, String> _joinKeys = {};
  StreamSubscription<pb.Community>? _changesSub;
  int _generation = 0;

  /// Bumped by every first directory page (load, sort): a later page of an
  /// older list is dropped.
  int _directoryGeneration = 0;
  String _directoryToken = '';

  void _onCommunityChanged(pb.Community updated) {
    if (isClosed) return;
    final id = updated.communityId;
    if (id.isEmpty) return;
    final inDir = state.directory.any((c) => c.communityId == id);
    final inMine = state.mine.any((c) => c.communityId == id);
    final isMember = updated.role.isMember;
    final nextDirectory = inDir
        ? [
            for (final c in state.directory)
              c.communityId == id ? _withNews(updated, c) : c,
          ]
        : state.directory;
    List<pb.Community> nextMine = state.mine;
    if (isMember) {
      if (inMine) {
        nextMine = [
          for (final c in state.mine)
            c.communityId == id ? _withNews(updated, c) : c,
        ];
      } else if (state.mineStatus == CommunitiesLoad.ready) {
        nextMine = [...state.mine, updated];
      }
    } else if (inMine) {
      nextMine = [
        for (final c in state.mine)
          if (c.communityId != id) c,
      ];
    }
    if (identical(nextDirectory, state.directory) &&
        identical(nextMine, state.mine)) {
      return;
    }
    emit(state.copyWith(directory: nextDirectory, mine: nextMine));
  }

  @override
  Future<void> close() async {
    await _changesSub?.cancel();
    return super.close();
  }

  Future<void> load() {
    final generation = ++_generation;
    // A refresh keeps what is shown; only an empty list goes back to the
    // skeleton.
    emit(
      state.copyWith(
        mineStatus: state.mine.isEmpty ? CommunitiesLoad.loading : null,
        directoryStatus: state.directory.isEmpty
            ? CommunitiesLoad.loading
            : null,
        clearMineError: true,
        clearDirectoryError: true,
      ),
    );
    return Future.wait([_loadMine(generation), _loadDirectory(generation)]);
  }

  Future<Map<String, String>?> _seen() async {
    try {
      return await _seenPosts?.call();
    } catch (_) {
      return const {}; // the numbers are extra: the list comes without them
    }
  }

  /// The viewer opened [communityId]: nothing in it is new any more.
  void opened(String communityId) => emit(
    state.copyWith(
      mine: [
        for (final c in state.mine)
          c.communityId == communityId && c.newPostCount > 0
              ? (c.deepCopy()..clearNewPostCount())
              : c,
      ],
    ),
  );

  /// A refresh that fails keeps the rows it has, unless the feature is off.
  static bool _keeps(List<pb.Community> rows, AppException error) =>
      rows.isNotEmpty && error is! FeatureDisabledException;

  bool _stale(int generation) => isClosed || generation != _generation;

  Future<void> _loadMine(int generation) async {
    try {
      final r = await _repository.listMyCommunities(
        pageSize: _pageSize,
        seen: await _seen(),
      );
      if (_stale(generation)) return;
      emit(
        state.copyWith(
          mineStatus: CommunitiesLoad.ready,
          mine: r.communities,
          canCreate: r.canCreate,
          mineHasMore: r.hasMore,
        ),
      );
    } on AppException catch (error) {
      if (_stale(generation)) return;
      if (_keeps(state.mine, error)) return;
      emit(
        state.copyWith(
          mineStatus: CommunitiesLoad.error,
          mine: const [],
          canCreate: false,
          mineError: error,
        ),
      );
    }
  }

  /// The first directory page in the current sort. [generation] is [load]'s
  /// (null: a sort switch, which does not touch "mine").
  Future<void> _loadDirectory(int? generation) async {
    final round = ++_directoryGeneration;
    final sort = state.sort;
    final category = state.category;
    try {
      final r = await _repository.listCommunities(
        pageSize: _pageSize,
        sort: sort == CommunitiesSort.top ? null : sort.wire,
        category: category == CommunityTopic.forYou ? null : category.wire,
        activity: _seenPosts != null,
      );
      if (_directoryStale(round, generation)) return;
      _directoryToken = r.nextPageToken;
      emit(
        state.copyWith(
          directoryStatus: CommunitiesLoad.ready,
          directory: _toJoin(r.communities),
          directoryHasMore: r.hasMore,
          directoryLoadingMore: false,
        ),
      );
    } on AppException catch (error) {
      if (_directoryStale(round, generation)) return;
      if (_keeps(state.directory, error)) {
        // This refresh took the place of a next page that was on its way.
        emit(state.copyWith(directoryLoadingMore: false));
        return;
      }
      _directoryToken = '';
      emit(
        state.copyWith(
          directoryStatus: CommunitiesLoad.error,
          directory: const [],
          directoryError: error,
          directoryHasMore: false,
          directoryLoadingMore: false,
        ),
      );
    }
  }

  bool _directoryStale(int round, int? generation) =>
      isClosed ||
      round != _directoryGeneration ||
      (generation != null && generation != _generation);

  /// Switches the directory's order: the skeleton, then its first page.
  Future<void> setSort(CommunitiesSort sort) {
    if (sort == state.sort) return Future.value();
    return _switchDirectory(state.copyWith(sort: sort));
  }

  /// Switches the directory's category filter (a server query per
  /// category): the skeleton, then its first page.
  Future<void> setCategory(CommunityTopic category) {
    if (category == state.category) return Future.value();
    return _switchDirectory(state.copyWith(category: category));
  }

  Future<void> _switchDirectory(CommunitiesState next) {
    _directoryToken = '';
    emit(
      next.copyWith(
        directoryStatus: CommunitiesLoad.loading,
        directory: const [],
        directoryHasMore: false,
        directoryLoadingMore: false,
        clearDirectoryError: true,
      ),
    );
    return _loadDirectory(null);
  }

  /// The directory's next page ("Show more"), appended without repeats (a
  /// member count may move a community between pages). Returns the failure
  /// for the screen's snackbar (the list and its token stay), or null.
  Future<AppException?> loadMoreDirectory() async {
    final token = _directoryToken;
    if (token.isEmpty ||
        state.directoryLoadingMore ||
        state.directoryStatus != CommunitiesLoad.ready) {
      return null;
    }
    final round = _directoryGeneration;
    final sort = state.sort;
    final category = state.category;
    emit(state.copyWith(directoryLoadingMore: true));
    try {
      final r = await _repository.listCommunities(
        pageSize: _pageSize,
        pageToken: token,
        sort: sort == CommunitiesSort.top ? null : sort.wire,
        category: category == CommunityTopic.forYou ? null : category.wire,
        activity: _seenPosts != null,
      );
      if (isClosed || round != _directoryGeneration) return null;
      _directoryToken = r.nextPageToken;
      final known = {for (final c in state.directory) c.communityId};
      emit(
        state.copyWith(
          directory: [
            ...state.directory,
            for (final c in _toJoin(r.communities))
              if (known.add(c.communityId)) c,
          ],
          directoryHasMore: r.hasMore,
          directoryLoadingMore: false,
        ),
      );
      return null;
    } on AppException catch (error) {
      if (isClosed || round != _directoryGeneration) return null;
      emit(state.copyWith(directoryLoadingMore: false));
      if (error.refusedPageToken) {
        await _loadDirectory(null);
        return null;
      }
      return error;
    }
  }

  /// Joins [community]. Returns the failure (already rolled back) for the
  /// screen's snackbar, or null.
  Future<AppException?> join(pb.Community community) async {
    final id = community.communityId;
    if (state.joining.contains(id) ||
        community.role.isMember ||
        community.role == CommunityRole.requested) {
      return null;
    }
    final key = _joinKeys.putIfAbsent(id, _uuid.v4);
    emit(
      state.copyWith(
        joining: {...state.joining, id},
        banned: {...state.banned}..remove(id),
      ),
    );
    try {
      final joined = await _repository.joinCommunity(
        idempotencyKey: key,
        communityId: id,
      );
      _joinKeys.remove(id);
      if (isClosed) return null;
      emit(
        state.copyWith(
          joining: {...state.joining}..remove(id),
          directory: [
            for (final c in state.directory)
              c.communityId == id ? _withNews(joined, c) : c,
          ],
          mine: state.mine.any((c) => c.communityId == id)
              ? [
                  for (final c in state.mine)
                    c.communityId == id ? _withNews(joined, c) : c,
                ]
              // Asked for, not joined yet: not one of theirs.
              : [...state.mine, if (joined.role.isMember) joined],
        ),
      );
      return null;
    } on AppException catch (error) {
      if (isClosed) return error;
      final banned =
          error is CommunityForbiddenException &&
          error.reason == CommunityForbiddenReason.banned;
      emit(
        state.copyWith(
          joining: {...state.joining}..remove(id),
          banned: banned ? {...state.banned, id} : null,
        ),
      );
      return error;
    }
  }
}

/// [listed] without the viewer's own, which stand above them. One joined from
/// the list keeps its place there until the next load.
List<pb.Community> _toJoin(List<pb.Community> listed) => [
  for (final c in listed)
    if (!c.role.isMember) c,
];

/// [now] with the numbers [before] was listed with: the answer to a change
/// carries none.
pb.Community _withNews(pb.Community now, pb.Community before) => now.deepCopy()
  ..newPostCount = before.newPostCount
  ..plansThisWeek = before.plansThisWeek;
