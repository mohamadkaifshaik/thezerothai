/// Server feature flag of Full Story (`FEATURE_FULL_STORY`): the timeline
/// sheet, the button in the action row, the quick form, the share prompt and the scam
/// link warning. Off, the server sends no `Post.story` and refuses every
/// StoryService call with FEATURE_DISABLED, so the app shows none of it.
const kFeatureFullStory = 'full_story';

/// Server feature flag of contributor recognition (`FEATURE_STORY_REWARDS`):
/// context points, tiers, the Full Story impact card and its milestones. It
/// needs [kFeatureFullStory]; the button and the quick form do not need it.
const kFeatureStoryRewards = 'story_rewards';
