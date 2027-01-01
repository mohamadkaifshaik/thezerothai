import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';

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

  /// The most helpful first, as they were when they loaded: a rating never
  /// moves the row under the reader's finger.
  final List<pb.StoryNode> published;
  final List<pb.StoryNode> pending;

  /// A one-off line for a snackbar (a failed vote or report); cleared by
  /// [FullStoryCubit.messageShown].
  final String? message;

  /// Full Story is switched off for this account (FEATURE_DISABLED).
  final bool featureOff;

  /// Whether a note still waits for this viewer's rating.
  bool get leftToRate => pending.any(
    (n) =>
        !n.authoredByViewer &&
        !n.reportedByViewer &&
        n.viewerVote == StoryVote.STORY_VOTE_UNSPECIFIED,
  );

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

/// One story's sheet: load, optimistic votes (rolled back when the
/// server refuses), reports, and the node the viewer just added.
class FullStoryCubit extends Cubit<FullStoryState> {
  FullStoryCubit({
    required StoriesRepository repository,
    required this.postId,
    required this.storyId,
    this.recordReads = false,
    pb.StorySummary? initial,
  }) : _repository = repository,
       super(FullStoryState(summary: initial));

  final StoriesRepository _repository;

  /// The post the sheet was opened from: every call goes through it.
  final String postId;

  /// '' when the post has no story yet (the sheet only offers to add one).
  final String storyId;

  /// Tell the server once that the published notes were shown
  /// (`story_rewards`): its authors' "people helped".
  final bool recordReads;
  bool _readRecorded = false;

  final Set<String> _inFlight = {};

  int _generation = 0;
  final _reported = <String>{};

  pb.StoryNode _merge(pb.StoryNode node) {
    final current = _inFlight.contains(node.nodeId) ? _find(node.nodeId) : null;
    var merged = node;
    if (current != null) {
      merged = applyLocalVote(node, current.viewerVote);
    }
    if (_reported.contains(node.nodeId)) {
      merged = merged.deepCopy()..reportedByViewer = true;
    }
    return merged;
  }

  Future<void> load() async {
    final generation = ++_generation;
    if (storyId.isEmpty) {
      emit(state.copyWith(status: FullStoryStatus.ready));
      return;
    }
    if (state.status != FullStoryStatus.ready) {
      emit(state.copyWith(status: FullStoryStatus.loading));
    }
    try {
      final d = await _repository.getStory(postId: postId, storyId: storyId);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: FullStoryStatus.ready,
          featureOff: false,
          summary: d.summary,
          published: _mostHelpfulFirst(d.published.map(_merge)),
          pending: d.pending.map(_merge).toList(),
        ),
      );
      if (recordReads && !_readRecorded && d.published.isNotEmpty) {
        _readRecorded = true;
        unawaited(_repository.recordRead(postId: postId, storyId: storyId));
      }
    } on FeatureDisabledException {
      if (!isClosed && generation == _generation) {
        emit(state.copyWith(status: FullStoryStatus.failed, featureOff: true));
      }
    } catch (e) {
      if (!isClosed && generation == _generation) {
        emit(
          state.copyWith(
            status: state.status == FullStoryStatus.ready
                ? FullStoryStatus.ready
                : FullStoryStatus.failed,
            message: _failureMessage(e),
          ),
        );
      }
    }
  }

  /// Applies [vote] at once and sends it; the server's node replaces the
  /// guess, and a refusal rolls back only the vote. A tap on the vote already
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
      _generation++;
      final result = r.node.deepCopy();
      if (_reported.contains(nodeId)) result.reportedByViewer = true;
      _replace(result);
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
      final current = _find(nodeId);
      if (current != null) _replace(applyLocalVote(current, old.viewerVote));
      emit(state.copyWith(message: _failureMessage(e)));
      unawaited(load());
    } finally {
      _inFlight.remove(nodeId);
    }
  }

  Future<void> report(String nodeId) async {
    final old = _find(nodeId);
    if (old == null || old.reportedByViewer) return;
    _reported.add(nodeId);
    _replace(old.deepCopy()..reportedByViewer = true);
    try {
      await _repository.report(postId: postId, nodeId: nodeId);
      if (!isClosed) {
        emit(state.copyWith(message: kStoryReported));
      }
    } catch (e) {
      if (isClosed) return;
      _reported.remove(nodeId);
      final current = _find(nodeId);
      if (current != null) {
        _replace(current.deepCopy()..reportedByViewer = false);
      }
      emit(state.copyWith(message: _failureMessage(e)));
      unawaited(load());
    }
  }

  static List<pb.StoryNode> _mostHelpfulFirst(Iterable<pb.StoryNode> notes) {
    // The server's order breaks a tie.
    final sorted = notes.indexed.toList()
      ..sort((a, b) {
        final byHelpful = b.$2.helpfulCount.compareTo(a.$2.helpfulCount);
        return byHelpful != 0 ? byHelpful : a.$1.compareTo(b.$1);
      });
    return [for (final (_, note) in sorted) note];
  }

  static String _failureMessage(Object e) => e is AppException
      ? storyErrorMessage(e)
      : "Couldn't save that. Please try again.";

  /// The node the viewer just added (it waits for ratings).
  void added(pb.AddStoryNodeResponse r) {
    _generation++;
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
