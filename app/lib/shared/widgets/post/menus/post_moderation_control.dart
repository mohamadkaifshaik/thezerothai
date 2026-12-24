import 'package:flutter/foundation.dart';

import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;

/// What a post's overflow menu needs to offer "Remove from Community" to a
/// community moderator. The community screen builds one
/// only when the server's `viewer_role` says the viewer moderates, and hands it
/// down like a `PostPinControl`; a null control means the menu has no
/// moderator row, so every other screen is unchanged.
///
/// Presentation only: the callbacks do the work (optimistic local removal, one
/// RPC) and throw an `AppException` on failure.
@immutable
class PostModerationControl {
  const PostModerationControl({
    required this.communityId,
    required this.communityName,
    required this.onHide,
    required this.onRestore,
    this.repliesOnly = false,
    this.pinnedPostIds = const <String>[],
    this.onSetPin,
    this.rules = const <String>[],
  });

  /// The community whose feed this is. Only its own posts get the row.
  final String communityId;
  final String communityName;

  /// Hides [postId] from the community view, with the moderator's reason (""
  /// for none); throws on failure.
  final Future<void> Function(String postId, String reason) onHide;

  /// The titles of the community's rules, to pick a reason from.
  final List<String> rules;

  /// Restores [postId] (the snackbar's Undo); throws on failure.
  final Future<void> Function(String postId) onRestore;

  /// The control of a community conversation's open
  /// thread. A reply carries no community label of its own, so the row goes to
  /// every reply instead. The thread screen builds one only for the root's
  /// community and a `viewer_role` of owner or moderator; the server still
  /// refuses what the role may not do (F16 `not_owner`).
  final bool repliesOnly;

  /// The community's pins, newest first (`Community.pinned_post_ids`).
  final List<String> pinnedPostIds;

  /// Pins (`true`) or unpins a root post of this community; throws on
  /// failure. Null: the menu has no pin row (a thread, or no pin support).
  final Future<void> Function(String postId, bool pinned)? onSetPin;

  bool isPinned(String postId) => pinnedPostIds.contains(postId);

  /// The menu of [post] has "Pin to Community" / "Unpin from Community": a
  /// root post or quote labelled with this community, on the feed's control.
  /// The pin cap is the server's (LIMIT_REACHED `community_pins`).
  bool offersPinRowFor(pb.Post post) =>
      onSetPin != null &&
      !repliesOnly &&
      post.kind != PostKind.POST_KIND_REPLY &&
      post.kind != PostKind.POST_KIND_REPOST &&
      offersRowFor(post);

  /// The menu of [post] has the row: a reply (replies-only control), or a post
  /// labelled with this community.
  bool offersRowFor(pb.Post post) => repliesOnly
      ? post.kind == PostKind.POST_KIND_REPLY || post.replyToPostId.isNotEmpty
      : post.hasCommunity() && post.community.id == communityId;
}
