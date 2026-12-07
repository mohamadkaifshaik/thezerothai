/// Server feature flags of discovery (registers them), mirrored to the
/// client via `GetMe.enabled_features`. `search` gates SearchPeople and
/// SearchPosts; `trends` gates GetTrends. The server stays authoritative.
const kFeatureSearch = 'search';
const kFeatureTrends = 'trends';

/// `search_lists` (`FEATURE_SEARCH_LISTS`): SearchLists and SearchCommunities,
/// the Lists and Communities result tabs. The server also needs `lists`
/// (Lists tab) or `communities` (Communities tab) on for the caller.
const kFeatureSearchLists = 'search_lists';

/// `search_filters` (`FEATURE_SEARCH_FILTERS`): `SearchPostsRequest.from_following`,
/// the "People you follow" filter on post results.
const kFeatureSearchFilters = 'search_filters';

/// `trending_media` (`FEATURE_TRENDING_MEDIA`): the global media feed on the
/// Trending page (`ExploreMedia`). The server also needs `search` on for the
/// caller; the page mounts the section only when both are on.
const kFeatureTrendingMedia = 'trending_media';

/// `trending_posts` (`FEATURE_TRENDING_POSTS`): the server's gate of
/// `ExplorePosts` (no longer called by the app). The Explore grid's viral feed
/// (top posts of the top trends through `SearchPosts`, which checks only
/// `search`) is asked only while both are on for the caller.
const kFeatureTrendingPosts = 'trending_posts';

/// `explore_feed` (`FEATURE_EXPLORE_FEED`): the server-composed Explore grid
/// (`ExploreFeed`) and `MarkNotInterested`. The server also needs `search` on
/// for the caller; when it answers FEATURE_DISABLED the grid shows its
/// existing failure state.
const kFeatureExploreFeed = 'explore_feed';
