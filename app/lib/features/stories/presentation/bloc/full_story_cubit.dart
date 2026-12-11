import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../data/stories_repository.dart';

enum FullStoryStatus { loading, ready, failed }

@immutable
class FullStoryState {
  const FullStoryState({
    this.status = FullStoryStatus.loading,
    this.summary,
    this.published = const [],
    this.pending = const [],
    this.message,
    this.featureOff = false,
  });

  final FullStoryStatus status;
  final pb.StorySummary? summary;
  final List<pb.StoryNode> published;
  final List<pb.StoryNode> pending;

  /// A one-off line for a snackbar (a failed vote or report); cleared by
  /// [FullStoryCubit.messageShown].
  final String? message;

  /// Full Story is switched off for this account (FEATURE_DISABLED).
  final bool featureOff;

  List<pb.StoryNode> get before => [
    for (final n in published)
      if (n.phase == StoryPhase.STORY_PHASE_BEFORE) n,
  ];

  List<pb.StoryNode> get after => [
    for (final n in published)
      if (n.phase == StoryPhase.STORY_PHASE_AFTER) n,
  ];

  FullStoryState copyWith({
    FullStoryStatus? status,
    pb.StorySummary? summary,
    List<pb.StoryNode>? published,
    List<pb.StoryNode>? pending,
    String? message,
    bool clearMessage = false,
    bool? featureOff,
  }) => FullStoryState(
    status: status ?? this.status,
    summary: summary ?? this.summary,
    published: published ?? this.published,
    pending: pending ?? this.pending,
    message: clearMessage ? null : (message ?? this.message),
    featureOff: featureOff ?? this.featureOff,
  );
}

/// One story's timeline sheet: load, optimistic votes (rolled back when the
/// server refuses), reports, and the node the viewer just added.
class FullStoryCubit extends Cubit<FullStoryState> {
  FullStoryCubit({
    required StoriesRepository repository,
    required this.postId,
    required this.storyId,
    pb.StorySummary? initial,
  }) : _repository = repository,
       super(FullStoryState(summary: initial));

  final StoriesRepository _repository;

  /// The post the sheet was opened from: every call goes through it.
  final String postId;

  /// '' when the post has no story yet (the sheet only offers to add one).
  final String storyId;

  final Set<String> _inFlight = {};

  Future<void> load() async {
    if (storyId.isEmpty) {
      emit(state.copyWith(status: FullStoryStatus.ready));
      return;
    }
    if (state.status != FullStoryStatus.ready) {
      emit(state.copyWith(status: FullStoryStatus.loading));
    }
    try {
      final d = await _repository.getStory(postId: postId, storyId: storyId);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: FullStoryStatus.ready,
          summary: d.summary,
          published: d.published,
          pending: d.pending,
        ),
      );
    } on FeatureDisabledException {
      if (!isClosed) {
        emit(state.copyWith(status: FullStoryStatus.failed, featureOff: true));
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: FullStoryStatus.failed,
            message: _failureMessage(e),
          ),
        );
      }
    }
  }

  /// Applies [vote] at once and sends it; the server's node replaces the
  /// guess, and a refusal puts the old node back. A tap on the vote already
  /// cast does nothing (votes are replaced, not toggled off).
  Future<void> vote(String nodeId, StoryVote vote) async {
    final old = _find(nodeId);
    if (old == null || old.viewerVote == vote || !_inFlight.add(nodeId)) {
      return;
    }
    _replace(applyLocalVote(old, vote));
    try {
      final r = await _repository.vote(
        postId: postId,
        nodeId: nodeId,
        vote: vote,
      );
      if (isClosed) return;
      _replace(r.node);
      if (r.hasStory()) emit(state.copyWith(summary: r.story));
      if (r.node.status != StoryNodeStatus.STORY_NODE_STATUS_PENDING &&
          r.node.status != old.status) {
        await load();
      }
    } catch (e) {
      // Any failure (not only a mapped AppException): drop the guess, say
      // so, then reload, because [old] may be stale if a load landed while
      // the vote was in flight.
      if (isClosed) return;
      _replace(old);
      emit(state.copyWith(message: _failureMessage(e)));
      unawaited(load());
    } finally {
      _inFlight.remove(nodeId);
    }
  }

  Future<void> report(String nodeId) async {
    final old = _find(nodeId);
    if (old == null || old.reportedByViewer) return;
    _replace(old.deepCopy()..reportedByViewer = true);
    try {
      await _repository.report(postId: postId, nodeId: nodeId);
      if (!isClosed) {
        emit(state.copyWith(message: "Thanks. We'll take a look."));
      }
    } catch (e) {
      if (isClosed) return;
      _replace(old);
      emit(state.copyWith(message: _failureMessage(e)));
      unawaited(load());
    }
  }

  static String _failureMessage(Object e) =>
      e is AppException ? e.message : "Couldn't save that. Please try again.";

  /// The node the viewer just added (it waits in Pending Review).
  void added(pb.AddStoryNodeResponse r) {
    emit(
      state.copyWith(
        summary: r.story,
        pending: [
          r.node,
          ...state.pending.where((n) => n.nodeId != r.node.nodeId),
        ],
      ),
    );
  }

  void messageShown() => emit(state.copyWith(clearMessage: true));

  pb.StoryNode? _find(String id) {
    for (final n in [...state.pending, ...state.published]) {
      if (n.nodeId == id) return n;
    }
    return null;
  }

  void _replace(pb.StoryNode node) {
    List<pb.StoryNode> swap(List<pb.StoryNode> l) => [
      for (final n in l) n.nodeId == node.nodeId ? node : n,
    ];
    emit(
      state.copyWith(
        pending: swap(state.pending),
        published: swap(state.published),
      ),
    );
  }
}

/// [node] as it reads once the viewer's vote moves from its current one to
/// [vote] (the server's counts replace it when the answer comes).
@visibleForTesting
pb.StoryNode applyLocalVote(pb.StoryNode node, StoryVote vote) {
  final n = node.deepCopy();
  void bump(StoryVote v, int d) {
    switch (v) {
      case StoryVote.STORY_VOTE_HELPFUL:
        n.helpfulCount = (n.helpfulCount + d).clamp(0, 1 << 30);
      case StoryVote.STORY_VOTE_UNHELPFUL:
        n.unhelpfulCount = (n.unhelpfulCount + d).clamp(0, 1 << 30);
      case StoryVote.STORY_VOTE_NO_CONTEXT_NEEDED:
        n.noContextNeededCount = (n.noContextNeededCount + d).clamp(0, 1 << 30);
      default:
    }
  }

  bump(n.viewerVote, -1);
  bump(vote, 1);
  n.viewerVote = vote;
  return n;
}
