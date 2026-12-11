/// Server feature flag of Full Story (`FEATURE_FULL_STORY`): the timeline
/// sheet, the "Add Missing Context" menu row, the share prompt and the scam
/// link warning. Off, the server sends no `Post.story` and refuses every
/// StoryService call with FEATURE_DISABLED, so the app shows none of it.
const kFeatureFullStory = 'full_story';
