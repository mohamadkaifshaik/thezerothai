import 'package:flutter/foundation.dart';

import '../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'story_labels.dart';

/// What the Full Story button of a post offers.
enum FullStoryActionState {
  /// Nothing to read or rate: add context.
  none('Add Full Story'),

  /// Notes wait for ratings this viewer can give.
  pending('Review Full Story'),

  /// Published context to read.
  approved('Read Full Story'),

  /// Published context whose story is disputed.
  disputed('Read Full Story, disputed');

  const FullStoryActionState(this.tooltip);

  final String tooltip;

  /// Drawn as a filled pill.
  bool get isPill => this == approved || this == disputed;
}

/// How old an account must be for its rating to count (the server's
/// `VotingMinAccountAge`). Younger ones are not shown notes in review, so
/// their button never asks them to review one.
const kStoryRaterMinAge = Duration(days: 30);

/// The button's state for [story], or null when there is none: a scam
/// warning takes no context and keeps its red pill under the text.
FullStoryActionState? fullStoryActionState(
  pb.StorySummary? story, {
  required bool canRate,
}) {
  if (story == null || story.storyId.isEmpty) return FullStoryActionState.none;
  if (storyIsScam(story)) return null;
  if (story.publishedNodeCount > 0) {
    return story.status == StoryStatus.STORY_STATUS_DISPUTED
        ? FullStoryActionState.disputed
        : FullStoryActionState.approved;
  }
  return canRate && story.pendingNodeCount > 0
      ? FullStoryActionState.pending
      : FullStoryActionState.none;
}

/// The button of one post, as an action row takes it.
@immutable
class FullStoryAction {
  const FullStoryAction({required this.state, required this.onPressed});

  final FullStoryActionState state;
  final VoidCallback onPressed;
}
