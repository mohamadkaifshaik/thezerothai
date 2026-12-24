import 'package:flutter/widgets.dart';

import '../router/app_router.dart';
import 'native_share.dart';

/// The link people send to others for one post: [origin] plus the in-app post
/// route (`AppRouter.postPath`), nothing else. No query, fragment, token or
/// user id; the recipient's open costs the existing GetPost / GetThread rows.
///
/// Pass the id of the post to open: the original's id for a REPOST row
/// (`engagementTargetId`). [origin] is `AppConfig.shareOrigin` (no trailing
/// slash).
String postShareUrl(String postId, {required String origin}) =>
    '$origin${AppRouter.postPath(postId)}';

/// What the share menu needs from the app: the public [origin] for links and
/// the [nativeShare] sheet. Built once in bootstrap from `AppConfig`, handed
/// down with [ShareLinksScope].
class ShareLinks {
  const ShareLinks({
    required this.origin,
    this.nativeShare = const SharePlusNativeShare(),
  });

  final String origin;
  final NativeShare nativeShare;

  /// The shareable link of [postId] (see [postShareUrl]).
  String postUrl(String postId) => postShareUrl(postId, origin: origin);

  /// The shareable link of the plan [beaconId]: [origin] plus the in-app plan
  /// route, nothing else.
  String planUrl(String beaconId) => '$origin${AppRouter.planPath(beaconId)}';

  /// The shareable link of the community [communityId]: [origin] plus the
  /// in-app community route, nothing else.
  String communityUrl(String communityId) =>
      '$origin${AppRouter.communityPath(communityId)}';

  /// The shareable link of the public List [listId]: [origin] plus the in-app
  /// List route, nothing else.
  String listUrl(String listId) => '$origin${AppRouter.listPath(listId)}';

  String articleUrl(String articleId) =>
      '$origin${AppRouter.articlePath(articleId)}';

  /// The shareable link of the profile @[handle]: [origin] plus the in-app
  /// profile route, nothing else (no id, query or token).
  String profileUrl(String handle) => '$origin${AppRouter.profilePath(handle)}';

  /// The shareable link of a regional Top-10 rankings board (no uid or publicId).
  String rankingsBoardUrl({
    required String scope,
    required String geoCode,
    required String window,
    required String category,
  }) =>
      '$origin${AppRouter.rankingsBoardPath(scope: scope, geoCode: geoCode, window: window, category: category)}';

  /// The shareable link of an individual creator's rank card, addressed strictly
  /// by public @[handle] (never Firebase uid or publicId).
  String creatorRankUrl(String handle, {String window = 'week'}) =>
      '$origin${AppRouter.creatorRankPath(handle, window: window)}';
}

/// Hands [ShareLinks] to the post action row. A tree without a scope offers
/// no Share action at all (a card shown by itself, an isolated widget test),
/// never a broken one.
class ShareLinksScope extends InheritedWidget {
  const ShareLinksScope({super.key, this.links, required super.child});

  /// Null (tests, an unconfigured host) means no Share action anywhere below.
  final ShareLinks? links;

  /// The nearest [ShareLinks], or null without a scope.
  static ShareLinks? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShareLinksScope>()?.links;

  @override
  bool updateShouldNotify(ShareLinksScope oldWidget) =>
      links != oldWidget.links;
}
