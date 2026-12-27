import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../../graph/data/graph_repository.dart' show RelationshipChange;
import '../../data/posts_repository.dart';

enum ThreadStatus {
  loading,
  ready,

  /// The focal post is missing, deleted or hidden (one answer for all).
  notFound,

  /// FEATURE_REPLIES is off for this caller: the screen falls back to the
  /// plain post view (`GetPost`).
  disabled,
  error,

  /// The focal post was deleted by the viewer; the screen leaves.
  deleted,
}

@immutable
class ThreadState {
  const ThreadState({
    this.status = ThreadStatus.loading,
    this.focal,
    this.parent,
    this.root,
    this.parentUnavailable = false,
    this.rootUnavailable = false,
    this.authorThread = const [],
    this.replies = const [],
    this.sort = pb.ReplySort.REPLY_SORT_UNSPECIFIED,
    this.clientSorted = false,
    this.sentReplyIds = const {},
    this.subReplies = const {},
    this.subRepliesNextTokens = const {},
    this.loadingSubReplies = const {},
    this.failedSubReplies = const {},
    this.nextPageToken = '',
    this.loadingMore = false,
    this.loadMoreError,
    this.error,
    this.refreshError,
    this.hiddenAuthors = const {},
    this.hiddenReplies = const {},
    this.repliesDisabled = false,
  });

  final ThreadStatus status;
  final pb.PostView? focal;

  /// Context above the focal post; null when the focal post is a root or the
  /// context is unavailable (see the flags: render a tombstone).
  final pb.PostView? parent;
  final pb.PostView? root;
  final bool parentUnavailable;
  final bool rootUnavailable;

  /// Ordered 1/N..N/N author-thread parts returned by the server on page 1.
  final List<pb.PostView> authorThread;

  /// Conversation replies, excluding focal/parent/root (and excluding
  /// author_thread / nested sub-replies when using TOP or NEWEST sort).
  final List<pb.PostView> replies;
  final pb.ReplySort sort;

  /// True when the server's structured sort returned empty for a thread that
  /// already had loaded replies (e.g. legacy unbackfilled docs or nested reply
  /// view), so the UI keeps the loaded replies and sorts them locally.
  final bool clientSorted;

  /// Replies the viewer sent during this screen session (tinted, "Sent").
  final Set<String> sentReplyIds;

  /// Inline-expanded nested sub-replies keyed by top-level reply postId.
  final Map<String, List<pb.PostView>> subReplies;
  final Map<String, String> subRepliesNextTokens;
  final Set<String> loadingSubReplies;

  /// The top-level replies whose own replies did not load at the last try.
  final Set<String> failedSubReplies;
  final String nextPageToken;
  final bool loadingMore;

  /// The last failed "more replies" page (inline retry); the loaded replies
  /// stay visible.
  final AppException? loadMoreError;

  /// Set with [ThreadStatus.error].
  final AppException? error;

  /// The last failed pull-to-refresh over visible content (a one-shot
  /// snackbar; [ThreadCubit.refreshErrorShown] clears it).
  final AppException? refreshError;

  /// Authors the viewer blocked or muted from a reply's menu: hidden at once.
  final Set<String> hiddenAuthors;

  /// Replies a community moderator removed from this thread: gone at
  /// once, back if the call fails. The server drops them on the next read.
  final Set<String> hiddenReplies;

  /// A reply attempt was answered FEATURE_DISABLED: the composer goes away
  /// but the conversation stays readable.
  final bool repliesDisabled;

  bool get hasMore => nextPageToken.isNotEmpty;

