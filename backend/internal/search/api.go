// Package search is the search and trends module (plan W4): people by handle prefix, posts by one exact
// hashtag, and the daily trending-hashtags list. It owns the trends collection: trends/current (tags and counts only, no uid) and trends/hidden (the operator hide list, folded tag keys, no uid).
// People come from identity (Directory.SearchHandles) and posts from posts.Reader.ByHashtag; search never queries
// another module's collection directly, and other modules reach it through the interfaces in this file only.
//
// The skeleton: the two flag gates (FEATURE_SEARCH and FEATURE_TRENDS) and the three Connect
// handlers; service.go implements People, Posts and Trends, and trends_refresh.go
// the refresher.
package search

import (
	"context"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

const (
	// FlagSearch is the wire name of FEATURE_SEARCH: the `feature` metadata of FEATURE_DISABLED and the string
	// in GetMe.enabled_features. It gates SearchPeople and SearchPosts per caller.
	FlagSearch = "search"
	// FlagTrends is the wire name of FEATURE_TRENDS. It gates GetTrends per caller; the refresh step honours
	// only GloballyOff.
	FlagTrends = "trends"
	// FlagTrendingMedia is the wire name of FEATURE_TRENDING_MEDIA. It gates ExploreMedia per caller, after FlagSearch.
	FlagTrendingMedia = "trending_media"
	// FlagTrendingPosts is the wire name of FEATURE_TRENDING_POSTS. It gates ExplorePosts per caller, after FlagSearch.
	FlagTrendingPosts = "trending_posts"
	// FlagExploreFeed is the wire name of FEATURE_EXPLORE_FEED. It gates ExploreFeed and MarkNotInterested per caller, after FlagSearch.
	FlagExploreFeed = "explore_feed"
)

// FlagChecker is the seam to pkg/platform/flags.Registry (*flags.Registry satisfies it): Enabled answers "is the flag on
// for this caller", GloballyOff "is it the kill switch" (off for everyone; a rollout the caller is outside of is not).
type FlagChecker interface {
	Enabled(uid, name string) bool
	GloballyOff(name string) bool
}

// Service is the Connect handler's dependency. Each method takes the caller's uid from the token (never
// from the request), checks its flag before any Firestore access (FEATURE_DISABLED with metadata feature=search or
// trends) and then applies the rules. The RPC rules are in the doc
// comments of proto/dzeroth/search/v1 and on the implementing methods.
type Service interface {
	// People answers SearchPeople (flag "search"): handle-prefix matches, at most limit rows, no pagination.
	People(ctx context.Context, uid, query string, limit int32) (*searchv1.SearchPeopleResponse, error)
	// Posts answers SearchPosts (flag "search"): posts carrying one hashtag, ordered by tab, paged by a sealed token.
	Posts(ctx context.Context, uid, query string, tab searchv1.SearchTab, pageSize int32, pageToken string) (*searchv1.SearchPostsResponse, error)
	// PostsWith answers SearchPosts with every request field (from_following, F22: flag "search_filters" too).
	PostsWith(ctx context.Context, uid string, req PostsRequest) (*searchv1.SearchPostsResponse, error)
	// Trends answers GetTrends (flag "trends"): the cached trending-hashtags list, optionally filtered by prefix.
	Trends(ctx context.Context, uid string, limit int32, prefix string) (*searchv1.GetTrendsResponse, error)
	// ExploreMedia answers ExploreMedia (flags search and trending_media): the global media feed, newest first, paged by a token.
	ExploreMedia(ctx context.Context, uid string, pageSize int32, pageToken string) (*searchv1.ExploreMediaResponse, error)
	// ExplorePosts answers ExplorePosts (flags search and trending_posts): the global newest-posts feed (root posts and
	// quotes), newest first, paged by a token.
	ExplorePosts(ctx context.Context, uid string, pageSize int32, pageToken string) (*searchv1.ExplorePostsResponse, error)
	// Lists answers SearchLists (flags search, search_lists, lists): public lists by folded-name prefix, paged.
	Lists(ctx context.Context, uid, query string, pageSize int32, pageToken string) (*searchv1.SearchListsResponse, error)
	// Communities answers SearchCommunities (flags search, search_lists, communities): ACTIVE communities by folded-name prefix.
	Communities(ctx context.Context, uid, query string, pageSize int32, pageToken string) (*searchv1.SearchCommunitiesResponse, error)
	// ExploreFeed answers ExploreFeed (flags search and explore_feed): the Explore grid, following + viral + recommended
	// media interleaved and deduplicated, each item tagged with its source, paged by a sealed token.
	ExploreFeed(ctx context.Context, uid string, pageSize int32, pageToken string) (*searchv1.ExploreFeedResponse, error)
	// MarkNotInterested answers MarkNotInterested (flags search and explore_feed): records users/{uid}/exploreHidden/{postID}
	// (idempotent) so ExploreFeed drops the post from every source and lowers its author's affinity.
	MarkNotInterested(ctx context.Context, uid, postID string) error
}

// AffinitySignals is the caller's recent engagement that drives the Explore feed's recommended source: at most likes
// liked and bookmarks bookmarked posts, newest first (the adapter caches them 60 s per uid). The posts are shared and
// immutable.
type AffinitySignals interface {
	Recent(ctx context.Context, uid string, likes, bookmarks int) (liked, bookmarked []*posts.Post, err error)
}

// ExploreFeedDeps are what ExploreFeed and MarkNotInterested need beyond WithPosts. Hidden is required (nil leaves both
// RPCs Unimplemented for an enabled caller); a nil Signals means no recommended source.
type ExploreFeedDeps struct {
	Signals AffinitySignals
	Hidden  HiddenStore
}

// PostsRequest is a SearchPosts request after the transport layer.
type PostsRequest struct {
	Query         string
	Tab           searchv1.SearchTab
	PageSize      int32
	PageToken     string
	FromFollowing bool
}

// TrendsRefresher recomputes trends/current from the posts created since the last run. A scheduled step
// calls it; the cron host is wiring only.
type TrendsRefresher interface {
	Refresh(ctx context.Context) error
}
