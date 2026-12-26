/// Name of the media flag (`FEATURE_MEDIA`) as exposed through
/// `GetMeResponse.enabled_features`; a missing name means off. It gates every
/// image entry point (the composer's attach button and the avatar editor),
/// mirroring the server, which gates MediaService, CreatePost `media_ids` and
/// UpdateProfile `avatar_media_id` with the same switch (plan D3). Never
/// hardcode `'media'` anywhere else.
const kFeatureMedia = 'media';

/// Most photos a single post may carry.
const kMaxPostImages = 20;

/// Longest alt text the server accepts per image (characters).
const kMaxAltTextLength = 1000;

/// "Made with AI" on photos and videos (`content_disclosure`). An upload that
/// says so is refused while it is off.
const kFeatureContentDisclosure = 'content_disclosure';