  /// How many posts the loaded part of the conversation holds when it is a
  /// self-thread: the open post and its loaded context, all by one author,
  /// plus the same author's replies that continue it (each answering the one
  /// before). 0 when it is not one (a context post by someone else or
  /// unavailable, or fewer than two posts). Drives the "Thread · N posts"
  /// line of the header.
  int get selfThreadLength {
    final f = focal;
    if (f == null) return 0;
    if (authorThread.length >= 2 &&
        authorThread.any((p) => p.post.postId == f.post.postId)) {
      return authorThread.length;
    }
    final author = f.post.author.userId;
    if (author.isEmpty) return 0;
    if (parentUnavailable || rootUnavailable) return 0;
    // Context counts only when the links are proven: the parent answers the
    // root (or is it) and the open post answers the parent. A missing middle
    // post leaves the length unknown, so no count.
    final ids = <String>{f.post.postId};
    final p = parent;
    final r = root;
    if (f.post.replyToPostId.isNotEmpty) {
      final ancestor =
          p ?? (r != null && r.post.postId == f.post.replyToPostId ? r : null);
      if (ancestor == null || ancestor.post.postId != f.post.replyToPostId) {
        return 0;
      }
      if (ancestor.post.author.userId != author) return 0;
      ids.add(ancestor.post.postId);
      if (r != null && r.post.postId != ancestor.post.postId) {
        if (ancestor.post.replyToPostId != r.post.postId) return 0;
        if (r.post.author.userId != author) return 0;
        ids.add(r.post.postId);
      }
    }
    for (final next in _continuation(f)) {
      if (!ids.add(next.post.postId)) break;
    }
    return ids.length >= 2 ? ids.length : 0;
  }

  /// The loaded replies that continue the open post's self-thread, in order:
  /// prefers the server-provided [authorThread] chain after [focal], falling
  /// back to client-side [_continuation] for legacy responses.
  List<pb.PostView> get selfThreadTail {
    final f = focal;
    if (f == null || selfThreadLength == 0) return const [];
    if (authorThread.length >= 2) {
      final idx = authorThread.indexWhere(
        (p) => p.post.postId == f.post.postId,
      );
      if (idx >= 0) {
        return [
          for (var i = idx + 1; i < authorThread.length; i++)
            if (!hiddenAuthors.contains(authorThread[i].post.author.userId) &&
                !hiddenReplies.contains(authorThread[i].post.postId))
              authorThread[i],
        ];
      }
    }
    return _continuation(f);
  }

  /// Visible inline sub-replies for [topReplyId].
  List<pb.PostView> visibleSubRepliesFor(String topReplyId) {
    final list = subReplies[topReplyId];
    if (list == null || list.isEmpty) return const [];
    if (hiddenAuthors.isEmpty && hiddenReplies.isEmpty) return list;
    return [
      for (final r in list)
        if (!hiddenAuthors.contains(r.post.author.userId) &&
            !hiddenReplies.contains(r.post.postId))
          r,
    ];
  }

  List<pb.PostView> _continuation(pb.PostView f) {
    final author = f.post.author.userId;
    final byParent = <String, pb.PostView>{};
    for (final reply in visibleReplies) {
      if (reply.post.author.userId == author) {
        byParent.putIfAbsent(reply.post.replyToPostId, () => reply);
      }
    }
    final chain = <pb.PostView>[];
    final seen = <String>{f.post.postId};
    var tail = f.post.postId;
    for (var next = byParent[tail]; next != null; next = byParent[tail]) {
      if (!seen.add(next.post.postId)) break;
      chain.add(next);
      tail = next.post.postId;
    }
    return chain;
  }

  /// Replies to render (hidden authors removed).
  List<pb.PostView> get visibleReplies =>
      hiddenAuthors.isEmpty && hiddenReplies.isEmpty
      ? replies
      : [
          for (final r in replies)
            if (!hiddenAuthors.contains(r.post.author.userId) &&
                !hiddenReplies.contains(r.post.postId))
              r,
        ];

  /// The community the conversation belongs to: the root post's label (the
  /// focal post itself when it is the root). Null when there is none or the
  /// root is unavailable (a hidden root has no label).
  pb.CommunityRef? get rootCommunity {
    final f = focal;
    if (f == null) return null;
    final pb.PostView? rootView;
    if (f.post.replyToPostId.isEmpty) {
      rootView = f;
    } else {
      rootView =
          root ??
          (f.post.replyToPostId == f.post.conversationId ? parent : null);
    }
    return rootView != null && rootView.post.hasCommunity()
        ? rootView.post.community
        : null;
  }

