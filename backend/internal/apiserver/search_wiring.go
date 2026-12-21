package apiserver

import (
	"log/slog"
	"net/http"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	searchv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1/searchv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/lists"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/search"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// search_wiring.go builds the SearchService (people, posts, explore feed, trends, lists and communities directory)
// and the trends refresher the daily-maintenance and trends-refresh ticks run. Extracted from build (review
// 2026-12-09); the options and their order are unchanged.

// searchDeps is what search reads from the modules build has already wired.
type searchDeps struct {
	fsClient         *firestore.Client
	identitySvc      identity.Service
	featureFlags     *flags.Registry
	graphSvc         graph.Reader
	handlePrefixes   *search.PrefixCache
	postsSvc         posts.Service
	engagementMod    *engagement.Module
	searchAudience   *posts.Audience
	plans            postPlans
	protectedAuthors *identity.ProtectedSetLoader
	listsSvc         lists.Service
	communitiesSvc   communities.Service
	// seedAccounts is SEED_ACCOUNT_UIDS as a set (config.SeedAccountsConfig.Set), shared with rankings and the stats.
	seedAccounts map[string]struct{}
	stories      posts.StorySummaries
}

// registerSearch mounts the SearchService and returns the trends refresher for the internal cron routes.
func registerSearch(routes *routeTable, cfg config.Config, log *slog.Logger, d searchDeps) (*search.Refresher, error) {
	fsClient, identitySvc, featureFlags, graphSvc, handlePrefixes := d.fsClient, d.identitySvc, d.featureFlags, d.graphSvc, d.handlePrefixes
	postsSvc, engagementMod, searchAudience, plans := d.postsSvc, d.engagementMod, d.searchAudience, d.plans
	protectedAuthors, listsSvc, communitiesSvc := d.protectedAuthors, d.listsSvc, d.communitiesSvc

	// Search and trends: FEATURE_SEARCH gates SearchPeople and SearchPosts, FEATURE_TRENDS gates GetTrends,
	// each FEATURE_DISABLED without any Firestore read. SearchPeople reads identity.Directory.SearchHandles through a
	// shared prefix cache and filters with the caller's graph snapshot. SearchPosts reads
	// posts.Reader.ByHashtag and decides every row through a snapshot-based posts.Audience over the one protected-set
	// loader. GetTrends reads trends/current through a 10 min instance copy; the refresher is the
	// daily step (and the standalone route). Both go through search.TrendsStore, the only code that touches the collection.
	trendsStore := search.NewTrendsRepo(fsClient)
	// F-03: SearchPosts drops every row whose author is not ACTIVE through identity's Directory, the rule GetPost and
	// GetUserTimeline apply (a REPOST of such an author's post is dropped, a QUOTE of one is tombstoned). WithPosts stays
	// Unimplemented without it, so refuse to start instead.
	var searchAuthors search.AuthorDirectory = identitySvc.(identity.Directory)
	if err := requireAuthorStatusSeams([]protectedSeam{{"search.PostsDeps.Authors (identity.Directory)", searchAuthors}}); err != nil {
		return nil, err
	}
	searchServer := search.NewServer(search.New(featureFlags,
		search.WithPeople(search.PeopleDeps{Directory: identitySvc.(identity.Directory), Graph: graphSvc, PrefixEntries: cfg.Search.PrefixCacheEntries, Prefixes: handlePrefixes}),
		search.WithPosts(search.PostsDeps{
			Posts: postsSvc, Graph: graphSvc, Viewer: engagementMod, Audience: searchAudience, Authors: searchAuthors,
			CursorKey: cfg.CursorHMACKey, TagEntries: cfg.Search.TagCacheEntries, Plans: plans, Stories: d.stories,
		}),
		// ExploreFeed and MarkNotInterested: Not interested rows live under users/{uid}/exploreHidden; the recommended source
		// reads the caller's recent likes and bookmarks through engagement (60 s per-uid cache, each half behind its own flag).
		search.WithExploreFeed(search.ExploreFeedDeps{
			Signals: newExploreSignals(engagementMod, engagementMod, featureFlags),
			Hidden:  search.NewFirestoreHiddenStore(fsClient),
		}),
		search.WithTrends(trendsStore, nil),
		// The Latest row: the newest-first posts scan, the same protected set as the sweep and the ACTIVE check.
		search.WithTrendsLatest(postsSvc.(posts.RecentReader), protectedAuthors, searchAuthors),
		// F20/F21: SearchLists and SearchCommunities read through the two modules' search methods (their visibility rules).
		search.WithDirectory(search.DirectoryDeps{Lists: listsSvc, Communities: communitiesSvc}),
		// The denylist also applies at serve time, so a deploy takes effect within the 10 min copy.
		search.WithTrendsDenylist(cfg.Search.TrendsDenylist)))
	trendsRefresher := search.NewRefresher(trendsStore, postsSvc, protectedAuthors, identitySvc.(identity.Directory), featureFlags, search.RefresherConfig{
		MinAuthors: cfg.Search.TrendsMinAuthors, MaxPosts: cfg.Search.TrendsMaxPostsPerRun, MinInterval: cfg.Search.TrendsMinInterval,
		MaxPostsPerAuthor: cfg.Search.TrendsMaxPostsPerAuthor,
		MinAccountAge:     cfg.Search.TrendsMinAccountAge, MaxAuthorChecks: cfg.Search.TrendsMaxAuthorChecks,
		Denylist: cfg.Search.TrendsDenylist, ReadOnly: cfg.Degraded == config.DegradedReadonly, Log: log,
		// The founder's seed accounts (SEED_ACCOUNT_UIDS) make nothing trend.
		SeedAccounts: d.seedAccounts,
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return searchv1connect.NewSearchServiceHandler(searchServer, o...)
	})
	return trendsRefresher, nil
}
