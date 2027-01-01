// Package apiserver is the dzeroth monolith's composition root: it wires every registered
// module's Connect handler, /health (+ /healthz alias) and /internal/* onto one *http.ServeMux with the full interceptor
// chain. cmd/api/main.go calls Build at startup; backend/e2e also calls it directly to boot
// the exact same handler inside an httptest.Server against the Firebase Emulator Suite.
//
// This package exists only because Go cannot import a `package main` from another package ("is a
// program, not an importable package") â€” extracting the wiring here is the seam that lets backend/e2e
// exercise the real handler without a second copy of it. cmd/api/main.go is left as a thin
// config-load-and-serve wrapper around Build.
package apiserver

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	firebase "firebase.google.com/go/v4"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	apilifecycle "github.com/dzeroth/dzeroth/backend/internal/apiserver/lifecycle"
	apimoderation "github.com/dzeroth/dzeroth/backend/internal/apiserver/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/articles"
	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/billing"

	engagementv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	graphv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	identityv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	listsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1/listsv1connect"
	locationv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/location/v1/locationv1connect"
	mediav1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	moderationv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	notificationsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
	postsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	rankingsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/rankings/v1/rankingsv1connect"
	timelinev1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1/timelinev1connect"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/lists"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
	"github.com/dzeroth/dzeroth/backend/internal/search"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/internal/timeline"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/fsclient"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/health"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/pubsubpublish"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/pubsubpush"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/riskhash"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
)

// healthPaths is exempt from PreAuthIPMiddleware (M1): Cloud Run's startup/liveness probe hits /health
// (and its legacy /healthz alias) constantly and must never be throttled. Checked against the path *after*
// any Firebase Hosting `/api/**` StripPrefix (see the wrapping order below), so both routes exempt with
// just these two bare entries.
var healthPaths = map[string]struct{}{"/health": {}, "/healthz": {}}

// Build wires every module's Connect handler plus /health and /internal/* into one handler (one process, one mux, one cold start).
// The caller owns closing the returned *firestore.Client (e.g. defer).
//
// The return type is http.Handler, not *http.ServeMux: Firebase Hosting forwards `/api/**` to Cloud Run
// unchanged (firebase.json), so every route below is also mounted under an `/api` prefix (B1) by wrapping
// the base mux a second time with http.StripPrefix. That doubly-mounted mux is then wrapped, outermost
// first: CORS (M10) -> PreAuthIPMiddleware (M1) -> http.MaxBytesHandler (hardening). All of these return
// http.Handler, and cmd/api/main.go / backend/e2e only ever need an http.Handler (net/http's native h2c
// support / httptest.NewServer), so nothing downstream needs ServeMux itself.
//
// Full per-request pipeline, outermost to innermost (document any change here in the PR body â€” it's the
// order plus the plain-net/http layers M1/hardening added in front of it):
//
//	CORS -> PreAuthIPMiddleware (M1: coarse per-IP flood backstop, pre-auth) -> MaxBytesHandler (hardening)
//	  -> [mux dispatch: /health | /internal/* | a module's Connect handler, each connect.WithReadMaxBytes'd]
//	    -> logging -> recover -> App Check -> ID token -> rate limit (fine-grained, per-uid/IP, post-auth)
//	       -> degraded mode -> account status -> errorMapping -> handler
//
// M1 of the v0.1.0 security audit â€” distinct from the earlier "Phase 0 review M1"
// amendment, coincidentally the same finding ID and date): the rate-limit interceptor still
// sits *after* App Check/ID token verification, so on its own it can't stop an unauthenticated flood from
// paying JWT-verify CPU. PreAuthIPMiddleware is a second, independent Limiter (never the same
// bucket/instance as the one ratelimit.Interceptor uses below) that rejects by IP before any of that
// verification work runs at all.
func Build(ctx context.Context, cfg config.Config, log *slog.Logger) (http.Handler, *firestore.Client, error) {
	return build(ctx, cfg, log, nil)
}

// BuildWithAppCheck is Build using a caller-constructed AppCheckVerifier so cmd/api can validate
// static App Check configuration before ListenAndServe and warm the single verifier asynchronously.
func BuildWithAppCheck(ctx context.Context, cfg config.Config, log *slog.Logger, appCheck authn.AppCheckVerifier) (http.Handler, *firestore.Client, error) {
	return build(ctx, cfg, log, nil, func(o *buildOpts) { o.appCheckVerifier = appCheck })
}