  ThreadState copyWith({
    ThreadStatus? status,
    List<pb.PostView>? authorThread,
    List<pb.PostView>? replies,
    pb.ReplySort? sort,
    bool? clientSorted,
    Set<String>? sentReplyIds,
    Map<String, List<pb.PostView>>? subReplies,
    Map<String, String>? subRepliesNextTokens,
    Set<String>? loadingSubReplies,
    Set<String>? failedSubReplies,
    String? nextPageToken,
    bool? loadingMore,
    AppException? loadMoreError,
    bool clearLoadMoreError = false,
    AppException? refreshError,
    bool clearRefreshError = false,
    Set<String>? hiddenAuthors,
    Set<String>? hiddenReplies,
    bool? repliesDisabled,
    bool dropParent = false,
    bool dropRoot = false,
  }) => ThreadState(
    status: status ?? this.status,
    focal: focal,
    // A removed context post becomes a tombstone.
    parent: dropParent ? null : parent,
    root: dropRoot ? null : root,
    parentUnavailable: parentUnavailable || dropParent,
    rootUnavailable: rootUnavailable || dropRoot,
    authorThread: authorThread ?? this.authorThread,
    replies: replies ?? this.replies,
    sort: sort ?? this.sort,
    clientSorted: clientSorted ?? this.clientSorted,
    sentReplyIds: sentReplyIds ?? this.sentReplyIds,
    subReplies: subReplies ?? this.subReplies,
    subRepliesNextTokens: subRepliesNextTokens ?? this.subRepliesNextTokens,
    loadingSubReplies: loadingSubReplies ?? this.loadingSubReplies,
    failedSubReplies: failedSubReplies ?? this.failedSubReplies,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: clearLoadMoreError
        ? null
        : (loadMoreError ?? this.loadMoreError),
    error: error,
    refreshError: clearRefreshError
        ? null
        : (refreshError ?? this.refreshError),
    hiddenAuthors: hiddenAuthors ?? this.hiddenAuthors,
    hiddenReplies: hiddenReplies ?? this.hiddenReplies,
    repliesDisabled: repliesDisabled ?? this.repliesDisabled,
  );
}

/// Loads one conversation for `/post/:id` when FEATURE_REPLIES is on: the
/// focal post, parent/root context with tombstones, and replies paged by the
/// server's opaque token (default page 10; no polling, pull-to-refresh only).
///
/// - NOT_FOUND on the focal post is a final state; FEATURE_DISABLED (the
///   flag turned off under us) is [ThreadStatus.disabled] so the screen can
///   degrade to the plain post view instead of an error.
/// - A page may come back short or empty while a token is still present
///   (blocked/muted authors are dropped server-side): "more" keeps following
///   the token. A rejected token restarts the thread once (until a page
///   succeeds again).
/// - A failed page stops automatic paging: only [retryLoadMore] (the inline
///   Retry) tries again. While a RATE_LIMITED hold runs, the repository
///   answers with it without sending (`RateLimitHold`).
/// - Posts that leave every cached feed ([PostsRepository.removedPosts]) are
///   dropped from the replies; a removed parent/root becomes a tombstone.
class ThreadCubit extends Cubit<ThreadState> {
  ThreadCubit({
    required PostsRepository postsRepository,
    required String postId,
    EngagementCubit? engagement,
    Stream<RelationshipChange>? relationshipChanges,
    Uuid? uuid,
    this.onOpened,
  }) : _repository = postsRepository,
       _postId = postId,
       _engagement = engagement,
       _uuid = uuid ?? const Uuid(),
       super(const ThreadState()) {
    _removedSub = _repository.removedPosts.listen(_onRemoved);
    _relationshipSub = relationshipChanges?.listen((change) {
      if (isClosed) return;
      setAuthorHidden(
        change.userId,
        hidden: change.relationship.blocking || change.relationship.muting,
      );
    });
  }

