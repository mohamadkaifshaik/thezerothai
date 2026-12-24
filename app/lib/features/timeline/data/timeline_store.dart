import 'dart:convert' show utf8;

import 'package:drift/drift.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/storage/app_database.dart';
import '../../../gen/dzeroth/common/v1/common.pb.dart' show MediaRef;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../domain/feed_key.dart';

/// Newest posts kept per feed (posts-and-timeline).
const kTimelineRetention = 500;

/// Past this many cached posts a feed is cut back to [kTimelineRetention]
/// even without a page boundary.
const kTimelineHardCap = 2 * kTimelineRetention;

/// A feed other than Home that has not been loaded for this long is dropped
/// from disk ([TimelineStore.evictUnusedFeeds]): every profile, List and
/// community the user ever opened would otherwise stay stored for good.
const kTimelineFeedEvictionAge = Duration(days: 14);

/// How many feeds keep their decoded rows between reads (Home's tabs and
/// the last few profiles or lists opened).
const kDecodedFeedCacheSize = 6;

/// One row of a cached feed: a post, or a gap marker between two runs of
/// posts (the "show more" row).
class TimelineEntry {
  const TimelineEntry.post(this.itemKey, this.sortKey, this.postView)
    : gapToken = null;
  const TimelineEntry.gap(this.itemKey, this.sortKey, String this.gapToken)
    : postView = null;

  final String itemKey;
  final String sortKey;
  final pb.PostView? postView;
  final String? gapToken;

  bool get isGap => gapToken != null;
}

/// What the UI renders from disk, with no network call.
class TimelineSnapshot {
  const TimelineSnapshot({
    this.entries = const [],
    this.sinceToken = '',
    this.olderPageToken = '',
    this.authorProtected = false,
  });

  /// The server said the feed's author is protected and the viewer is not
  /// approved: there are no entries, and the screen shows the
  /// protected view instead of an empty feed.
  final bool authorProtected;

  /// Newest first, posts and gap markers interleaved at their positions.
  final List<TimelineEntry> entries;
  final String sinceToken;
  final String olderPageToken;

  Iterable<pb.PostView> get posts => [
    for (final e in entries)
      if (e.postView != null) e.postView!,
  ];

  bool get hasMore => olderPageToken.isNotEmpty;
}

/// Zero-padded 19-digit id just below [postId], used to place a gap marker
/// directly under the oldest item above it. Ids stay strings (a 19-digit
/// Snowflake does not fit a JS number).
String sortKeyBelow(String postId) {
  final n = BigInt.tryParse(postId);
  if (n == null || n <= BigInt.zero) return postId;
  return (n - BigInt.one).toString().padLeft(postId.length, '0');
}

/// Persists timeline feeds in drift ([AppDatabase.timelineItemEntries] and
/// [AppDatabase.timelineStateEntries]) and implements every merge rule in
/// one place. Every method is one transaction, so a crash never leaves a
/// half-merged feed.
///
/// Rules: a post is stored once per feed, keyed by `post_id` (refreshes may
/// repeat items from the server's settle window); rows sort by
/// `post_id` descending; only the newest [kTimelineRetention] posts per feed
/// are kept.
class TimelineStore {
  TimelineStore(this._db);

  final AppDatabase _db;

  /// The rows each recent feed decoded on its last [read], by item key. A
  /// read runs after every refresh, page and gap fill; a row whose stored
  /// bytes did not change reuses its decoded view instead of decoding it
  /// again. Insertion order is recency; the oldest feed is dropped past
  /// [kDecodedFeedCacheSize]. Belongs to [_decodedSession] only.
  final Map<String, Map<String, _Decoded>> _decoded = {};
  int? _decodedSession;

  /// Generation of the signed-in session (the shared
  /// `AppDatabase.sessionEpoch`, also checked by the graph and identity
  /// caches). Every write takes the generation its caller started under and
  /// is dropped when the epoch ended since, so an in-flight request of a
  /// signed-out user can never write back after the cache was wiped
  /// (privacy, the privacy rule).
  int get session => _db.sessionEpoch.cacheValue;

