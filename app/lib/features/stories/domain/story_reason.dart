import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// The quick reasons of the add form. One tap settles what the story is about
/// and where the note goes, so nobody has to think in "event" or "claim".
enum StoryQuickReason {
  missingContext(
    'Missing context',
    StoryReason.STORY_REASON_MISSING_CONTEXT,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_AFTER,
  ),
  oldClip(
    'Old clip',
    StoryReason.STORY_REASON_OLD_CLIP,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  misleading(
    'Misleading',
    StoryReason.STORY_REASON_MISLEADING,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  editedOrAi(
    'Edited / AI',
    StoryReason.STORY_REASON_EDITED_OR_AI,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  scamOrFake(
    'Scam / Fake',
    StoryReason.STORY_REASON_SCAM_OR_FAKE,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_AFTER,
  ),
  laterUpdate(
    'Later update',
    StoryReason.STORY_REASON_LATER_UPDATE,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_AFTER,
  );

  const StoryQuickReason(this.label, this.wire, this.type, this.phase);

  final String label;
  final StoryReason wire;

  /// What a new story started with this reason is, and where the note goes.
  /// Both can be changed under the form's options.
  final StoryType type;
  final StoryPhase phase;
}