  final PostsRepository _repository;
  final String _postId;
  final EngagementCubit? _engagement;
  final Uuid _uuid;

  /// Called with the post id once the thread of a first load is on screen
  /// (not on a pull-to-refresh). Bookmark history records the open here.
  final void Function(String postId)? onOpened;
  final Map<String, String> _deleteKeys = {};
  late final StreamSubscription<String> _removedSub;
  StreamSubscription<RelationshipChange>? _relationshipSub;

  /// The viewer's own replies appended locally ([replyPosted]) and not yet
  /// seen in a fetched page: the server's position wins when one arrives.
  final Set<String> _localReplies = {};

  /// Bumped whenever the whole thread is replaced; a page request that
  /// started before it must not write its (stale) token or replies.
  int _generation = 0;
  pb.ReplySort? _pendingSort;
  int _silentRequest = 0;

  /// True once a rejected page token restarted the thread; cleared by the
  /// next successful page.
  bool _restarted = false;

  /// First page. Shows the loading state (use [refresh] to keep content).
  Future<void> load({pb.ReplySort? sort}) async {
    final effectiveSort = sort ?? _pendingSort ?? state.sort;
    // The viewer's local choices survive a reload.
    emit(
      ThreadState(
        sort: effectiveSort,
        hiddenAuthors: state.hiddenAuthors,
        hiddenReplies: state.hiddenReplies,
        repliesDisabled: state.repliesDisabled,
      ),
    );
    await _fetchFirst(keepOnError: false, sort: effectiveSort);
  }

  /// Switches server-side reply ordering (TOP vs NEWEST) without draining
  /// every page on the client. If the server's structured sort returns empty
  /// while replies are already loaded (e.g. unbackfilled docs or a nested
  /// reply view), keeps the loaded replies and sorts them locally.
  Future<void> changeSort(pb.ReplySort sort) async {
    if ((_pendingSort ?? state.sort) == sort &&
        state.status == ThreadStatus.ready) {
      return;
    }
    if (state.clientSorted && state.status == ThreadStatus.ready) {
      _generation++;
      _pendingSort = null;
      emit(
        state.copyWith(
          sort: sort,
          loadingMore: false,
          loadingSubReplies: const {},
        ),
      );
      return;
    }
    await _fetchFirst(
      keepOnError: true,
      sort: sort,
      preserveRepliesIfEmpty: true,
    );
  }

