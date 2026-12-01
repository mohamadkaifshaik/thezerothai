import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;

/// Maximum distinct users kept in the session-wide live identity overlay.
const kMaxUserSummaries = 2000;

/// Live identity fields overlaid onto frozen protobuf [common.AuthorSnapshot]
/// copies across timelines, replies, notifications, and conversations.
///
/// Immutable value object so `context.select` rebuilds a row only when that
/// specific user's display name, handle, or avatar actually changes.
@immutable
class UserSummary {
  const UserSummary({
    required this.userId,
    required this.displayName,
    required this.handle,
    required this.avatarUrl,
    required this.avatarThumbUrl,
  });

  factory UserSummary.fromProfile(identity.Profile profile) => UserSummary(
    userId: profile.userId,
    displayName: profile.displayName,
    handle: profile.handle,
    avatarUrl: profile.avatarUrl,
    avatarThumbUrl: profile.avatarThumbUrl,
  );

  final String userId;
  final String displayName;
  final String handle;
  final String avatarUrl;
  final String avatarThumbUrl;

  /// Best small avatar URL for feed rows, replies, notifications, and DMs.
  String get preferredThumbUrl =>
      avatarThumbUrl.isNotEmpty ? avatarThumbUrl : avatarUrl;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserSummary &&
          other.userId == userId &&
          other.displayName == displayName &&
          other.handle == handle &&
          other.avatarUrl == avatarUrl &&
          other.avatarThumbUrl == avatarThumbUrl;

  @override
  int get hashCode =>
      Object.hash(userId, displayName, handle, avatarUrl, avatarThumbUrl);
}

/// Session-wide bounded LRU overlay of the freshest known [UserSummary] per
/// user id.
///
/// Fed by `OnboardingBloc` (own profile load/edit) and `ProfileCubit` (visited
/// profiles). Consumed selectively via [watchUserSummary] so updating a
/// profile picture or display name propagates immediately to every mounted
/// post card, reply, notification, and conversation row with 0 extra RPCs.
///
/// Cleared on sign-out and `public_ids` transitions via `AccountSessionReset`.
class UserSummaryCubit extends Cubit<Map<String, UserSummary>> {
  UserSummaryCubit({this.maxEntries = kMaxUserSummaries}) : super(const {});

  final int maxEntries;

  /// Records the freshest known profile for [profile.userId].
  ///
  /// No-op when [profile.userId] is empty or the stored summary is already
  /// identical (avoids unnecessary widget rebuilds).
  void putProfile(identity.Profile profile) {
    if (profile.userId.isEmpty) return;
    putSummary(UserSummary.fromProfile(profile));
  }

  /// Records [summary] in the LRU map.
  void putSummary(UserSummary summary) {
    if (summary.userId.isEmpty) return;
    final existing = state[summary.userId];
    if (existing == summary) return;
    final next = Map<String, UserSummary>.of(state);
    // Re-insert so recently updated entries move to the MRU end.
    next.remove(summary.userId);
    next[summary.userId] = summary;
    while (next.length > maxEntries) {
      next.remove(next.keys.first);
    }
    emit(Map.unmodifiable(next));
  }

  /// Drops all cached summaries on sign-out, account switch, or public-id flip.
  void reset() {
    if (state.isEmpty) return;
    emit(const {});
  }
}

/// Returns the mounted [UserSummaryCubit] without subscribing, or `null` when
/// no provider exists above [context] (for example in standalone widget tests).
UserSummaryCubit? maybeReadUserSummaryCubit(BuildContext context) {
  try {
    return BlocProvider.of<UserSummaryCubit>(context, listen: false);
  } on Object {
    return null;
  }
}

/// Returns the live [UserSummary] for [userId] if a [UserSummaryCubit] is
/// mounted above [context], subscribing only to changes for [userId].
///
/// Returns `null` safely when [userId] is empty or when the widget is rendered
/// standalone in tests without a [UserSummaryCubit] provider.
UserSummary? watchUserSummary(BuildContext context, String userId) {
  if (userId.isEmpty) return null;
  if (maybeReadUserSummaryCubit(context) == null) return null;
  return context.select<UserSummaryCubit, UserSummary?>(
    (cubit) => cubit.state[userId],
  );
}

/// Applies [overlay] onto a frozen [common.AuthorSnapshot] when present,
/// returning a detached copy only if any displayed field differs.
common.AuthorSnapshot applyUserSummaryOverlay(
  common.AuthorSnapshot author,
  UserSummary? overlay,
) {
  if (overlay == null || overlay.userId != author.userId) return author;
  final nextDisplayName = overlay.displayName;
  final nextHandle = overlay.handle.isNotEmpty ? overlay.handle : author.handle;
  final nextAvatar = overlay.preferredThumbUrl;
  if (author.displayName == nextDisplayName &&
      author.handle == nextHandle &&
      author.avatarUrl == nextAvatar) {
    return author;
  }
  return author.deepCopy()
    ..handle = nextHandle
    ..displayName = nextDisplayName
    ..avatarUrl = nextAvatar;
}
