import 'package:flutter/foundation.dart';

import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;

/// The viewer's like/repost state and the counts of one engagement target,
/// plus whether a request for it is in flight.
///
/// A count is `null` while it is unknown: a REPOST row carries the counters
/// of the REPOST doc (always 0, plan D17), not of the original it points to,
/// so the client shows no number there until the server answers an action
/// with the real ones (and never spends a `GetPost` per row to find out).
@immutable
class EngagementEntry {
  const EngagementEntry({
    required this.liked,
    required this.reposted,
    this.likeCount,
    this.repostCount,
    this.shareCount,
    this.likeBusy = false,
    this.repostBusy = false,
    this.base,
    this.actedAt,
  });

  /// How long after the viewer's own action (or the server's answer to it)
  /// the entry wins over any row. A feed row can carry the viewer's
  /// like/repost flags from a per-instance cache up to a minute old, so a
  /// row read just after a like can still say "not liked"; without the hold
  /// the heart would flip back until the cache expires (audit E-09).
  static const holdAfterAction = Duration(seconds: 90);

  /// The state a feed row describes: [pb.PostView.likedByViewer] and
  /// friends. For a REPOST item the flags describe the original (the proto
  /// says so) and the counts are unknown.
  factory EngagementEntry.fromView(pb.PostView view) {
    final isRepost = view.post.kind == PostKind.POST_KIND_REPOST;
    return EngagementEntry(
      liked: view.likedByViewer,
      reposted: view.repostedByViewer,
      likeCount: isRepost ? null : view.post.likeCount.toInt(),
      repostCount: isRepost ? null : view.post.repostCount.toInt(),
      shareCount: isRepost ? null : view.post.shareCount.toInt(),
    );
  }

  final bool liked;
  final bool reposted;
  final int? likeCount;
  final int? repostCount;

  /// Distinct accounts that shared the post (`Post.share_count`); null for a
  /// REPOST row until a share answer brings the real number.
  final int? shareCount;
  final bool likeBusy;
  final bool repostBusy;

  /// What the feed row said when this entry was created. When a refreshed
  /// row says something else, the server's newer data wins over the entry
  /// (see [matches]), so a count never freezes at the value of the user's
  /// own last action.
  final EngagementEntry? base;

  /// When the viewer last acted on the target or the server last answered
  /// such an action; null when the entry carries no action of the viewer's.
  /// See [holdAfterAction]. Like [base], not part of equality: it never
  /// changes what a card draws by itself.
  final DateTime? actedAt;

  bool get busy => likeBusy || repostBusy;

  /// The same like/repost state and counts, ignoring in-flight flags and
  /// [base].
  bool sameState(EngagementEntry other) =>
      liked == other.liked &&
      reposted == other.reposted &&
      likeCount == other.likeCount &&
      repostCount == other.repostCount &&
      shareCount == other.shareCount;

  /// Whether two rows describe the same server state: the same flags, and
  /// the same value for every count that both know. A REPOST row knows no
  /// counts (see the class comment), so it agrees with a row of the original
  /// that has the same flags: liking from the REPOST row and then seeing the
  /// original's row keeps the like (audit E-06).
  bool agreesWith(EngagementEntry other) =>
      liked == other.liked &&
      reposted == other.reposted &&
      _sameWhenKnown(likeCount, other.likeCount) &&
      _sameWhenKnown(repostCount, other.repostCount) &&
      _sameWhenKnown(shareCount, other.shareCount);

  static bool _sameWhenKnown(int? a, int? b) =>
      a == null || b == null || a == b;

  /// Whether [at] is within [holdAfterAction] of [actedAt].
  bool heldAt(DateTime at) {
    final acted = actedAt;
    return acted != null && at.difference(acted) < holdAfterAction;
  }

  /// Whether this entry is still newer than [view]: a request is running,
  /// the viewer acted less than [holdAfterAction] ago ([now], default the
  /// current time), or the row still agrees with what it said when the
  /// entry was created ([agreesWith]).
  bool matches(pb.PostView view, {DateTime? now}) {
    if (busy) return true;
    if (heldAt(now ?? DateTime.now())) return true;
    final b = base;
    return b == null || b.agreesWith(EngagementEntry.fromView(view));
  }

  /// Whether [view] says something else than the row this entry started
  /// from while no request runs: the row is newer for the counts even when
  /// the entry's flags still win ([matches] within [holdAfterAction]).
  bool rowIsNewer(pb.PostView view) {
    if (busy) return false;
    final b = base;
    return b != null && !b.agreesWith(EngagementEntry.fromView(view));
  }

  /// A copy with the given fields replaced; a null argument keeps the field
  /// (a known count never goes back to unknown).
  EngagementEntry copyWith({
    bool? liked,
    bool? reposted,
    int? likeCount,
    int? repostCount,
    int? shareCount,
    bool? likeBusy,
    bool? repostBusy,
  }) => EngagementEntry(
    liked: liked ?? this.liked,
    reposted: reposted ?? this.reposted,
    likeCount: likeCount ?? this.likeCount,
    repostCount: repostCount ?? this.repostCount,
    shareCount: shareCount ?? this.shareCount,
    likeBusy: likeBusy ?? this.likeBusy,
    repostBusy: repostBusy ?? this.repostBusy,
    base: base,
    actedAt: actedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is EngagementEntry &&
      other.liked == liked &&
      other.reposted == reposted &&
      other.likeCount == likeCount &&
      other.repostCount == repostCount &&
      other.shareCount == shareCount &&
      other.likeBusy == likeBusy &&
      other.repostBusy == repostBusy;

  @override
  int get hashCode => Object.hash(
    liked,
    reposted,
    likeCount,
    repostCount,
    shareCount,
    likeBusy,
    repostBusy,
  );
}

/// The id a like/repost/quote acts on: the original for a REPOST item
/// (acting on a REPOST acts on its original), else the post
/// itself. Empty when a REPOST has no usable embed.
String engagementTargetId(pb.Post post) {
  if (post.kind == PostKind.POST_KIND_REPOST) {
    return post.hasEmbedded() && !post.embedded.unavailable
        ? post.embedded.postId
        : '';
  }
  return post.postId;
}