  /// Loads (or paginates) inline nested sub-replies under [topReplyId].
  Future<void> loadSubReplies(String topReplyId) async {
    final s = state;
    final focal = s.focal;
    if (isClosed ||
        _pendingSort != null ||
        s.status != ThreadStatus.ready ||
        focal == null ||
        s.loadingSubReplies.contains(topReplyId)) {
      return;
    }
    final convId = focal.post.conversationId.isNotEmpty
        ? focal.post.conversationId
        : focal.post.postId;
    final token = s.subRepliesNextTokens[topReplyId] ?? '';
    final generation = _generation;
    emit(
      s.copyWith(
        loadingSubReplies: {...s.loadingSubReplies, topReplyId},
        failedSubReplies: {...s.failedSubReplies}..remove(topReplyId),
      ),
    );
    try {
      final res = await _repository.listSubReplies(
        conversationId: convId,
        topReplyId: topReplyId,
        pageToken: token,
      );
      if (isClosed || generation != _generation) return;
      final existing = state.subReplies[topReplyId] ?? const [];
      final seen = {for (final r in existing) r.post.postId};
      final merged = [
        ...existing,
        for (final r in res.replies)
          if (seen.add(r.post.postId)) r,
      ];
      final nextTokens = {...state.subRepliesNextTokens};
      if (res.nextPageToken.isNotEmpty) {
        nextTokens[topReplyId] = res.nextPageToken;
      } else {
        nextTokens.remove(topReplyId);
      }
      emit(
        state.copyWith(
          subReplies: {...state.subReplies, topReplyId: merged},
          subRepliesNextTokens: nextTokens,
          loadingSubReplies: {...state.loadingSubReplies}..remove(topReplyId),
        ),
      );
    } on Object {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loadingSubReplies: {...state.loadingSubReplies}..remove(topReplyId),
          failedSubReplies: {...state.failedSubReplies, topReplyId},
        ),
      );
    }
  }

  /// Pull-to-refresh: replaces the thread in place; a failure keeps the old
  /// content on screen.
  Future<void> refresh() async {
    if (state.status != ThreadStatus.ready) return load();
    final requested = _pendingSort ?? state.sort;
    final rpcSort = state.clientSorted
        ? pb.ReplySort.REPLY_SORT_UNSPECIFIED
        : requested;
    await _fetchFirst(
      keepOnError: true,
      sort: rpcSort,
      displaySort: requested,
      preserveRepliesIfEmpty: requested != state.sort,
      clientSorted: state.clientSorted,
    );
  }

  /// Quiet background refresh for [LiveThreadPoller] and foreground reply
  /// nudges. Never shows a blocking error or clobbers already-paginated
  /// replies; returns `true` when at least one new reply arrived.
  Future<bool> silentRefresh() async {
    if (isClosed ||
        _pendingSort != null ||
        state.status != ThreadStatus.ready ||
        state.loadingMore) {
      return false;
    }
    final rpcSort = state.clientSorted
        ? pb.ReplySort.REPLY_SORT_UNSPECIFIED
        : state.sort;
    final generation = _generation;
    final request = ++_silentRequest;
    final requestedAt = DateTime.now();
    try {
      final response = await _repository.getThread(_postId, sort: rpcSort);
      if (isClosed ||
          generation != _generation ||
          request != _silentRequest ||
          state.status != ThreadStatus.ready) {
        return false;
      }
      final existingIds = {for (final r in state.replies) r.post.postId};
      final incoming = response.replies;
      final hadNewReplies = incoming.any(
        (r) => !existingIds.contains(r.post.postId),
      );
      // Keep the fresh first page at the front and preserve any older replies
      // the user already paged beyond page 1.
      final incomingIds = {for (final r in incoming) r.post.postId};
      final tail = [
        for (final r in state.replies)
          if (!incomingIds.contains(r.post.postId)) r,
      ];
      _localReplies.removeWhere(incomingIds.contains);
      _publishCounters(response, requestedAt);
      emit(
        _fromResponse(
          response,
          sort: state.sort,
          clientSorted: state.clientSorted,
          replies: [...incoming, ...tail],
        ).copyWith(
          subReplies: state.subReplies,
          subRepliesNextTokens: state.subRepliesNextTokens,
          nextPageToken: state.nextPageToken.isNotEmpty
              ? state.nextPageToken
              : response.nextPageToken,
          clearRefreshError: true,
        ),
      );
      return hadNewReplies;
    } on Object {
      return false;
    }
  }

  Future<void> _fetchFirst({
    required bool keepOnError,
    required pb.ReplySort sort,
    pb.ReplySort? displaySort,
    bool clientSorted = false,
    bool preserveRepliesIfEmpty = false,
  }) async {
    final generation = ++_generation;
    _pendingSort = displaySort ?? sort;
    final requestedAt = DateTime.now();
    if (state.loadingMore || state.loadingSubReplies.isNotEmpty) {
      emit(state.copyWith(loadingMore: false, loadingSubReplies: const {}));
    }
    try {
      final response = await _repository.getThread(_postId, sort: sort);
      if (isClosed || generation != _generation) return;
      final focalId = response.hasFocal() ? response.focal.post.postId : '';
      final seen = {focalId};
      final replies = [
        for (final reply in response.replies)
          if (seen.add(reply.post.postId)) reply,
      ];
      if (preserveRepliesIfEmpty &&
          replies.isEmpty &&
          response.nextPageToken.isEmpty &&
          state.replies.isNotEmpty) {
        emit(
          state.copyWith(
            sort: displaySort ?? sort,
            clientSorted: true,
            clearRefreshError: true,
          ),
        );
        return;
      }
      _localReplies.removeAll(seen);
      for (final reply in state.replies) {
        if (_localReplies.contains(reply.post.postId)) replies.add(reply);
      }
      _publishCounters(response, requestedAt);
      emit(
        _fromResponse(
          response,
          sort: displaySort ?? sort,
          clientSorted: clientSorted,
          replies: replies,
        ),
      );
      if (!keepOnError) onOpened?.call(_postId);
    } on NotFoundException {
      if (isClosed || generation != _generation) return;
      emit(const ThreadState(status: ThreadStatus.notFound));
    } on ValidationException {
      // A malformed id in a typed or stale link: same as not found.
      if (isClosed || generation != _generation) return;
      emit(const ThreadState(status: ThreadStatus.notFound));
    } on FeatureDisabledException {
      if (isClosed || generation != _generation) return;
      emit(const ThreadState(status: ThreadStatus.disabled));
    } on AppException catch (e) {
      if (isClosed || generation != _generation) return;
      if (keepOnError) {
        // The old thread stays; the screen says why nothing changed.
        emit(state.copyWith(refreshError: e));
        return;
      }
      emit(ThreadState(status: ThreadStatus.error, error: e));
    } finally {
      if (generation == _generation) _pendingSort = null;
    }
  }

  /// Marks a failed refresh as shown.
  void refreshErrorShown() {
    if (state.refreshError != null) {
      emit(state.copyWith(clearRefreshError: true));
    }
  }

  ThreadState _fromResponse(
    pb.GetThreadResponse r, {
    required pb.ReplySort sort,
    required List<pb.PostView> replies,
    bool clientSorted = false,
  }) {
    final hasFocal = r.hasFocal();
    if (!hasFocal) return const ThreadState(status: ThreadStatus.notFound);
    return ThreadState(
      status: ThreadStatus.ready,
      focal: r.focal,
      parent: r.hasParent() ? r.parent : null,
      root: r.hasRoot() ? r.root : null,
      parentUnavailable: r.parentUnavailable,
      rootUnavailable: r.rootUnavailable,
      authorThread: r.authorThread,
      sort: sort,
      clientSorted: clientSorted,
      sentReplyIds: state.sentReplyIds,
      replies: replies,
      nextPageToken: r.nextPageToken,
      hiddenAuthors: state.hiddenAuthors,
      hiddenReplies: state.hiddenReplies,
      repliesDisabled: state.repliesDisabled,
    );
  }

  /// Next page of replies (scroll near the end / "Show more replies").
  /// No-op while loading, when exhausted, and after a failed page until
  /// [retryLoadMore]: scrolling must not retry a failing request.
  Future<void> loadMore() async {
    if (state.loadMoreError != null) return;
    await _loadPage();
  }

  /// The user tapped Retry under a failed page.
  Future<void> retryLoadMore() async {
    if (state.loadMoreError == null) return;
    _restarted = false;
    await _loadPage();
  }

  Future<void> _loadPage() async {
    final s = state;
    if (isClosed ||
        _pendingSort != null ||
        s.status != ThreadStatus.ready ||
        s.loadingMore ||
        !s.hasMore) {
      return;
    }
    final generation = _generation;
    _silentRequest++;
    emit(s.copyWith(loadingMore: true, clearLoadMoreError: true));
    try {
      final response = await _repository.getThread(
        _postId,
        pageToken: s.nextPageToken,
        sort: s.clientSorted ? pb.ReplySort.REPLY_SORT_UNSPECIFIED : s.sort,
      );
      if (isClosed || generation != _generation) return;
      // A reply the viewer added locally that the server now sends keeps
      // the server's position (replies are chronological).
      final pageIds = {for (final p in response.replies) p.post.postId};
      final local = _localReplies.intersection(pageIds);
      _localReplies.removeAll(local);
      final base = [
        for (final r in state.replies)
          if (!local.contains(r.post.postId)) r,
      ];
      final seen = {for (final r in base) r.post.postId};
      _restarted = false;
      emit(
        state.copyWith(
          replies: [
            ...base,
            for (final p in response.replies)
              if (seen.add(p.post.postId) &&
                  p.post.postId != s.focal?.post.postId)
                p,
          ],
          nextPageToken: response.nextPageToken,
          loadingMore: false,
        ),
      );
    } on ValidationException catch (e) {
      if (isClosed || generation != _generation) return;
      if (_restarted) {
        // The restart's own token was rejected too: stop, offer Retry.
        emit(state.copyWith(loadingMore: false, loadMoreError: e));
        return;
      }
      // Token expired or rejected: one cold restart, not a dead end.
      _restarted = true;
      await load();
    } on NotFoundException {
      if (isClosed || generation != _generation) return;
      emit(const ThreadState(status: ThreadStatus.notFound));
    } on FeatureDisabledException {
      if (isClosed || generation != _generation) return;
      emit(const ThreadState(status: ThreadStatus.disabled));
    } on AppException catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loadingMore: false, loadMoreError: e));
    }
  }

  /// Shares the thread's counters with every card; [requestedAt] is when
  /// the thread was asked for (an older answer never overrides a newer
  /// action or reply of the viewer's).
  void _publishCounters(pb.GetThreadResponse r, DateTime requestedAt) {
    final engagement = _engagement;
    if (engagement == null) return;
    final counters = <pb.PostCounters>[];
    void add(pb.PostView? view) {
      if (view == null) return;
      final p = view.post;
      if (p.postId.isEmpty) return;
      counters.add(
        pb.PostCounters(
          postId: p.postId,
          likeCount: p.likeCount,
          repostCount: p.repostCount,
          replyCount: p.replyCount,
          shareCount: p.shareCount,
          viewCount: p.viewCount,
        ),
      );
    }

    if (r.hasFocal()) add(r.focal);
    if (r.hasParent()) add(r.parent);
    if (r.hasRoot()) add(r.root);
    for (final p in r.authorThread) {
      add(p);
    }
    for (final p in r.replies) {
      add(p);
    }
    if (counters.isNotEmpty) {
      engagement.applyLiveCounters(counters, requestedAt: requestedAt);
    }
  }

  void _onRemoved(String postId) {
    final s = state;
    if (isClosed || s.status != ThreadStatus.ready || postId == _postId) {
      return;
    }
    final inReplies = s.replies.any((r) => r.post.postId == postId);
    final inAuthorThread = s.authorThread.any((r) => r.post.postId == postId);
    final inSubReplies = s.subReplies.values.any(
      (list) => list.any((r) => r.post.postId == postId),
    );
    final parentGone = s.parent?.post.postId == postId;
    final rootGone = s.root?.post.postId == postId;
    if (!inReplies &&
        !inAuthorThread &&
        !inSubReplies &&
        !parentGone &&
        !rootGone) {
      return;
    }
    emit(
      s.copyWith(
        authorThread: inAuthorThread
            ? [
                for (final r in s.authorThread)
                  if (r.post.postId != postId) r,
              ]
            : null,
        replies: inReplies
            ? [
                for (final r in s.replies)
                  if (r.post.postId != postId) r,
              ]
            : null,
        subReplies: inSubReplies
            ? {
                for (final entry in s.subReplies.entries)
                  entry.key: [
                    for (final r in entry.value)
                      if (r.post.postId != postId) r,
                  ],
              }
            : null,
        dropParent: parentGone,
        dropRoot: rootGone,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _removedSub.cancel();
    await _relationshipSub?.cancel();
    return super.close();
  }

  /// The viewer's own reply was created: show it at the end at once (a later
  /// page that carries it again is deduplicated).
  void replyPosted(pb.PostView reply) {
    if (state.status != ThreadStatus.ready) return;
    if (reply.post.isAuthorThread) {
      if (state.authorThread.any((r) => r.post.postId == reply.post.postId)) {
        return;
      }
      final base = state.authorThread.isNotEmpty
          ? state.authorThread
          : [if (state.focal != null) state.focal!];
      emit(state.copyWith(authorThread: [...base, reply]));
      return;
    }
    final nextSent = {...state.sentReplyIds, reply.post.postId};
    final topId = reply.post.topReplyId;
    if (topId.isNotEmpty && state.replies.any((r) => r.post.postId == topId)) {
      final existing = state.subReplies[topId] ?? const [];
      if (existing.any((r) => r.post.postId == reply.post.postId)) return;
      emit(
        state.copyWith(
          sentReplyIds: nextSent,
          subReplies: {
            ...state.subReplies,
            topId: [...existing, reply],
          },
        ),
      );
      return;
    }
    if (state.replies.any((r) => r.post.postId == reply.post.postId)) return;
    _localReplies.add(reply.post.postId);
    emit(
      state.copyWith(
        sentReplyIds: nextSent,
        replies: [...state.replies, reply],
      ),
    );
  }

  /// Replying turned out to be disabled: hide the composer only.
  void repliesBecameUnavailable() {
    if (!state.repliesDisabled) emit(state.copyWith(repliesDisabled: true));
  }

  /// Hides (blocked/muted) or restores an author's replies at once.
  void setAuthorHidden(String userId, {required bool hidden}) {
    if (userId.isEmpty) return;
    final next = {...state.hiddenAuthors};
    final changed = hidden ? next.add(userId) : next.remove(userId);
    if (changed) emit(state.copyWith(hiddenAuthors: next));
  }

  /// A moderator removed [replyId] from the community view: it leaves the
  /// open thread at once. [showReplyAgain] rolls it back.
  void hideReplyLocally(String replyId) {
    if (isClosed || state.hiddenReplies.contains(replyId)) return;
    emit(state.copyWith(hiddenReplies: {...state.hiddenReplies, replyId}));
  }

  void showReplyAgain(String replyId) {
    if (isClosed || !state.hiddenReplies.contains(replyId)) return;
    emit(
      state.copyWith(hiddenReplies: {...state.hiddenReplies}..remove(replyId)),
    );
  }

  pb.PostView? _findPost(String postId) {
    final s = state;
    if (s.focal?.post.postId == postId) return s.focal;
    if (s.parent?.post.postId == postId) return s.parent;
    if (s.root?.post.postId == postId) return s.root;
    for (final r in s.authorThread) {
      if (r.post.postId == postId) return r;
    }
    for (final r in s.replies) {
      if (r.post.postId == postId) return r;
    }
    for (final list in s.subReplies.values) {
      for (final r in list) {
        if (r.post.postId == postId) return r;
      }
    }
    return null;
  }

  /// Deletes the focal post (leaves the screen) or one of the loaded posts
  /// (removed in place). Failures are rethrown for the card's snackbar; a
  /// retry reuses the same idempotency key.
  Future<void> deletePost(String postId) async {
    final deletedView = _findPost(postId);
    final key = _deleteKeys.putIfAbsent(postId, _uuid.v4);
    await _repository.deletePost(postId: postId, idempotencyKey: key);
    _deleteKeys.remove(postId);
    final parentId = deletedView?.post.replyToPostId ?? '';
    if (parentId.isNotEmpty) {
      try {
        _repository.notifyReplyDeleted(parentId);
      } on Object {
        // Ignore on unstubbed test mocks.
      }
    }
    if (isClosed) return;
    if (postId == _postId) {
      emit(const ThreadState(status: ThreadStatus.deleted));
      return;
    }
    emit(
      state.copyWith(
        authorThread: [
          for (final r in state.authorThread)
            if (r.post.postId != postId) r,
        ],
        replies: [
          for (final r in state.replies)
            if (r.post.postId != postId) r,
        ],
        subReplies: {
          for (final entry in state.subReplies.entries)
            entry.key: [
              for (final r in entry.value)
                if (r.post.postId != postId) r,
            ],
        },
      ),
    );
  }
}
