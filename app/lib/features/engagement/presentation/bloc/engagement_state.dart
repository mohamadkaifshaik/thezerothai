import 'package:flutter/foundation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import '../../domain/engagement_entry.dart';

/// Which action failed (picks the wording of the snackbar). `bookmark` /
/// `unbookmark` are used only by `engagementErrorMessage`, for the failures
/// of `BookmarksCubit`.
enum EngagementAction { like, unlike, repost, undoRepost, bookmark, unbookmark }

/// One failed action, shown once by the card of [postId] and then cleared.
@immutable
class EngagementFailure {
  const EngagementFailure({
    required this.postId,
    required this.action,
    required this.error,
    required this.serial,
  });

  final String postId;
  final EngagementAction action;
  final AppException error;

  /// Distinguishes two consecutive identical failures.
  final int serial;
}

/// The session's engagement overlay: per target id (the original for a
/// REPOST row), what the caller just did to it. Plain immutable class (no
/// codegen), like `TimelineState`.
@immutable
class EngagementState {
  const EngagementState({
    this.entries = const {},
    this.replyDeltas = const {},
    this.liveCounters = const {},
    this.failure,
  });

  final Map<String, EngagementEntry> entries;

  /// Per-post reply-count adjustments applied this session before the
  /// underlying feed refreshes with authoritative server counts.
  final Map<String, int> replyDeltas;

  /// Latest server-confirmed counters fetched via `GetPostCounters`, keyed by
  /// post id. Applied onto non-busy cards so counts stay fresh without full
  /// timeline refetches.
  final Map<String, posts_pb.PostCounters> liveCounters;
  final EngagementFailure? failure;

  EngagementState copyWith({
    Map<String, EngagementEntry>? entries,
    Map<String, int>? replyDeltas,
    Map<String, posts_pb.PostCounters>? liveCounters,
    EngagementFailure? failure,
    bool clearFailure = false,
  }) => EngagementState(
    entries: entries ?? this.entries,
    replyDeltas: replyDeltas ?? this.replyDeltas,
    liveCounters: liveCounters ?? this.liveCounters,
    failure: clearFailure ? null : (failure ?? this.failure),
  );
}