// build is Build with an optional ID-token verifier override. Only integration tests pass one (the Auth emulator's
// verifier checks revoked/disabled users on every call, which production does not); Build always passes nil.
func build(ctx context.Context, cfg config.Config, log *slog.Logger, idVerifierOverride authn.IDTokenVerifier, opts ...buildOption) (http.Handler, *firestore.Client, error) {
	var bo buildOpts
	for _, o := range opts {
		o(&bo)
	}
	// L-7: every log pseudonym (uid_hash, conversation_hash, post_hash, community_hash, target_hash, and the ids inside redacted
	// errors) is an HMAC keyed by an HKDF derivation of CURSOR_HMAC_KEY (no new secret), so a log holder cannot recompute a
	// hash from a public uid or confirm a guessed id. Installed first, before anything in this process can log a hash; a line
	// written earlier would carry the random per-process fallback key, never the plain SHA-256. `opsctl community loghash
	// --user`, `opsctl messages loghash` and `opsctl polls loghash` reproduce the hashes.
	if len(cfg.CursorHMACKey) == 0 {
		log.Warn("cursor key empty: uid_hash and the other log hashes use a per-process random key")
	} else if err := logger.SetConversationKey(cfg.CursorHMACKey); err != nil {
		return nil, nil, fmt.Errorf("apiserver: log hash key: %w", err)
	}
	fsClient, err := fsclient.New(ctx, cfg.ProjectID)
	if err != nil {
		return nil, nil, fmt.Errorf("firestore client: %w", err)
	}

	transferred := false
	defer func() {
		if !transferred {
			_ = fsClient.Close()
		}
	}()

	// The Firebase Auth admin client is built once, here, and shared with authn for token verification
	// (VerifyIDToken only) and with identity (IAM control C2: account lifecycle and M2 sign-up check).
	fbApp, err := firebase.NewApp(ctx, &firebase.Config{ProjectID: cfg.ProjectID})
	if err != nil {
		return nil, nil, fmt.Errorf("firebase app: %w", err)
	}
	authAdminClient, err := fbApp.Auth(ctx)
	if err != nil {
		return nil, nil, fmt.Errorf("firebase auth admin client: %w", err)
	}

	idVerifier := idVerifierOverride
	if idVerifier == nil {
		idVerifier = authn.NewIDTokenVerifierFromClient(authAdminClient)
	}
	appCheckVerifier := bo.appCheckVerifier
	if appCheckVerifier == nil {
		appCheckVerifier, err = authn.NewAppCheckVerifier(ctx, cfg.ProjectID)
		if err != nil {
			return nil, nil, fmt.Errorf("app check verifier: %w", err)
		}
	}

	// --- feature flags ---
	featureFlags := featureRegistry(cfg)
	log.Info("feature_flags", "flags", featureFlags.StartupLogValues())
	for _, w := range featureCouplingWarnings(featureFlags) {
		log.Log(ctx, couplingLevel(w), "feature_flag_coupling", "flag", w.Flag, "parent", w.Parent, "flag_mode", string(w.FlagMode),
			"parent_mode", string(w.ParentMode), "reason", w.Reason, "uncovered", w.Uncovered)
	}
	// The app version floor for messaging (client_floor_wiring.go): GetMe, MessagingService and KeyService. Numbers only.
	floors := clientFloors(cfg)
	log.Info("client_floors", "android", floors.Android, "web", floors.Web, "ios", floors.IOS)
	// F1 post views: who sees Post.view_count (posts/views.go). Process-wide: the converters are free functions.
	posts.SetViewCountRule(posts.ViewCountRule{Threshold: cfg.PostViewsPublicThreshold, Off: func() bool { return featureFlags.GloballyOff(posts.ViewsFlagName) }})
	// The private-accounts limits, so an operator can see what the revision enforces. Numbers only.
	log.Info("privacy_limits", "protected_authors_max", cfg.Privacy.ProtectedAuthorsMax,
		"protected_set_max_stale", cfg.Privacy.ProtectedSetMaxStale.String(), "respond_per_min", cfg.RateLimit.FollowRequestsRespondPerUserPerMinute)
	// The community limits, so an operator can see what the revision enforces. Numbers only: the creators are a count,
	// never the uids.
	log.Info("community_limits", "creators", len(cfg.Communities.Creators), "max_owned", cfg.Communities.MaxOwned, "max_joined", cfg.Communities.MaxJoined,
		"max_moderators", cfg.Communities.MaxModerators)

	// --- modules ---
	// graph.FirestoreRepo backs both identity.GraphInitializer (creating the empty graph/{uid} doc inside
	// CreateProfile's transaction, unchanged since the Phase 0 bootstrap) and the full GraphService.
	// Graph depends on identity.Directory/Counters directly; identity depends on graph only
	// through the consumer-side identity.BlockChecker interface it declares itself (identity/api.go) â€” no
	// import cycle. graph.Service needs identity.Directory (implemented by identitySvc) and identitySvc
	// needs graph.Service as its BlockChecker: SetDirectory breaks that construction-order cycle (see
	// graph.service's doc comment) â€” safe because it runs once, synchronously, before ListenAndServe.
	graphRepo := graph.NewFirestoreRepo(fsClient)
	identityRepo := identity.NewFirestoreRepo(fsClient, graphRepo)
	// identityRepo implements identity.Counters (AddFollowersCount/AddFollowingCount); the increments must
	// land in the same transaction/batch as the edge change, hence a repo-level setter rather
	// than service.go opening its own separate write.
	graphRepo.SetCounters(identityRepo)
	// F2 creator insights: users/{uid}/dailyStats is identity's; graph, posts and engagement stage into it through
	// identity.StatsWriter in their own units of work. Nothing is staged while FEATURE_CREATOR_INSIGHTS is globally off.
	// Stats are staged for every author, not only those who can see insights (history from day one); the stage report
	// logs the extra writes by audience for the creator_insights_stats_staged metric.
	dailyStats := identity.NewDailyStatsRepo(fsClient, func() bool { return featureFlags.GloballyOff(identity.CreatorInsightsFlag) }).
		WithStageReport(func(uid string) bool { return featureFlags.Enabled(uid, identity.CreatorInsightsFlag) }, log)
	graphRepo.SetStats(dailyStats)
	graphRepo.SetProfiles(identityRepo)
	graphRepo.SetTxProfiles(identityRepo)
	// The one protected-set loader of this instance (lazy, singleflight, 60 s, detached reads). It is built
	// before graph so ListFollowers and ListFollowing decide PROTECTED_ACCOUNT through it; posts, timeline and
	// notifications take it below, and identity's toggle feeds it the committing instance's own change.
	protectedAuthors := identity.NewProtectedSetLoader(identityRepo, cfg.CacheTTL, cfg.Privacy.ProtectedSetMaxStale, nil, log)
	identityCache := identity.NewCache(cfg.CacheTTL)
	graphCache := graph.NewCache(cfg.CacheTTL)

	// Graph reports created follow edges through this slot; Build binds the notifications emitter
	// into it below, once identity (the fan-out's Directory) exists.
	notifSlot := &emitterSlot{}
	graphSvc := graph.New(graph.Deps{
		Events:    followNotifier{slot: notifSlot},
		Repo:      graphRepo,
		Cache:     graphCache,
		Flags:     featureFlags,
		CursorKey: cfg.CursorHMACKey,
		Protected: protectedAuthors,
		ReadOnly:  cfg.Degraded == config.DegradedReadonly,
		// The ListSuggestedUsers limits and the curated SUGGESTED_USER_IDS list (reads them).
		Suggestions: graph.SuggestionLimits{
			SampleFollowees: cfg.Suggestions.SampleFollowees, EdgeLimit: cfg.Suggestions.EdgeLimit,
			HydrateMax: cfg.Suggestions.HydrateMax, MaxResults: cfg.Suggestions.MaxResults,
			CacheTTL: cfg.Suggestions.CacheTTL, CuratedUIDs: cfg.Suggestions.UserIDs,
		},
	})
	// The shared jobs publisher is also the profile-snapshot-refresh trigger (lazy: no I/O until first use).
	// --- media: built before identity and posts, which consume its library (avatar resolution, post
	// attachment) and job publisher. The jobs publisher is lazy (no I/O before ListenAndServe) and is also the
	// account lifecycle's. The identity directory media needs is bound after identity is built.
	postsRepo := posts.NewFirestoreRepo(fsClient)
	// HOT_COUNTER_THRESHOLD (0 = off): likes, reposts and shares of a post at or past it go to its shards, folded by the
	// view rollup's counter half on every tick (hot counters design 2026-11-14).
	postsRepo.SetHotCounterThreshold(cfg.HotCounterThreshold)
	snowflakeNode, err := snowflake.NewNode()
	if err != nil {
		return nil, nil, fmt.Errorf("snowflake node: %w", err)
	}
	jobsPublisher, err := pubsubpublish.New(cfg.ProjectID, cfg.JobsTopic)
	if err != nil {
		return nil, nil, fmt.Errorf("jobs publisher: %w", err)
	}
	lateDirectory := &lateAccountDirectory{}
	mediaMod, err := wireMedia(cfg, log, fsClient, featureFlags, lateDirectory, postsRepo, snowflakeNode, jobsPublisher, identityRepo)
	if err != nil {
		return nil, nil, err
	}
	// The pinned-post check is posts' (bound once posts exists, below); the
	// profile_extras flag gates setting the new fields and omits the pin from responses while globally off.
	pinChecker := &latePinChecker{}
	// Messaging counts the unread conversations (identity never imports messaging); its repo is built here
	// because identity needs the counter at construction and the messaging service needs identity.Directory.
	messagingRepo := messaging.NewFirestoreRepo(fsClient, quota.New(fsClient))
	// Notifications counts GetMe's unread badge the same way (identity never imports notifications): the repo is built
	// here, before identity, and gets its Directory once identity exists (below).
	notifRepo := notifications.NewFirestoreRepo(fsClient).WithLogger(log)
	identitySvc := identity.New(identityRepo, identityCache, cfg.HandleChangeCooldown,
		identity.WithFeatureFlags(featureFlags),
		identity.WithClientFloor(floors), // a build below the floor: no messaging family, features_needing_update
		identity.WithBlockChecker(graphSvc),
		identity.WithProtectedAuthors(protectedAuthors, log), identity.WithFollowRequestCounter(graphSvc, log), // The pin rule and the GetMe badge
		identity.WithSignupAuth(authAdminClient, log),
		// Sign-in methods review & unlink (FEATURE_SIGN_IN_METHODS): idempotency + daily removal quota (10/day).
		identity.WithSignInMethodsStore(identity.NewFirestoreSignInMethodsStore(identityRepo, idempotency.New(fsClient), quota.New(fsClient)), int64(cfg.Quota.SignInMethodRemovalsPerDay)),
		// Warn-only sign-in identity audit in GetMe (AUTH_IDENTITY_AUDIT, default off).
		identity.WithAuthIdentityAudit(cfg.AuthIdentityAudit, log),
		// Fast publication follows the commit; its transactional outbox covers process loss.
		identity.WithMediaRetirer(profileMediaRetirer{jobs: mediaMod.jobs}, log),
		identity.WithAvatarResolver(avatarResolver{lib: mediaMod.library, flags: featureFlags}),
		// A replaced or removed avatar goes to media's retire step (PROFILE_MEDIA_RETIRE).
		identity.WithPinChecker(pinChecker),
		identity.WithMessageBadge(messaging.NewUnreadBadge(messagingRepo), log), // GetMe.unread_conversation_count
		// GetMe.unread_notification_count: the unseen rows the caller would see (block, mute, blocked-by and the F-04
		// overflow lookup applied), not the raw count().
		identity.WithNotificationBadge(notifications.NewUnreadBadge(notifRepo, graphSvc, graphSvc), log),
		identity.WithExtrasFlags(featureFlags),
		identity.WithPushDrop(notifRepo), // an ended sign-in gets no more notifications
		// An unprotect publishes the privacy_public job (graph accepts the pending requests).
		identity.WithPrivacyListener(graph.NewPrivacyListener(jobsPublisher), log),
		identity.WithPrivacy(identity.PrivacyDeps{
			Repo: identityRepo, Set: protectedAuthors,
			Limits: identity.PrivacyLimits{SetMax: cfg.Privacy.ProtectedAuthorsMax},
		}),
		identity.WithProfileSnapshots(identity.ProfileSnapshotDeps{
			Publisher: jobsPublisher, Flags: featureFlags, Log: log,
		}),
	)
	// identitySvc's concrete type also implements identity.Directory (GetProfiles/Forget); asserted here
	// since identity.Service itself only exposes the Connect-handler-facing RPC methods.
	graphSvc.SetDirectory(identitySvc.(identity.Directory))
	lateDirectory.d = identitySvc.(identity.Directory)
	// HOT_SOCIAL_COUNTER_THRESHOLD (0 = off): the follower count of a very popular account leaves its users document
	// (hot_counter_wiring.go); communities and lists below.
	hotSocial := func(f hotcount.Family) *hotcount.Counter {
		if cfg.HotSocialCounterThreshold <= 0 {
			return nil
		}
		return hotcount.New(fsClient, f, cfg.HotSocialCounterThreshold)
	}
	graphRepo.SetHotFollowers(hotSocial(identity.FollowersFamily), knownFollowers(identitySvc.(identity.Directory)))

	// --- notifications (notifications_wiring.go): rows + FCM push, fed by graph and posts through the emitter slot.
	notifRepo.WithDirectory(identitySvc.(identity.Directory))
	notifMod, err := wireNotifications(cfg, log, notificationsDeps{
		notifRepo: notifRepo, identitySvc: identitySvc, fbApp: fbApp, identityCache: identityCache, protectedAuthors: protectedAuthors,
		graphSvc: graphSvc, featureFlags: featureFlags, bo: bo, notifSlot: notifSlot, identityRepo: identityRepo,
	})
	if err != nil {
		return nil, nil, err
	}
	actorAges, isNewActor, notifFanout, notifServer := notifMod.actorAges, notifMod.isNewActor, notifMod.fanout, notifMod.server
	notifAudience := notifMod.audience

	// posts and timeline: both services are registered behind FEATURE_POSTS. Their RPC bodies land later;
	// until then every RPC is Unimplemented once the flag is on. timeline gets only the
	// posts.Reader and graph.Reader seams (it never queries `posts` or `graph` itself).
	postsCache := posts.NewCache(cfg.CacheTTL, cfg.CachePostsEntries, cfg.CacheAuthorRecentEntries)
	postsRepo.SetWriters(posts.WriteDeps{
		Idempotency: idempotency.New(fsClient),
		Quotas:      quota.New(fsClient),
		Counters:    identityRepo,
		IDs:         snowflakeNode,
		Media:       postsMediaAttacher{lib: mediaMod.library},
		// The publish sweep reads the author's users/{uid} inside its transaction: never cached.
		Profiles: identityRepo,
		// Creator stats (F2): replies and quotes received, the view rollup's impressions, hot-counter folds.
		Stats: dailyStats,
	})
	// Beacons: the repo is built here because the outbox's beacon_cancelled handler (below) and the account-lifecycle
	// registration need it (the eraser step and export section are registered whether or not FEATURE_BEACONS is on);
	// the service and routes are wired below.
	beaconsRepo := beacons.NewFirestoreRepo(fsClient, quota.New(fsClient), idempotency.New(fsClient))
	// The durable outbox: DeletePost stages its post_delete item in the delete batch, CancelBeacon its beacon_cancelled
	// item in the cancel transaction; the sweep re-runs leftovers (the cancel notices through the real notifier, never
	// the test seam inlineBeaconEvents).
	beaconCancelHandler := beacons.NewCancelOutboxHandler(beaconsRepo, beaconNotifier{slot: notifSlot}, cfg.Beacons.MaxOpenSpots)
	ob, err := newOutbox(fsClient, mediaMod.jobs, beaconCancelHandler, log, bo.outboxNow)
	if err != nil {
		return nil, nil, err
	}
	if err := registerAvatarRetirement(ob, identityRepo, mediaMod.jobs, cfg.ProfileMediaRetire); err != nil {
		return nil, nil, err
	}
	// E-03: a like or repost notice whose publish failed is staged in the outbox and re-emitted by the sweep.
	if err := ob.Handle(engagementNoticeOutboxKind, engagementNoticeOutboxHandler(notifSlot, log)); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	engagementRetry := newEngagementNoticeRetry(fsClient, ob, cfg.Degraded == config.DegradedReadonly, log)
	// P1-1: every other row-bearing notification event whose publish failed is staged the same way.
	if err := ob.Handle(notificationEventOutboxKind, notificationEventOutboxHandler(notifSlot, log)); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	// A Full Story milestone whose notification was not handed off (story_rewards_wiring.go).
	if err := ob.Handle(stories.MilestoneOutboxKind, milestoneOutboxHandler(notifSlot, log)); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	// A Full Story note that ratings published or dismissed, whose follow-up failed (story_outcomes_wiring.go).
	storyOutcomes := newStoryOutcomes(fsClient, ob, storyPostLinks{FirestoreRepo: postsRepo, cache: postsCache}, notifSlot, featureFlags)
	if err := ob.Handle(stories.OutcomeOutboxKind, storyOutcomeOutboxHandler(storyOutcomes, log)); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	notifSlot.retry = newNotificationEventRetry(fsClient, ob, cfg.Degraded == config.DegradedReadonly, log)

	var inlinePostDeleteJobs posts.PostDeleteJobs = mediaMod.jobs
	if bo.inlinePostDeleteJobs != nil {
		inlinePostDeleteJobs = bo.inlinePostDeleteJobs(inlinePostDeleteJobs)
	}
	// moderation: ReportContent behind FEATURE_REPORTS. It reuses posts.GetForViewer and
	// identity.GetProfile for target visibility and writes only reports/* and the reports quota. The restrictions it stores
	// are asked here for the publish sweep, below for the recurring plans, and on every call (restrictions_interceptor.go).
	moderationRepo := moderation.NewFirestoreRepo(fsClient, quota.New(fsClient)).WithCursorKey(cfg.CursorHMACKey)
	restrictionCache := moderation.NewRestrictionCache(moderationRepo, nil)
	moderationRepo.WithRestrictionsChanged(restrictionCache.Forget)
	blockedFromPosting := postingBlocked(restrictionCache, nil)

	var subscriptionPostLimit func(context.Context, string) (int, error)
	var subscriptionSchedule func(context.Context, string) error
	// Rankings scores replies and revokes deleted posts' points through the post events; the writer and the parent
	// reader are filled in once rankings and posts exist.
	rankSlot := &rankingWriterSlot{}
	rankPostMeta := &rankingsPostMetaAdapter{}
	// The private-community seam of postNotifier, filled by registerCommunities (communities is built after posts).
	privateMembers := &privateMembersSlot{}
	postsSvc := posts.New(posts.Deps{
		PostTextLimit: func(ctx context.Context, uid string) (int, error) {
			if subscriptionPostLimit == nil {
				return 280, nil
			}
			return subscriptionPostLimit(ctx, uid)
		},
		ScheduleAccess: func(ctx context.Context, uid string) error {
			if subscriptionSchedule == nil {
				return apierr.SubscriptionRequired(posts.ScheduledPostsPlusFeature)
			}
			return subscriptionSchedule(ctx, uid)
		},
		Repo: postsRepo, Cache: postsCache, Events: postEventsTee{postNotifier{slot: notifSlot, members: privateMembers}, rankingPostEvents{slot: rankSlot, meta: rankPostMeta}},
		Jobs:      inlinePostDeleteJobs,
		Outbox:    ob,
		Directory: identitySvc.(identity.Directory),
		Graph:     graphSvc,
		CursorKey: cfg.CursorHMACKey,
		// Daily post spam caps (quota.Posts) and the same-day repeat-text check; per-minute limits stay in ratelimit_config.go.
		PostsPerDay: int64(cfg.Quota.PostsPerDay), NewAccountPostsPerDay: int64(cfg.Quota.NewAccountPostsPerDay),
		NewAccountWindow: cfg.Quota.NewAccountWindow,
		// Poll creation limits (config.Composer). The zero value would reject every poll.
		Poll: posts.PollLimits{
			MaxChoices: cfg.Composer.PollMaxChoices, ChoiceMaxCodepoints: cfg.Composer.PollChoiceMaxCodepoints,
			MinDuration: cfg.Composer.PollMinDuration, MaxDuration: cfg.Composer.PollMaxDuration,
		},
		// Scheduled posts: the repository and the limits come from config; the RPCs stay behind
		// FEATURE_SCHEDULED_POSTS (server.go), so wiring them costs nothing while the flag is off.
		Scheduled: postsRepo,
		Schedule: posts.ScheduleLimits{
			MaxPending: cfg.Scheduled.MaxPending, WindowCap: cfg.Scheduled.PerAuthorPerRun,
			MinLead: cfg.Scheduled.MinLead, Horizon: cfg.Scheduled.Horizon, TerminalTTL: cfg.Scheduled.TerminalTTL,
		},
		// The publish sweep behind /internal/cron/publish-scheduled. Flags is the registry's kill-switch
		// view (GloballyOff), so an allowlist or percent rollout still publishes every due item.
		Sweep: posts.SweepDeps{
			Repo: postsRepo, Flags: featureFlags, ReadOnly: cfg.Degraded == config.DegradedReadonly, Log: log,
			// A sweep-published post has no authenticated request behind it, so the recipient cap would not know the author is
			// new (and the profile cache entry is evicted right after the publish): hand it the createdAt the publish read.
			RecordAuthorAge: actorAges.Record,
			PostingBlocked:  blockedFromPosting,
			Limits: posts.SweepLimits{
				PerAuthorPerRun: cfg.Scheduled.PerAuthorPerRun,
				Limit:           cfg.Scheduled.SweepLimit, MaxPages: cfg.Scheduled.SweepMaxPages, Concurrency: cfg.Scheduled.SweepConcurrency,
				MaxLateness: cfg.Scheduled.MaxLateness, MaxAttempts: cfg.Scheduled.MaxAttempts, TerminalTTL: cfg.Scheduled.TerminalTTL,
			},
		},
	}, posts.WithAllowAnonymous(cfg.AuthEmulator), posts.WithProtectedAuthors(protectedAuthors))
	// Identity's UpdateProfile asks posts whether a post is the caller's own visible pin candidate. Bound here, once,
	// before ListenAndServe (posts needs identity.Directory, so identity was built first).
	pinChecker.c = posts.NewPinChecker(postsSvc)

	// engagement: likes and reposts behind FEATURE_ENGAGEMENT. posts and engagement need each
	// other (engagement drives posts' counters and clean-up, DeletePost releases through engagement's reposts
	// links), so the links are bound here, once, synchronously, before ListenAndServe.
	engagementRepo := engagement.NewFirestoreRepo(fsClient, engagement.WriteDeps{
		Writer: postsRepo, Counters: identityRepo, IDs: snowflakeNode,
		Idempotency: idempotency.New(fsClient), // AddBookmark / RemoveBookmark idempotency docs
		Views:       postsRepo,                 // RecordImpressions: posts' view shards and rollup markers (F1)
		Stats:       dailyStats,                // creator stats (F2): likes and reposts received
	})
	audienceSvc := postsSvc
	if bo.audienceSource != nil {
		audienceSvc = bo.audienceSource(postsSvc)
	}
	engAudience := rowAudience(posts.AudienceOf(audienceSvc))
	// messages_commits_daily is keyed by the caller's session cut as well (lane D PR 5), peeked from identity's profile
	// cache (never a read on a miss).
	rlCfg := withCommitCapCutKey(RateLimitConfig(cfg), identityCutPeek(identityCache.GetProfile))
	// RATE_LIMIT_SHARED_DAILY_CAPS: the abuse-sensitive daily caps also count on Firestore, across instances (shared_caps.go).
	sharedCaps := sharedCapsCounter(cfg, fsClient)
	shareInterceptorCaps(rlCfg, sharedCaps)
	// F-03: ListBookmarks and ListLikedPosts drop rows whose author is not ACTIVE through identity's Directory (the page
	// fails closed without it), so a wiring regression refuses to start instead.
	engagementDir := identitySvc.(identity.Directory)
	if err := requireAuthorStatusSeams([]protectedSeam{{"engagement.Deps.Directory (identity.Directory)", engagementDir}}); err != nil {
		return nil, nil, err
	}
	rankPostMeta.viewer = postsSvc
	engagementMod, err := engagement.New(engagement.Deps{
		Repo: engagementRepo, Posts: postsSvc.(posts.Engagement), Reader: postsSvc, Directory: engagementDir,
		Events:   engagementNotifier{slot: notifSlot, retry: engagementRetry},
		CacheTTL: cfg.CacheTTL, AllowAnonymous: cfg.AuthEmulator,
		// Bookmarks: the repo is the engagement repo, the cap is config, not a literal.
		BookmarkRepo: engagementRepo, BookmarksMaxPerUser: cfg.Quota.BookmarksMaxPerUser,
		// ListBookmarks: the graph snapshot filters blocked and muted authors, the flags decide viewer-state
		// hydration, the cursor key seals the page tokens, and readonly mode skips the lazy prune.
		Graph: graphSvc, Flags: featureFlags, CursorKey: cfg.CursorHMACKey, ReadOnly: cfg.Degraded == config.DegradedReadonly,
		// Both lists decide protected authors' rows through the one posts.Audience.
		Audience: engAudience,
		// VotePoll: the vote batch, the vote doc TTL and the lazy userLikes trim are config.
		PollRepo: engagementRepo, PollVoteTTLAfterClose: cfg.Composer.PollVoteTTLAfterClose, PollViewerVotesKept: cfg.Composer.PollViewerVotesKept, PollVoteChangesMax: cfg.Composer.PollVoteChangesMax,
		// RecordPostShare and the direct-message share seam: the postShares markers (shares design D4).
		ShareRepo: engagementRepo,
		// RecordImpressions: users/{uid}/impressions (F1 post views).
		ImpressionRepo: engagementRepo,
		OnRankEvent:    rankSlot.onEngagement,
	})
	if err != nil {
		return nil, nil, fmt.Errorf("engagement: %w", err)
	}
	postsRepo.SetRepostLinks(engagementMod)
	postsSvc.(interface{ SetRepostLinks(posts.RepostLinks) }).SetRepostLinks(engagementMod)
	engagementServer := engagement.NewServer(engagementMod, featureFlags, engagement.WithBookmarks(engagementMod))
	postsServer := posts.NewServer(postsSvc, featureFlags, posts.WithViewerFlags(engagementMod), posts.WithScheduler(postsSvc.(posts.Scheduler)), posts.WithScheduledEditor(postsSvc.(posts.ScheduledEditor)))
	// The removal log is built only when FEATURE_REMOVED_IDS is not off: off means no instance cache, no reads and
	// no reset of cached client feeds (timeline treats a nil Removals as "no removed_ids"). Allowlist and percent
	// modes are enforced per caller in timeline.removedIDs.
	var removals posts.Removals
	if cfg.FeatureRemovedIDs.Mode != flags.Off {
		removals = posts.NewRemovalLog(postsRepo, cfg.CacheTTL, nil)
	}
	// Lists: the repo, the service and the one identity adapter over users/{uid}.homeTabs are built before the timeline
	// because the timeline's SetHomeTabs reads lists through lists.Reader (the service) and writes tabs through the adapter
	// (timeline.HomeTabsStore); the same adapter is lists.Pins, so DeleteList unpins and UpdateList retitles. Routes are mounted below.
	listsRepo := lists.NewFirestoreRepo(fsClient, quota.New(fsClient), idempotency.New(fsClient))
	listsRepo.SetTxProfiles(identityRepo) // W5-45 / L-4: the target's status is read fresh inside the AddListMember transaction
	listsRepo.SetHotFollowers(hotSocial(lists.FollowersFamily))
	homeTabs := identity.NewHomeTabs(identityRepo, idempotency.New(fsClient), identityCache)
	listsSvc := lists.New(lists.Deps{
		Repo: listsRepo, Directory: identitySvc.(identity.Directory), IDs: snowflakeNode, Graph: graphSvc, CursorKey: cfg.CursorHMACKey,
		Pins: homeTabs,
		Limits: lists.Limits{
			MaxPerUser: cfg.Lists.MaxPerUser, CacheEntries: cfg.Lists.CacheEntries, MaxMembers: cfg.Lists.MaxMembers,
		},
	})
	listsReader := listsSvc.(lists.Reader)
	// Communities: the repo is built here because the account-lifecycle registration below needs it (the eraser step
	// and export section are registered whether or not FEATURE_COMMUNITIES is on); the service and routes are wired with the lists routes.
	postModerator := posts.NewCommunityModerator(fsClient)
	communitiesRepo := communities.NewFirestoreRepo(fsClient, idempotency.New(fsClient)).
		WithHotMembers(hotSocial(communities.MembersFamily)).
		WithPostModerator(postModerator).                         // the Hide / Restore post write (A12)
		WithHiddenPosts(postModerator).                           // the Hidden posts queue (ListHiddenCommunityPosts)
		WithAvatars(communityAvatarLoader{lib: mediaMod.library}) // UpdateCommunity's avatar attach
	mediaMod.jobs.WithCommunityImages(communitiesRepo) // the COMMUNITY_AVATAR retire step's fresh read
	registerCommunityAvatarRetirement(ob, communitiesRepo, cfg.ProfileMediaRetire)
	messagingRepo.WithGroupPhotos(groupPhotoLoader{lib: mediaMod.library}) // UpdateGroupSettings' photo attach
	mediaMod.jobs.WithGroupImages(messagingRepo)
	registerGroupPhotoRetirement(ob, messagingRepo, cfg.ProfileMediaRetire)
	if err := registerEmptyGroupCleanup(ob, messagingRepo, log); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	// F-03: every feed drops rows whose author is not ACTIVE through identity's Directory (the page fails closed without it),
	// so a wiring regression refuses to start instead.
	timelineDir := identitySvc.(identity.Directory)
	if err := requireAuthorStatusSeams([]protectedSeam{{"timeline.Deps.Directory (identity.Directory)", timelineDir}}); err != nil {
		return nil, nil, err
	}
	timelineServer := timeline.NewServer(timeline.Deps{
		Flags: featureFlags, Posts: postsSvc, Graph: graphSvc, Directory: timelineDir, Viewer: engagementMod,
		Removals: removals, Lists: listsReader,
		CursorKey: cfg.CursorHMACKey, TokenTTL: cfg.TimelineTokenTTL, SettleWindow: cfg.TimelineSettleWindow, MaxChunkReads: cfg.TimelineMaxChunkReads,
	}, timeline.WithProtectedAuthors(protectedAuthors),
		timeline.WithHomeTabs(timeline.HomeTabsDeps{Store: homeTabs, Lists: listsReader, Flags: featureFlags, Max: cfg.Lists.HomeTabsMaxPinned}))

	// SearchPosts decides every row through a snapshot-based posts.Audience over the same loader (the
	// block test is the held graph snapshot, no read), exactly as the timelines do.
	searchAudience := posts.NewSnapshotAudience(protectedAuthors)

	// L-5: every module reads a nil loader or audience as "nobody is protected", so a refactor that drops one seam
	// would fail open. All eight are passed above from these values; refuse to start if any is nil.
	if err := requireProtectedSeams([]protectedSeam{
		{"identity.ProtectedAuthors loader", protectedAuthors},
		{"graph.Deps.Protected", protectedAuthors},
		{"identity.WithProtectedAuthors", protectedAuthors},
		{"notifications.FanoutDeps.Audience", notifAudience},
		{"posts.WithProtectedAuthors", protectedAuthors},
		{"engagement.Deps.Audience (posts.AudienceOf)", engAudience},
		{"timeline.WithProtectedAuthors", protectedAuthors},
		{"search.PostsDeps.Audience (posts.NewSnapshotAudience)", protectedAuthors},
	}); err != nil {
		return nil, nil, err
	}

	// --- account lifecycle: DeleteAccount / RequestAccountExport / GetAccountExport and the job
	// handlers. The Firebase Auth admin client (built above) is handed only to identity (IAM control C2); the
	// publisher and the exports bucket client are lazy, so nothing here does I/O before ListenAndServe.
	exportStore, err := objstore.New(cfg.ExportBucket)
	if err != nil {
		return nil, nil, fmt.Errorf("export store: %w", err)
	}
	lifecycle, err := identity.NewLifecycle(identity.LifecycleDeps{
		Repo: identityRepo, Cache: identityCache, Publisher: jobsPublisher, Auth: authAdminClient, Objects: exportStore,
		Log: log, ProjectID: cfg.ProjectID,
		ExportRetention: cfg.ExportRetention, ExportURLTTL: cfg.ExportURLTTL,
		Snapshots: profileSnapshotWriter{postsRepo}, Flags: featureFlags,
	})
	if err != nil {
		return nil, nil, fmt.Errorf("account lifecycle: %w", err)
	}
	if err := apilifecycle.RegisterContentLifecycle(lifecycle, fsClient, postsRepo, graphRepo, mediaMod.purger, notifRepo, engagementRepo, moderationRepo, identityRepo); err != nil {
		return nil, nil, err
	}
	// messaging: the erase step and export section are registered whether or not FEATURE_MESSAGING is on; the
	// step runs after follow_requests, before identity. The repo is also the send path's storage (wired with the routes).
	// Encrypted chat images: the chat-media bucket (lazy client, signing only; FEATURE_CHAT_MEDIA gates the RPCs);
	// the account eraser deletes the files of message archives there.
	chatMediaStore, err := objstore.New(cfg.ChatMediaBucket)
	if err != nil {
		return nil, nil, fmt.Errorf("chat media store: %w", err)
	}
	if err := apilifecycle.RegisterMessagingLifecycle(lifecycle, messagingRepo, identitySvc.(identity.Directory), graphSvc, chatMediaStore, log); err != nil {
		return nil, nil, fmt.Errorf("messaging lifecycle registry: %w", err)
	}
	// lists: the erase step and export section are registered whether or not FEATURE_LISTS is on; the step runs
	// after messaging, before identity. The repo is also the write path's storage (wired with the routes).
	if err := apilifecycle.RegisterListsLifecycle(lifecycle, listsRepo, identityRepo, identitySvc.(identity.Directory), graphSvc); err != nil {
		return nil, nil, fmt.Errorf("lists lifecycle registry: %w", err)
	}
	// poll_votes: the erase step and export section are registered whether or not FEATURE_POLLS is on; the step runs after
	// messaging and lists, before identity (appended, never inserted: step names are persisted).
	if err := apilifecycle.RegisterPollVoteLifecycle(lifecycle, engagementRepo, cfg.Composer.PollVoteTTLAfterClose); err != nil {
		return nil, nil, fmt.Errorf("poll_votes lifecycle registry: %w", err)
	}
	// communities: the erase step and export section are registered whether or not FEATURE_COMMUNITIES is on; the
	// step runs after poll_votes, before identity (appended, never inserted: step names are persisted).
	if err := apilifecycle.RegisterCommunitiesLifecycle(lifecycle, communitiesRepo, identitySvc.(identity.Directory)); err != nil {
		return nil, nil, fmt.Errorf("communities lifecycle registry: %w", err)
	}
	// beacons: the erase step and export section are registered whether or not FEATURE_BEACONS is on; the step runs
	// after communities, before identity (appended, never inserted: step names are persisted).
	if err := apilifecycle.RegisterBeaconsLifecycle(lifecycle, beaconsRepo, beaconNotifier{slot: notifSlot}, cfg.Beacons.MaxOpenSpots); err != nil {
		return nil, nil, fmt.Errorf("beacons lifecycle registry: %w", err)
	}
	// outbox: the user's pending work items (outbox/{kind}:{key}, uid ==); appended after beacons, before identity.
	if err := apilifecycle.RegisterOutboxLifecycle(lifecycle, ob); err != nil {
		return nil, nil, fmt.Errorf("outbox lifecycle registry: %w", err)
	}
	// A MESSAGE report reaches the message only through messaging; bound once the messaging service exists.
	lateMessages := &apimoderation.LateMessageLookup{}
	// A COMMUNITY report reaches the community only through communities.CommunityReporter; bound once the communities service exists.
	lateCommunities := &apimoderation.LateCommunityLookup{}
	// A BEACON report reaches the beacon only through beacons.BeaconReporter; bound once the beacons service exists.
	lateBeacons := &apimoderation.LateBeaconLookup{}
	// Plan: a LIST report reaches the list only through lists.ListReporter (the lists service, built above).
	listReporter, ok := listsSvc.(lists.ListReporter)
	if !ok {
		return nil, nil, errors.New("lists service does not implement ListReporter")
	}
	moderationSvc := moderation.New(moderation.Deps{
		Repo: moderationRepo, Posts: postsSvc, Accounts: identitySvc, Directory: lateDirectory.d, Messages: lateMessages, Lists: apimoderation.ListReportLookup{R: listReporter}, Communities: lateCommunities, Beacons: lateBeacons, Articles: apimoderation.ArticleReportLookup{R: articles.NewEvidenceReader(fsClient)},
		ReportsPerDay:           int64(cfg.Quota.ReportsPerDay),
		NewAccountReportsPerDay: int64(cfg.Quota.NewAccountReportsPerDay),
		NewAccountWindow:        cfg.Quota.NewAccountWindow,
		AllowAnonymous:          cfg.AuthEmulator,
	})
	moderationServer := moderation.NewServer(moderationSvc, featureFlags).
		WithEnforcements(moderationRepo, nil).
		WithRiskHasher(riskhash.New(cfg.CursorHMACKey, "dzeroth/moderation/cluster/v1", cfg.TrustedProxyHops))
	// The moderation console: every RPC checks the caller's staff role (staffRoles/{uid}) server-side.
	moderationAdmin := moderation.NewAdminServer(moderation.AdminDeps{
		Staff: moderationRepo, Cases: moderationRepo, Audit: moderationRepo, Posts: postsRepo, Cleanup: postsRepo,
		Answers:      stories.NewLifecycle(fsClient),
		Enforcements: moderationRepo,
		ReauthMaxAge: cfg.StaffReauthMaxAge,
	})
	challengeServer := moderation.NewChallengeServer(moderationRepo, postsSvc, featureFlags)
	// post_delete (media, engagement): one message, one composite handler.
	postDeleteJob := postDeleteChain{
		rankings: rankingDeleteJob{slot: rankSlot, gone: postGone{postsRepo}},
		media:    mediaMod.jobs,
		eng:      engagement.NewJobs(engagementRepo, postsRepo, postGone{postsRepo}, jobsPublisher),
		pins:     identity.NewPinJobs(identityRepo, postGone{postsRepo}, identitySvc.(identity.Directory).Forget),
		// The article rooted at a post deleted through posts.Delete goes with it (no orphan library entry).
		articles: articles.NewPostDeleteJobs(fsClient, postGone{postsRepo}),
		// A reply's or quote's count release that DeletePost could not apply inline is finished here.
		counters: posts.NewCounterReleaseJobs(postsRepo),
		// A post that was somebody's full story leaves that story.
		stories: storyAnswerDeleteJob{lifecycle: stories.NewLifecycle(fsClient), gone: postGone{postsRepo}},
	}
	if err := lifecycle.RegisterJobHandler(media.JobKindPostDelete, postDeleteJob); err != nil {
		return nil, nil, fmt.Errorf("post_delete job handler: %w", err)
	}
	// profile_media_retired: the media step that schedules a replaced or removed avatar
	// for deletion. Registered whatever PROFILE_MEDIA_RETIRE says: with the switch off the handler acks without
	// action, so a message published by a revision that had it on is never left in a retry loop.
	if err := lifecycle.RegisterJobHandler(media.JobKindProfileMediaRetired, mediaMod.jobs.RetireHandler()); err != nil {
		return nil, nil, fmt.Errorf("profile_media_retired job handler: %w", err)
	}
	// privacy_public: graph accepts the pending follow requests of an account that went public.
	// Never gated: a message published before a flag change is still honoured.
	if err := lifecycle.RegisterJobHandler(graph.JobKindPrivacyPublic, graphSvc.PrivacyPublicJob(graphRepo, log)); err != nil {
		return nil, nil, fmt.Errorf("privacy_public job handler: %w", err)
	}
	identityServer := identity.NewServer(identitySvc,
		identity.WithAllowAnonymous(cfg.AuthEmulator), identity.WithFlagChecker(featureFlags),
		// F2 Creator Studio insights: the caller's dailyStats and their top posts by views (posts, through the adapter).
		identity.WithCreatorInsights(identity.NewCreatorInsights(identity.InsightsDeps{
			Flags: featureFlags, Stats: dailyStats, TopPosts: topPostsAdapter{src: postsRepo},
			StatsSince: cfg.CreatorInsightsStatsSince, // no % change while the previous window predates collection
			CacheTTL:   identity.InsightsCacheTTL,     // a repeat call within a minute reads nothing (P1-3)
		})),
		identity.WithLifecycle(lifecycle), identity.WithReauthMaxAge(cfg.AccountDeleteReauthMaxAge))
	graphServer := graph.NewServer(graphSvc)

	// --- interceptors --- (interceptors_wiring.go). The dev Plus grant is bound once billing is wired, below.
	interceptors, bindDevPlus, err := buildInterceptors(cfg, log, interceptorDeps{
		identitySvc: identitySvc, identityCache: identityCache, actorAges: actorAges, featureFlags: featureFlags,
		fsClient: fsClient, appCheckVerifier: appCheckVerifier, idVerifier: idVerifier, rlCfg: rlCfg, mediaMod: mediaMod,
		restrictions: restrictionCache,
	})
	if err != nil {
		return nil, nil, err
	}

	// M8: outside ENV=local, config.Load already refuses to start unless both InternalOIDCAudience and
	// InternalOIDCAllowedEmails are set (fail closed), so /internal/* is only ever unauthenticated here
	// when cfg.Env == "local" â€” where no real Pub/Sub push subscription exists yet to forge a call from.
	protectInternal := func(h http.Handler) http.Handler { return h }
	if cfg.InternalOIDCAudience != "" {
		protectInternal = pubsubpush.NewVerifier(cfg.InternalOIDCAudience, cfg.InternalOIDCAllowedEmails...).Middleware
	}

	// Every route goes through the route table (routes.go): Connect services always get the interceptor chain above,
	// /internal/* always gets protectInternal, and only the patterns in publicRoutes are served without auth.
	routes := newRouteTable(interceptors, protectInternal, log, cfg.ProjectID)
	billingBindings := billing.NewFirestoreBindings(fsClient).WithLogger(log)
	customerEraser := billing.NewCustomerEraser(billingBindings, log)
	if e := apilifecycle.RegisterBillingLifecycle(lifecycle, billingBindings, customerEraser); e != nil {
		return nil, nil, e
	}
	// impressions: users/{uid}/impressions (F1 post views); appended last, after billing_bindings.
	if e := apilifecycle.RegisterImpressionLifecycle(lifecycle, engagementRepo); e != nil {
		return nil, nil, fmt.Errorf("impressions lifecycle registry: %w", e)
	}
	// daily_stats: users/{uid}/dailyStats (F2 creator insights); appended last, after impressions.
	if e := apilifecycle.RegisterDailyStatsLifecycle(lifecycle, dailyStats); e != nil {
		return nil, nil, fmt.Errorf("daily stats lifecycle registry: %w", e)
	}
	billingMod, err := wireBilling(cfg, log, routes, billingBindings, func(uid string) bool { return featureFlags.Enabled(uid, plusSalesFlag) })
	if err != nil {
		return nil, nil, err
	}
	subscriptionPostLimit, subscriptionSchedule = billingMod.postLimit, billingMod.schedulePosts
	if bo.scheduleAccess != nil {
		subscriptionSchedule = bo.scheduleAccess
	}
	bindDevPlus(billingMod.devPlus)
	customerEraser.Bind(billingMod.customers) // no billing configured: the deletion step skips the provider
	// /health is the canonical path: Cloud Run's Google front end reserves URL paths ending in "z" on
	// *.run.app, so external requests to /healthz never reach the container. /healthz stays as an alias.
	routes.public("/health", http.HandlerFunc(health.Handler()))
	routes.public("/healthz", http.HandlerFunc(health.Handler()))

	// Hardening (2026-09-27 security audit, informational finding): connect.WithReadMaxBytes caps the
	// *decompressed* body size at the Connect codec layer (a gzip-bomb guard â€” see limits.MaxRequestBytes's
	// doc comment); http.MaxBytesHandler below caps the raw bytes read off the socket before that.
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return identityv1connect.NewIdentityServiceHandler(identityServer, o...)
	})

	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return graphv1connect.NewGraphServiceHandler(graphServer, o...)
	})

	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return postsv1connect.NewPostServiceHandler(postsServer, o...)
	})
	// The article server is kept so Full Story can wire its story summaries and scam-link check below.
	articlesServer := articles.NewServer(fsClient, postsSvc, featureFlags, func(ctx context.Context, uid, id string) (string, error) {
		ref, err := mediaMod.library.ResolvePostCover(ctx, uid, id)
		return ref.URL, err
	}).WithPublishingAccess(billingMod.publishArticle).WithImages(articleImageResolver{mediaMod.library}, articleImageAttacher{mediaMod.library})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return articlesv1connect.NewArticleServiceHandler(articlesServer, o...)
	})

	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return timelinev1connect.NewTimelineServiceHandler(timelineServer, o...)
	})

	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return engagementv1connect.NewEngagementServiceHandler(engagementServer, o...)
	})

	// Messaging (messaging_wiring.go): the service, its routes and the realtime hub; the suggestion sources and the key
	// directory are late-bound below, once beacons, communities and keys exist.
	msgWiring, err := registerMessaging(routes, cfg, log, messagingDeps{
		messagingRepo: messagingRepo, graphSvc: graphSvc, graphRepo: graphRepo.OwnSideTxReader(), identitySvc: identitySvc, identityRepo: identityRepo,
		identityCache: identityCache, sharedCaps: sharedCaps, notifSlot: notifSlot, postsSvc: postsSvc, engagementMod: engagementMod,
		lateMessages: lateMessages, floors: floors, featureFlags: featureFlags, chatMedia: chatMediaStore,
	})
	if err != nil {
		return nil, nil, err
	}
	suggestPlans, suggestCommunities, keyDevices := msgWiring.suggestPlans, msgWiring.suggestCommunities, msgWiring.keyDevices
	realtimeHub, messagingSvc := msgWiring.hub, msgWiring.svc

	// Lists: all seven routes are mounted so the interceptor chain covers them.
	// Lists: the write path (CreateList, UpdateList, DeleteList; AddListMember, RemoveListMember) and the reads (GetList, ListUserLists, ListListMembers) behind
	// FEATURE_LISTS. listsSvc (built above, before the timeline) also implements lists.Reader. Pins is the identity home-tabs adapter: a
	// DeleteList removes the owner's own pin; another user's pin of it dangles and the client shows it unavailable (GetMe adds no read).
	listsServer := lists.NewServer(featureFlags, listsSvc)
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return listsv1connect.NewListServiceHandler(listsServer, o...)
	})

	// Communities (communities_wiring.go): the service, its routes, the posting gate and the community feeds.
	communitiesSvc, handlePrefixes, err := registerCommunities(routes, cfg, communitiesDeps{
		identitySvc: identitySvc, timelineServer: timelineServer, communitiesRepo: communitiesRepo, graphSvc: graphSvc,
		snowflakeNode: snowflakeNode, featureFlags: featureFlags, lateCommunities: lateCommunities, postsSvc: postsSvc, sharedCaps: sharedCaps,
		notifSlot: notifSlot, privateMembers: privateMembers,
		activity: communityActivity{flags: featureFlags, posts: postsRepo, plans: beaconsRepo},
		audiences: []namedAudience{
			{"posts.AudienceOf (posts, engagement)", posts.AudienceOf(postsSvc)},
			{"timeline.Server.Audience", timelineServer.Audience()},
			{"search.PostsDeps.Audience", searchAudience},
		},
	})
	if err != nil {
		return nil, nil, err
	}

	// BeaconService uses the shared interceptor chain. Community plans also require the communities gate and membership.
	// Location is built before beacons (plan areas and ListNearbyBeacons read its catalogue and Reader; location imports
	// no other module); its lifecycle step and routes are registered after beacons, below.
	locationMod, err := newLocationModule(fsClient, cfg, featureFlags, snowflakeNode)
	if err != nil {
		return nil, nil, err
	}
	var beaconEvents beacons.Events = beaconNotifier{slot: notifSlot} // request, accept and cancel â†’ notifications (PR 5)
	if bo.inlineBeaconEvents != nil {
		beaconEvents = bo.inlineBeaconEvents(beaconEvents)
	}
	beaconsSvc, err := registerBeacons(routes, lateBeacons, suggestPlans, beacons.Deps{
		TxProfiles: identityRepo, TxGraph: graphRepo, TxCommunities: communitiesRepo,
		Repo: beaconsRepo, Directory: identitySvc.(identity.Directory), Graph: graphSvc, Communities: communitiesSvc.(communities.Reader),
		CommunityFlags: featureFlags, Flags: featureFlags, Follows: graphSvc, IDs: snowflakeNode, CursorKey: cfg.CursorHMACKey,
		Events: beaconEvents,
		Outbox: ob, // the cancellation notices: staged in the cancel transaction, re-run by the outbox sweep (B07)
		Limits: beacons.Limits{
			MaxOpenPerUser: cfg.Beacons.MaxOpenPerUser, MaxPendingRequests: cfg.Beacons.MaxPendingRequests, MaxOpenSpots: cfg.Beacons.MaxOpenSpots,
			NearbyKMin: cfg.Location.NearbyKMin,
		},
		Areas: locationMod.catalog, MyArea: locationMod.svc, // plan areas and ListNearbyBeacons (Location P2)
	})
	if err != nil {
		return nil, nil, err
	}
	communityMates, ok := communitiesSvc.(communityCoMembers)
	if !ok {
		return nil, nil, errors.New("communities service does not implement RecentCoMembers")
	}
	suggestCommunities.src = communityMates
	if err := wireCommonGround(graphSvc.SetCommonSource, featureFlags, beaconsSvc, communitiesSvc); err != nil {
		return nil, nil, err
	}
	// Post.beacon: CreatePost's beacon_id and the card hydration of every post producer (posts, timeline, the engagement
	// owner lists, and SearchPosts below through PostsDeps.Plans).
	plans := postPlans{svc: beaconsSvc}
	wirePostPlans(plans, postsSvc, postsServer, timelineServer, engagementServer)

	// Full Story (FEATURE_FULL_STORY): the StoryService, Post.story on every producer (search below through PostsDeps.Stories)
	// and the create-time scam-link check. Its lifecycle step is appended after rankings.
	storiesMod, err := registerStories(routes, cfg, storiesDeps{
		fsClient: fsClient, postsRepo: postsRepo, postsCache: postsCache, postsSvc: postsSvc,
		directory: identitySvc.(identity.Directory), graph: graphSvc, blocks: graphSvc, flags: featureFlags, ids: snowflakeNode, outcomes: storyOutcomes, outbox: ob, log: log,
	}, postsServer, timelineServer, engagementServer, articlesServer)
	if err != nil {
		return nil, nil, err
	}
	// An article update may not add a link on the scam-link list (Full Story audit P1-4).
	articlesServer.SetScamLinks(storiesMod.scams)

	// Location: the module was built before beacons (the catalogue is parsed there: a bad areas.json fails boot); its
	// lifecycle step and export section are registered after every other module's (users/{uid}/locationArea and
	// users/{uid}/locationConsents; the step runs after daily_stats). All four LocationService routes are mounted so the
	// interceptor chain covers them; the handler runs the FEATURE_LOCATION class per RPC (SetArea on for the caller,
	// ListAreas not globally off, GetLocationSettings and ClearArea in every mode).
	if err := apilifecycle.RegisterLocationLifecycle(lifecycle, locationMod.repo, locationMod.catalog); err != nil {
		return nil, nil, fmt.Errorf("location lifecycle registry: %w", err)
	}
	// Key directory: one repository, shared by the lifecycle and the service. Its lifecycle step and export section are
	// appended last, after location (users/{uid}/keyDevices and its keyPackages pools; step names are persisted in running
	// deletion jobs, so steps are only ever appended).
	keysRepo := keys.NewFirestoreRepo(fsClient)
	if err := apilifecycle.RegisterKeysLifecycle(lifecycle, keysRepo); err != nil {
		return nil, nil, fmt.Errorf("keys lifecycle registry: %w", err)
	}
	// Explore "Not interested" records (users/{uid}/exploreHidden): the erase step and export section are registered whether
	// or not FEATURE_EXPLORE_FEED is on, appended after keys (step names are persisted in running deletion jobs).
	if err := apilifecycle.RegisterExploreHiddenLifecycle(lifecycle, search.NewHiddenLifecycleStore(fsClient)); err != nil {
		return nil, nil, fmt.Errorf("explore_hidden lifecycle registry: %w", err)
	}
	rankingsRepo := rankings.NewFirestoreRepo(fsClient)
	if err := apilifecycle.RegisterRankingsLifecycle(lifecycle, rankingsRepo); err != nil {
		return nil, nil, fmt.Errorf("rankings lifecycle registry: %w", err)
	}
	// Full Story: storyNodes, storyNodeVotes, storyVoters and storyVoteClaims rows by the account, and the creatorId and
	// postAuthorId pointers to it, appended after rankings (step names are persisted in running deletion jobs).
	if err := apilifecycle.RegisterStoriesLifecycle(lifecycle, storiesMod.lifecycle); err != nil {
		return nil, nil, fmt.Errorf("stories lifecycle registry: %w", err)
	}
	rankingsSvc := rankings.NewService(rankings.Deps{
		Repo:        rankingsRepo,
		Geo:         rankings.NewGeoResolver(locationMod.catalog),
		Directory:   identitySvc.(identity.Directory),
		ActivePlans: rankingsActivePlanAdapter{repo: beaconsRepo, flags: featureFlags},
		PostMeta:    rankingsPostMetaAdapter{viewer: postsSvc},
		Flags:       featureFlags,
		CacheTTL:    cfg.CacheTTL,
		// Moderation's leaderboard disqualifications (enforcements, accountRestrictions/{uid}).
		Disqualified: moderationRepo,
		// The graph's block contract on the leaderboard and the creator breakdown (a blocker never shows, nor their plan).
		Blocks: graphSvc,
	})
	rankSlot.w = rankingsSvc
	if err := ob.Handle(beacons.CheckInKind, beacons.NewCheckInHandler(beaconsRepo, rankSlot.onCheckIn)); err != nil {
		return nil, nil, fmt.Errorf("outbox: %w", err)
	}
	rankingsHandler := rankings.NewHandler(rankingsSvc)
	// The KeyService (keys_wiring.go), built after messaging: it asks the messaging send rules.
	if err := registerKeys(routes, cfg, log, keysDeps{
		keysRepo: keysRepo, messagingSvc: messagingSvc, identitySvc: identitySvc, featureFlags: featureFlags, sharedCaps: sharedCaps,
		isNewActor: isNewActor, groupDevices: messagingRepo, notifRepo: notifRepo, floors: floors, keyDevices: keyDevices,
	}); err != nil {
		return nil, nil, err
	}
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return locationv1connect.NewLocationServiceHandler(locationMod.server, o...)
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return rankingsv1connect.NewRankingServiceHandler(rankingsHandler, o...)
	})

	trendsRefresher, err := registerSearch(routes, cfg, log, searchDeps{
		fsClient: fsClient, identitySvc: identitySvc, featureFlags: featureFlags, graphSvc: graphSvc, handlePrefixes: handlePrefixes,
		postsSvc: postsSvc, engagementMod: engagementMod, searchAudience: searchAudience, plans: plans,
		protectedAuthors: protectedAuthors, listsSvc: listsSvc, communitiesSvc: communitiesSvc, stories: storiesMod.summaries,
	})
	if err != nil {
		return nil, nil, err
	}

	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return moderationv1connect.NewModerationServiceHandler(moderationServer, o...)
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return moderationv1connect.NewModerationAdminServiceHandler(moderationAdmin, o...)
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return moderationv1connect.NewChallengeServiceHandler(challengeServer, o...)
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return notificationsv1connect.NewNotificationServiceHandler(notifServer, o...)
	})
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return mediav1connect.NewMediaServiceHandler(mediaMod.server, o...)
	})

	registerInternalRoutes(routes, cfg, log, internalRouteDeps{
		fsClient:  fsClient,
		lifecycle: lifecycle, messagingRepo: messagingRepo, engagementRepo: engagementRepo, trendsRefresher: trendsRefresher,
		mediaMod: mediaMod, rankingsSvc: rankingsSvc, ob: ob, postsRepo: postsRepo, featureFlags: featureFlags,
		postsCache: postsCache, postsSvc: postsSvc, billingMod: billingMod, notifRepo: notifRepo, notifFanout: notifFanout,
		beaconsRepo: beaconsRepo, beaconsSvc: beaconsSvc, realtimeHub: realtimeHub, notifSlot: notifSlot, storyOutcomes: storyOutcomes,
		postingBlocked: blockedFromPosting,
	})

	registerWebPreview(routes, cfg, log, webPreviewDeps{
		beaconsSvc: beaconsSvc, postsSvc: postsSvc, identitySvc: identitySvc, protectedAuthors: protectedAuthors,
		featureFlags: featureFlags, rankingsSvc: rankingsSvc, communities: communitiesSvc.(communities.Reader),
		articles: articles.NewPublicReader(fsClient),
		resolveArticleCover: func(ctx context.Context, uid, id string) (string, error) {
			ref, err := mediaMod.library.ResolvePostCover(ctx, uid, id)
			return ref.URL, err
		},
		mediaSign: previewMediaSigner(cfg, mediaMod),
	})

	registerWaitlist(routes, cfg, log, fsClient)

	handler := outerHandler(cfg, routes)
	transferred = true
	return handler, fsClient, nil
}