  /// Ends the shared epoch; the one entry point is
  /// `TimelineRepository.clearSession`, called by `wipeSessionData`.
  void endSession() => _db.sessionEpoch.end();

  Future<void> _tx(int session, Future<void> Function() body) {
    return _db.transaction(() async {
      if (!_db.sessionEpoch.allowsCache(session)) return;
      await body();
    });
  }

  /// The newest post kept of every community feed on this device, by community
  /// id: what the viewer has seen of each.
  Future<Map<String, String>> newestCommunityPosts() async {
    final items = _db.timelineItemEntries;
    final newest = items.itemKey.max();
    final prefix = FeedKey.community('').value;
    final rows =
        await (_db.selectOnly(items)
              ..addColumns([items.feedKey, newest])
              ..where(
                items.feedKey.like('$prefix%') & items.payload.isNotNull(),
              )
              ..groupBy([items.feedKey]))
            .get();
    return {
      for (final row in rows)
        row.read(items.feedKey)!.substring(prefix.length): row.read(newest)!,
    };
  }

  Future<String> olderPageToken(FeedKey feed) async =>
      (await _state(feed))?.olderPageToken ?? '';

  Future<TimelineSnapshot> read(FeedKey feed) async {
    final rows =
        await (_db.select(_db.timelineItemEntries)
              ..where((t) => t.feedKey.equals(feed.value))
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    final entries = <TimelineEntry>[];
    final undecodable = <String>[];
    final previous = _decodedFor(feed);
    final decoded = <String, _Decoded>{};
    for (final row in rows) {
      final payload = row.payload;
      if (payload != null) {
        try {
          final kept = previous?[row.itemKey];
          final view = kept != null && _sameBytes(kept.bytes, payload)
              ? kept.view
              : pb.PostView.fromBuffer(payload);
          decoded[row.itemKey] = _Decoded(payload, view);
          entries.add(TimelineEntry.post(row.itemKey, row.sortKey, view));
        } catch (_) {
          // Undecodable row (schema drift): skip it and delete it below,
          // the next refresh re-fetches it.
          undecodable.add(row.itemKey);
        }
      } else if (row.gapToken != null) {
        entries.add(TimelineEntry.gap(row.itemKey, row.sortKey, row.gapToken!));
      }
    }
    _keepDecoded(feed, decoded);
    if (undecodable.isNotEmpty) {
      await (_db.delete(_db.timelineItemEntries)..where(
            (t) => t.feedKey.equals(feed.value) & t.itemKey.isIn(undecodable),
          ))
          .go();
    }
    final state = await _state(feed);
    return TimelineSnapshot(
      entries: entries,
      sinceToken: state?.sinceToken ?? '',
      olderPageToken: state?.olderPageToken ?? '',
    );
  }

  /// The decoded rows of [feed]'s last read in this session, if kept.
  Map<String, _Decoded>? _decodedFor(FeedKey feed) {
    if (_decodedSession != session) {
      _decoded.clear();
      _decodedSession = session;
      return null;
    }
    return _decoded[feed.value];
  }

  void _keepDecoded(FeedKey feed, Map<String, _Decoded> rows) {
    _decoded.remove(feed.value);
    _decoded[feed.value] = rows;
    while (_decoded.length > kDecodedFeedCacheSize) {
      _decoded.remove(_decoded.keys.first);
    }
  }

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Merges a `since_token` refresh response. A non-empty [gapPageToken]
  /// persists a gap row directly below the oldest returned post. Posts in
  /// [removedIds] (moderation removals and author deletes) are deleted from
  /// the feed first; empty while the server flag is off.
  ///
  /// [trim] false skips the retention cut: an automatic refresh while the
  /// user reads below the newest [kTimelineRetention] rows must not delete
  /// the rows under them. The next trimmed refresh, or [trim], cuts later.
  Future<void> applyRefresh(
    FeedKey feed, {
    required List<pb.PostView> posts,
    List<String> removedIds = const [],
    required String sinceToken,
    required String gapPageToken,
    required int session,
    bool trim = true,
  }) {
    return _tx(session, () async {
      if (removedIds.isNotEmpty) await _deletePosts(feed, removedIds);
      final valid = _valid(posts);
      await _upsertPosts(feed, valid);
      if (gapPageToken.isNotEmpty && valid.isNotEmpty) {
        await _putGap(feed, sortKeyBelow(valid.last.post.postId), gapPageToken);
      }
      await _saveState(feed, sinceToken: sinceToken);
      if (trim) await _prune(feed);
    });
  }

  /// Rewrites the saved rows of [feed] that [posts] carries again (fresh
  /// signed media links, counters), adding no row, gap or token and deleting
  /// nothing: the rows the user is reading stay where they are.
  Future<void> relinkRows(
    FeedKey feed, {
    required List<pb.PostView> posts,
    required int session,
  }) {
    return _tx(session, () async {
      final existing = await _postIds(feed);
      await _upsertPosts(feed, [
        for (final view in _valid(posts))
          if (existing.contains(view.post.postId)) view,
      ]);
    });
  }

  /// Cuts [feed] back to [kTimelineRetention] rows (see [_prune]). Scrolling
  /// adds older pages without a cut, so a long session can leave a feed far
  /// past the hard cap; the repository trims each feed the first time it is
  /// read in a session, before anything of it is on screen.
  Future<void> trim(FeedKey feed, {required int session}) =>
      _tx(session, () => _prune(feed));

  /// Drops every feed whose state was last written before [before], except
  /// the feeds in [keep] (Home). A feed's state is written by every refresh,
  /// cold open and older page, so this is the last time it was loaded.
  Future<void> evictUnusedFeeds({
    required DateTime before,
    Set<String> keep = const {},
    required int session,
  }) {
    return _tx(session, () async {
      final stale = await (_db.select(
        _db.timelineStateEntries,
      )..where((t) => t.updatedAt.isSmallerThanValue(before))).get();
      final keys = [
        for (final row in stale)
          if (!keep.contains(row.feedKey)) row.feedKey,
      ];
      if (keys.isEmpty) return;
      await (_db.delete(
        _db.timelineItemEntries,
      )..where((t) => t.feedKey.isIn(keys))).go();
      await (_db.delete(
        _db.timelineStateEntries,
      )..where((t) => t.feedKey.isIn(keys))).go();
    });
  }

  /// Deletes from [feed] every post by [userId], and every repost or quote of
  /// one of their posts: the caller muted or blocked them. Hiding them in
  /// memory alone would bring them back after a restart, before the next
  /// refresh (whose since token the server then retires).
  Future<void> removeAuthorPosts(
    FeedKey feed,
    String userId, {
    required int session,
  }) {
    return _tx(session, () async {
      if (userId.isEmpty) return;
      final needle = utf8.encode(userId);
      final rows =
          await (_db.select(_db.timelineItemEntries)..where(
                (t) => t.feedKey.equals(feed.value) & t.payload.isNotNull(),
              ))
              .get();
      final doomed = <String>[];
      for (final row in rows) {
        final payload = row.payload;
        // Most rows cannot hold the id at all: skip them without decoding.
        if (payload == null || !_holds(payload, needle)) continue;
        final pb.PostView view;
        try {
          view = pb.PostView.fromBuffer(payload);
        } catch (_) {
          continue; // [read] drops it.
        }
        final post = view.post;
        if (post.author.userId == userId ||
            (post.hasEmbedded() && post.embedded.author.userId == userId)) {
          doomed.add(row.itemKey);
        }
      }
      if (doomed.isNotEmpty) await _deletePosts(feed, doomed);
    });
  }

  /// Merges a cold-open response (no tokens sent).
  ///
  /// - [replace] false: the page is merged into the cache. If the cache was
  ///   empty its `next_page_token` becomes the scroll token. If it was not,
  ///   the page's `next_page_token` is stored as a gap row below the page
  ///   unless the page already reached a cached post (nothing missing).
  /// - [replace] true: the feed is rebuilt from this page (a rejected
  ///   `since_token` or `page_token`; the
  ///   old gap tokens are unusable and cached cards may be removed ones).
  ///   Runs in one transaction after the fetch, so the old feed stays
  ///   visible if the cold open fails.
  Future<void> applyColdOpen(
    FeedKey feed, {
    required List<pb.PostView> posts,
    required String sinceToken,
    required String nextPageToken,
    bool replace = false,
    required int session,
  }) {
    return _tx(session, () async {
      if (replace) await _deleteFeedRows(feed);
      final existing = await _postIds(feed);
      // Stop at the first post already cached: the page is contiguous with
      // the cache from there down, so nothing below it is merged and no gap
      // is needed.
      final fresh = <pb.PostView>[];
      var reachedCached = false;
      for (final view in _valid(posts)) {
        if (existing.contains(view.post.postId)) {
          reachedCached = true;
          break;
        }
        fresh.add(view);
      }
      await _upsertPosts(feed, fresh);
      if (existing.isEmpty) {
        if (fresh.isNotEmpty && nextPageToken.isNotEmpty) {
          await _setPageToken(feed, fresh.last.post.postId, nextPageToken);
        }
        await _saveState(
          feed,
          sinceToken: sinceToken,
          olderPageToken: nextPageToken,
        );
      } else {
        if (!reachedCached && nextPageToken.isNotEmpty && fresh.isNotEmpty) {
          await _putGap(
            feed,
            sortKeyBelow(fresh.last.post.postId),
            nextPageToken,
          );
        }
        await _saveState(feed, sinceToken: sinceToken);
      }
      await _prune(feed);
    });
  }

  /// Merges a scroll-down page into the tail.
  Future<void> applyOlderPage(
    FeedKey feed, {
    required List<pb.PostView> posts,
    required String nextPageToken,
    required int session,
  }) {
    return _tx(session, () async {
      final valid = _valid(posts);
      await _upsertPosts(feed, valid);
      if (valid.isNotEmpty && nextPageToken.isNotEmpty) {
        await _setPageToken(feed, valid.last.post.postId, nextPageToken);
      }
      await _saveState(feed, olderPageToken: nextPageToken);
    });
  }

  /// Merges one page that fills the gap row [gapItemKey]. Merging stops at
  /// the first post already cached (the gap is then closed);
  /// otherwise the gap row moves below the page with the new token, or is
  /// removed when `next_page_token` is empty.
  Future<void> applyGapPage(
    FeedKey feed,
    String gapItemKey, {
    required List<pb.PostView> posts,
    required String nextPageToken,
    required int session,
  }) {
    return _tx(session, () async {
      final gap =
          await (_db.select(_db.timelineItemEntries)..where(
                (t) =>
                    t.feedKey.equals(feed.value) & t.itemKey.equals(gapItemKey),
              ))
              .getSingleOrNull();
      final existing = await _postIds(feed);
      final fresh = <pb.PostView>[];
      var reachedCached = false;
      for (final view in _valid(posts)) {
        if (existing.contains(view.post.postId)) {
          reachedCached = true;
          break;
        }
        fresh.add(view);
      }
      await _upsertPosts(feed, fresh);
      if (gap != null) await _deleteItem(feed, gapItemKey);
      if (!reachedCached && nextPageToken.isNotEmpty) {
        final key = fresh.isNotEmpty
            ? sortKeyBelow(fresh.last.post.postId)
            : gap?.sortKey;
        if (key != null) await _putGap(feed, key, nextPageToken);
      }
    });
  }

  /// Drops the stored `since_token` (it was rejected, D14).
  Future<void> clearSince(FeedKey feed, {required int session}) =>
      _tx(session, () => _saveState(feed, sinceToken: '', replaceSince: true));

  /// removePost / removeFeed are intentionally unguarded: deletes can never
  /// leak one user's data into another's cache.
  ///
  /// Removes [postId] from every cached feed (post NOT_FOUND on open, or
  /// the caller deleted it).
  Future<void> removePost(String postId) {
    return (_db.delete(
      _db.timelineItemEntries,
    )..where((t) => t.itemKey.equals(postId))).go();
  }

  /// Writes the caller's own like/repost result into every cached copy of
  /// [postId], so a restart does not show an unliked post
  /// the caller liked: a since-refresh never re-sends old rows. Null
  /// arguments leave that field alone. Rows that are REPOSTs of [postId]
  /// (their id differs) are not touched; their flags refresh with the feed.
  ///
  /// Guarded like every write: dropped when the session ended since
  /// [session] was read.
  Future<void> patchEngagement({
    required String postId,
    required int session,
    bool? liked,
    bool? reposted,
    int? likeCount,
    int? repostCount,
  }) {
    return _tx(session, () async {
      final rows = await (_db.select(
        _db.timelineItemEntries,
      )..where((t) => t.itemKey.equals(postId) & t.payload.isNotNull())).get();
      for (final row in rows) {
        final payload = row.payload;
        if (payload == null) continue;
        final view = pb.PostView.fromBuffer(payload);
        if (liked != null) view.likedByViewer = liked;
        if (reposted != null) view.repostedByViewer = reposted;
        if (likeCount != null) view.post.likeCount = Int64(likeCount);
        if (repostCount != null) view.post.repostCount = Int64(repostCount);
        await (_db.update(_db.timelineItemEntries)..where(
              (t) => t.feedKey.equals(row.feedKey) & t.itemKey.equals(postId),
            ))
            .write(
              TimelineItemEntriesCompanion(
                payload: Value(Uint8List.fromList(view.writeToBuffer())),
              ),
            );
      }
    });
  }

  /// Writes the newly signed [media] of [postId] into every cached copy of it,
  /// quotes and reposts that embed it included, so a restart does not start
  /// from links that have run out. A since-refresh never re-sends old rows.
  Future<void> patchMedia({
    required String postId,
    required List<MediaRef> media,
    required int session,
  }) {
    return _tx(session, () async {
      if (media.isEmpty || postId.isEmpty) return;
      final rows = await (_db.select(
        _db.timelineItemEntries,
      )..where((t) => t.payload.isNotNull())).get();
      final needle = utf8.encode(postId);
      for (final row in rows) {
        final payload = row.payload;
        // Runs on every post open over every stored feed: only rows whose
        // bytes hold the id (the post, or a quote or repost of it) are
        // decoded.
        if (payload == null || !_holds(payload, needle)) continue;
        final pb.PostView view;
        try {
          view = pb.PostView.fromBuffer(payload);
        } catch (_) {
          continue; // [read] drops it.
        }
        final List<MediaRef> target;
        if (view.post.postId == postId) {
          target = view.post.media;
        } else if (view.post.hasEmbedded() &&
            view.post.embedded.postId == postId) {
          target = view.post.embedded.media;
        } else {
          continue;
        }
        // A withheld or edited copy keeps what it has.
        if (target.length != media.length || listEquals(target, media)) {
          continue;
        }
        target
          ..clear()
          ..addAll(media);
        await (_db.update(_db.timelineItemEntries)..where(
              (t) =>
                  t.feedKey.equals(row.feedKey) & t.itemKey.equals(row.itemKey),
            ))
            .write(
              TimelineItemEntriesCompanion(
                payload: Value(Uint8List.fromList(view.writeToBuffer())),
              ),
            );
      }
    });
  }

  /// Writes an updated article preview into every cached copy of the post
  /// [postId] (its author changed the published article). Quotes and reposts
  /// keep the preview they embedded, as they keep the rest of the post.
  Future<void> patchArticle({
    required String postId,
    required pb.ArticlePreview article,
    required int session,
  }) {
    return _tx(session, () async {
      if (postId.isEmpty) return;
      final rows = await (_db.select(
        _db.timelineItemEntries,
      )..where((t) => t.itemKey.equals(postId) & t.payload.isNotNull())).get();
      for (final row in rows) {
        final payload = row.payload;
        if (payload == null) continue;
        final pb.PostView view;
        try {
          view = pb.PostView.fromBuffer(payload);
        } catch (_) {
          continue; // [read] drops it.
        }
        if (view.post.postId != postId || !view.post.hasArticle()) continue;
        view.post.article = article;
        await (_db.update(_db.timelineItemEntries)..where(
              (t) =>
                  t.feedKey.equals(row.feedKey) & t.itemKey.equals(row.itemKey),
            ))
            .write(
              TimelineItemEntriesCompanion(
                payload: Value(Uint8List.fromList(view.writeToBuffer())),
              ),
            );
      }
    });
  }

  /// Forgets a feed entirely (its user is gone, or blocks the caller).
  Future<void> removeFeed(FeedKey feed) {
    return _db.transaction(() async {
      await _deleteFeedRows(feed);
      await (_db.delete(
        _db.timelineStateEntries,
      )..where((t) => t.feedKey.equals(feed.value))).go();
    });
  }

  /// Puts a post the caller just created at the top of every feed that has
  /// already been loaded (has a `since_token`). The next refresh returns it
  /// again and the merge dedupes it. Feeds never loaded stay empty, so a
  /// cold start never shows a one-post feed.
  Future<void> insertOwnPost(
    pb.PostView view, {
    required Iterable<FeedKey> feeds,
    required int session,
  }) {
    return _tx(session, () async {
      if (view.post.postId.isEmpty) return;
      for (final feed in feeds) {
        final state = await _state(feed);
        if (state == null || state.sinceToken.isEmpty) continue;
        await _upsertPosts(feed, [view]);
        await _prune(feed);
      }
    });
  }

  // --- internals -----------------------------------------------------------

  /// Whether [bytes] contain [needle]. A post id or user id is stored as a
  /// plain UTF-8 string field, so a row without these bytes cannot refer to
  /// it: a cheap test before decoding a row.
  static bool _holds(List<int> bytes, List<int> needle) {
    final n = needle.length;
    if (n == 0) return true;
    final last = bytes.length - n;
    final first = needle[0];
    for (var i = 0; i <= last; i++) {
      if (bytes[i] != first) continue;
      var j = 1;
      while (j < n && bytes[i + j] == needle[j]) {
        j++;
      }
      if (j == n) return true;
    }
    return false;
  }

  List<pb.PostView> _valid(List<pb.PostView> views) => [
    for (final v in views)
      if (v.post.postId.isNotEmpty) v,
  ];

  Future<CachedTimelineState?> _state(FeedKey feed) {
    return (_db.select(
      _db.timelineStateEntries,
    )..where((t) => t.feedKey.equals(feed.value))).getSingleOrNull();
  }

  /// Updates the state row. A null/empty token leaves the stored one alone
  /// (a response with no `since_token` must not erase the old one) unless
  /// [replaceSince] is set.
  Future<void> _saveState(
    FeedKey feed, {
    String? sinceToken,
    String? olderPageToken,
    bool replaceSince = false,
  }) async {
    final old = await _state(feed);
    final since = replaceSince
        ? (sinceToken ?? '')
        : ((sinceToken == null || sinceToken.isEmpty)
              ? (old?.sinceToken ?? '')
              : sinceToken);
    await _db
        .into(_db.timelineStateEntries)
        .insertOnConflictUpdate(
          TimelineStateEntriesCompanion.insert(
            feedKey: feed.value,
            sinceToken: Value(since),
            olderPageToken: Value(olderPageToken ?? old?.olderPageToken ?? ''),
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<Set<String>> _postIds(FeedKey feed) async {
    final rows =
        await (_db.select(_db.timelineItemEntries)..where(
              (t) => t.feedKey.equals(feed.value) & t.payload.isNotNull(),
            ))
            .get();
    return {for (final r in rows) r.itemKey};
  }

  Future<void> _upsertPosts(FeedKey feed, List<pb.PostView> views) async {
    if (views.isEmpty) return;
    await _db.batch((b) {
      b.insertAllOnConflictUpdate(_db.timelineItemEntries, [
        for (final v in views)
          TimelineItemEntriesCompanion.insert(
            feedKey: feed.value,
            itemKey: v.post.postId,
            sortKey: v.post.postId,
            payload: Value(Uint8List.fromList(v.writeToBuffer())),
          ),
      ]);
    });
  }

  Future<void> _putGap(FeedKey feed, String sortKey, String token) {
    return _db
        .into(_db.timelineItemEntries)
        .insertOnConflictUpdate(
          TimelineItemEntriesCompanion.insert(
            feedKey: feed.value,
            itemKey: 'gap:$sortKey',
            sortKey: sortKey,
            gapToken: Value(token),
          ),
        );
  }

  Future<void> _deleteItem(FeedKey feed, String itemKey) {
    return (_db.delete(_db.timelineItemEntries)..where(
          (t) => t.feedKey.equals(feed.value) & t.itemKey.equals(itemKey),
        ))
        .go();
  }

  Future<void> _deletePosts(FeedKey feed, List<String> postIds) {
    return (_db.delete(_db.timelineItemEntries)..where(
          (t) =>
              t.feedKey.equals(feed.value) &
              t.itemKey.isIn(postIds) &
              t.payload.isNotNull(),
        ))
        .go();
  }

  Future<void> _deleteFeedRows(FeedKey feed) {
    return (_db.delete(
      _db.timelineItemEntries,
    )..where((t) => t.feedKey.equals(feed.value))).go();
  }

  /// Stores [token] on post row [postId]: the `next_page_token` of the page
  /// that row ended, so a trim can cut right after it and scrolling resumes
  /// from there.
  Future<void> _setPageToken(FeedKey feed, String postId, String token) {
    return (_db.update(_db.timelineItemEntries)..where(
          (t) => t.feedKey.equals(feed.value) & t.itemKey.equals(postId),
        ))
        .write(TimelineItemEntriesCompanion(pageToken: Value(token)));
  }

  /// Retention, run only on refresh, cold open and own-post insert (never
  /// while the user scrolls, or the page just fetched would be cut away).
  ///
  /// Keeps at least the newest [kTimelineRetention] posts and trims at a
  /// page boundary: the cut is the first row at or after the limit that
  /// carries a page token, and the scroll token becomes that row's token, so
  /// scrolling continues with no hole. When there is no such row below the
  /// hard cap ([kTimelineHardCap]) and the feed is past it, the cut is made
  /// at the limit anyway and the scroll token is cleared (a dead end, only in
  /// this rare case; gap tokens are never reused as page tokens).
  Future<void> _prune(FeedKey feed) async {
    final rows =
        await (_db.select(_db.timelineItemEntries)
              ..where(
                (t) => t.feedKey.equals(feed.value) & t.payload.isNotNull(),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.sortKey)]))
            .get();
    if (rows.length <= kTimelineRetention) return;
    for (var i = kTimelineRetention - 1; i < rows.length; i++) {
      if (i >= kTimelineHardCap) break;
      final token = rows[i].pageToken;
      if (token == null || token.isEmpty) continue;
      if (i == rows.length - 1) return; // nothing below the cut
      await _cutBelow(feed, rows[i].sortKey);
      await _saveState(feed, olderPageToken: token);
      return;
    }
    if (rows.length > kTimelineHardCap) {
      await _cutBelow(feed, rows[kTimelineRetention - 1].sortKey);
      await _saveState(feed, olderPageToken: '');
    }
  }

  /// Deletes every row (posts and gap markers) sorted below [sortKey].
  Future<void> _cutBelow(FeedKey feed, String sortKey) {
    return (_db.delete(_db.timelineItemEntries)..where(
          (t) =>
              t.feedKey.equals(feed.value) &
              t.sortKey.isSmallerThanValue(sortKey),
        ))
        .go();
  }
}

/// A row's stored bytes and the view decoded from them.
class _Decoded {
  const _Decoded(this.bytes, this.view);

  final Uint8List bytes;
  final pb.PostView view;
}
