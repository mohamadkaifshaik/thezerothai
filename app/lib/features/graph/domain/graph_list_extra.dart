import 'package:flutter/foundation.dart';

/// What whoever opens `/profile/:handle/followers` or `.../following` already
/// knows about the person: their uid (so the screen needs no `GetProfile`),
/// their display name (the page's title, the handle its subtitle) and their
/// tick bits (the title's tick). A deep link or a reload carries none of it
/// and the screen falls back to resolving the uid and titling itself with
/// the `@handle`, with no tick.
@immutable
class GraphListExtra {
  const GraphListExtra({
    required this.userId,
    required this.displayName,
    this.verified = false,
    this.subscriptionVerified = false,
    this.followersCount,
    this.followingCount,
  });

  final String userId;
  final String displayName;

  /// The person's `Profile.verified` (a brand) and `subscription_verified`
  /// (a Plus subscriber).
  final bool verified;
  final bool subscriptionVerified;

  /// The sizes of the two lists, for their tabs.
  final int? followersCount;
  final int? followingCount;
}
