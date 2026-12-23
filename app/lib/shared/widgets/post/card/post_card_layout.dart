part of 'post_card.dart';

/// A post in a list, at every width: its side gutter, its avatar (under a
/// 48 dp tap area), and the gap to the name.
const kFeedPostGutter = AppSpacing.md;
const kFeedPostAvatar = 40.0;
const kFeedPostNameGap = 10.0;

/// Lines of post text a list card shows before "Show more" (the post
/// detail view shows all of it).
const kPostTextClampLines = 6;
const kPostPhoneTextClampLines = 4;

/// The same for a post with media (images, a GIF or a video): four lines,
/// with "... Show more" inline at the end of the fourth.
const kPostMediaTextClampLines = 4;

/// Between the photo and the text of an opened post or a conversation row.
const kPostAvatarGap = AppSpacing.smd;
