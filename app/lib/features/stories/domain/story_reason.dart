import '../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// The quick reasons of the add form, which also label the note they were
/// picked for. One tap settles what the story is about and where the note
/// goes, so nobody has to think in "event" or "claim".
enum StoryQuickReason {
  missingContext(
    'Missing context',
    'What should readers know?',
    StoryReason.STORY_REASON_MISSING_CONTEXT,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_AFTER,
  ),
  oldClip(
    'Old clip',
    'When and where is it really from?',
    StoryReason.STORY_REASON_OLD_CLIP,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  misleading(
    'Misleading',
    'What is wrong, and what is true?',
    StoryReason.STORY_REASON_MISLEADING,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  editedOrAi(
    'Edited / AI',
    'What was changed?',
    StoryReason.STORY_REASON_EDITED_OR_AI,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_BEFORE,
  ),
  scamOrFake(
    'Scam / Fake',
    'How does the scam work?',
    StoryReason.STORY_REASON_SCAM_OR_FAKE,
    StoryType.STORY_TYPE_CLAIM,
    StoryPhase.STORY_PHASE_AFTER,
  ),
  laterUpdate(
    'Later update',
    'What happened next?',
    StoryReason.STORY_REASON_LATER_UPDATE,
    StoryType.STORY_TYPE_EVENT,
    StoryPhase.STORY_PHASE_AFTER,
  );

  const StoryQuickReason(
    this.label,
    this.question,
    this.wire,
    this.type,
    this.phase,
  );

  /// The reason of a note as the server sent it; null for a note without one.
  static StoryQuickReason? of(StoryReason wire) {
    for (final reason in values) {
      if (reason.wire == wire) return reason;
    }
    return null;
  }

  final String label;

  /// What the form asks once this reason is picked: a plain "what is
  /// missing?" gets comments, not context.
  final String question;
  final StoryReason wire;

  /// What a new story started with this reason is, and where the note goes:
  /// the server keeps both, nobody is asked about them.
  final StoryType type;
  final StoryPhase phase;
}