// accountStatusAdapter adapts identity.Service to authn.AccountStatusProvider without either package
// importing the other's concrete types (modules/platform depend on interfaces only).
type accountStatusAdapter struct {
	svc identity.Service
	// peek and ages (both optional) record the caller's createdAt after the status lookup has cached the profile:
	// a 0-read cache peek that lets the notifications recipient cap tell a new account at emit time.
	peek func(uid string) (identity.Profile, bool)
	ages *accountAges
}

func (a accountStatusAdapter) AccountStatus(ctx context.Context, uid string) (bool, authn.AccountStatus, error) {
	exists, status, err := a.svc.AccountStatus(ctx, uid)
	return a.adapt(uid, exists, status, err)
}

// FreshAccountStatus implements authn.FreshAccountStatusProvider (onboarding audit P1-1): GetMe's recheck that skips
// the short "no profile yet" cache.
func (a accountStatusAdapter) FreshAccountStatus(ctx context.Context, uid string) (bool, authn.AccountStatus, error) {
	exists, status, err := a.svc.AccountStatusFresh(ctx, uid)
	return a.adapt(uid, exists, status, err)
}

func (a accountStatusAdapter) adapt(uid string, exists bool, status identity.AccountStatus, err error) (bool, authn.AccountStatus, error) {
	if err != nil {
		return false, authn.AccountStatusUnknown, err
	}
	if exists && a.ages != nil && a.peek != nil {
		if p, ok := a.peek(uid); ok {
			a.ages.Record(uid, p.CreatedAt)
		}
	}
	switch status {
	case identity.AccountStatusActive:
		return exists, authn.AccountStatusActive, nil
	case identity.AccountStatusSuspended:
		return exists, authn.AccountStatusSuspended, nil
	case identity.AccountStatusDeleting:
		return exists, authn.AccountStatusDeleting, nil
	default:
		return exists, authn.AccountStatusUnknown, nil
	}
}

// rowAudience adapts the posts Audience to engagement.Deps.Audience. A nil Audience (a posts service that is not the
// concrete one) must stay a nil interface, not a typed nil, so the lists skip the protected decision.
func rowAudience(a *posts.Audience) engagement.RowAudience {
	if a == nil {
		return nil
	}
	return a
}
