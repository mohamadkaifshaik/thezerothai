import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';
import 'full_story_cubit.dart' show applyLocalVote;

@immutable
class NotesToRateState {
  const NotesToRateState({
    this.notes = const [],
    this.loading = false,
    this.hasMore = true,
    this.error,
    this.message,
  });

  /// Rated ones stay where they are: the row under the finger never moves, and
  /// a rating can still be changed.
  final List<pb.NoteToRate> notes;
  final bool loading;
  final bool hasMore;

  /// Why the last page did not load.
  final AppException? error;

  /// A one-off line for a snackbar; cleared by [NotesToRateCubit.messageShown].
  final String? message;

  NotesToRateState copyWith({
    List<pb.NoteToRate>? notes,
    bool? loading,
    bool? hasMore,
    AppException? Function()? error,
    String? Function()? message,
  }) => NotesToRateState(
    notes: notes ?? this.notes,
    loading: loading ?? this.loading,
    hasMore: hasMore ?? this.hasMore,
    error: error == null ? this.error : error(),
    message: message == null ? this.message : message(),
  );
}

/// The notes this viewer can rate, a page at a time, and their ratings.
class NotesToRateCubit extends Cubit<NotesToRateState> {
  NotesToRateCubit(this._repository) : super(const NotesToRateState());

  final StoriesRepository _repository;

  /// A page can come back empty while there is more (notes the viewer dealt
  /// with): this many are read in one go.
  static const _emptyPages = 5;

  String _token = '';
  int _generation = 0;
  final _inFlight = <String>{};

  Future<void> refresh() {
    _token = '';
    _generation++;
    emit(state.copyWith(loading: false, hasMore: true, error: () => null));
    return loadMore(replace: true);
  }

  Future<void> loadMore({bool replace = false}) async {
    if (state.loading || !state.hasMore) return;
    final generation = _generation;
    emit(state.copyWith(loading: true, error: () => null));
    try {
      final found = <pb.NoteToRate>[];
      var more = true;
      for (var i = 0; i < _emptyPages && found.isEmpty && more; i++) {
        final page = await _repository.notesToRate(pageToken: _token);
        if (isClosed || generation != _generation) return;
        found.addAll(page.notes);
        _token = page.nextPageToken;
        more = _token.isNotEmpty;
      }
      emit(
        state.copyWith(
          notes: [if (!replace) ...state.notes, ...found],
          loading: false,
          hasMore: more,
        ),
      );
    } on AppException catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loading: false, error: () => e));
    }
  }

  /// Shows [vote] at once and sends it; a refusal puts the old one back.
  Future<void> vote(pb.NoteToRate note, StoryVote vote) async {
    final id = note.node.nodeId;
    final old = _find(id);
    if (old == null || old.viewerVote == vote || !_inFlight.add(id)) return;
    _replace(applyLocalVote(old, vote));
    try {
      final r = await _repository.vote(
        postId: note.postId,
        nodeId: id,
        vote: vote,
      );
      if (isClosed) return;
      _replace(r.node);
      final settled = switch (r.node.status) {
        StoryNodeStatus.STORY_NODE_STATUS_PUBLISHED =>
          'Enough people found it helpful. It now shows under the post.',
        StoryNodeStatus.STORY_NODE_STATUS_REJECTED =>
          "Enough people rated it. It won't be shown.",
        _ => null,
      };
      if (settled != null) emit(state.copyWith(message: () => settled));
    } catch (e) {
      if (isClosed) return;
      _replace(old);
      _say(e);
    } finally {
      _inFlight.remove(id);
    }
  }

  Future<void> report(pb.NoteToRate note) async {
    final id = note.node.nodeId;
    final old = _find(id);
    if (old == null || old.reportedByViewer) return;
    _replace(old.deepCopy()..reportedByViewer = true);
    try {
      await _repository.report(postId: note.postId, nodeId: id);
      if (!isClosed) emit(state.copyWith(message: () => kStoryReported));
    } catch (e) {
      if (isClosed) return;
      _replace(old);
      _say(e);
    }
  }

  void messageShown() => emit(state.copyWith(message: () => null));

  void _say(Object e) => emit(
    state.copyWith(
      message: () => e is AppException
          ? storyErrorMessage(e)
          : "Couldn't save that. Please try again.",
    ),
  );

  pb.StoryNode? _find(String id) {
    for (final n in state.notes) {
      if (n.node.nodeId == id) return n.node;
    }
    return null;
  }

  void _replace(pb.StoryNode node) => emit(
    state.copyWith(
      notes: [
        for (final n in state.notes)
          n.node.nodeId == node.nodeId ? (n.deepCopy()..node = node) : n,
      ],
    ),
  );
}
