// Package config loads process configuration from environment variables. Cloud Run injects PORT and
// any Secret Manager-backed env vars; the Firebase/Firestore emulators are honored automatically by
// their client libraries via FIRESTORE_EMULATOR_HOST / FIREBASE_AUTH_EMULATOR_HOST / PUBSUB_EMULATOR_HOST,
// so this package does not special-case them beyond choosing sane local defaults.
//
// Loading is a single, cheap pass over os.Getenv — safe to call before ListenAndServe (cold start budget: nothing heavy in main before the server starts).
package config

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// MaxCacheTTL is the upper bound for CACHE_TTL: the account-deletion start gate is 120 s, so
// instance caches must expire well inside it.
const MaxCacheTTL = 60 * time.Second

// MinTimelineSettleWindow is the lower bound (and default) for TIMELINE_SETTLE_WINDOW: 3 x the 5 s CreatePost
// transaction deadline.
const MinTimelineSettleWindow = 15 * time.Second

// MaxTimelineTokenTTL is the upper bound for TIMELINE_TOKEN_TTL (90 days, follow-up): a typo must not make
// timeline tokens effectively immortal.
const MaxTimelineTokenTTL = 2160 * time.Hour

// Config is the full process configuration. Constructed once in main via Load/MustLoad.
type Config struct {
	BillingSandbox BillingSandboxConfig
	BillingWebhook BillingWebhookConfig
	// BillingDevPlusUIDs (BILLING_DEV_PLUS_UIDS) are Firebase uids treated as verified Plus without RevenueCat. Empty
	// unless ENV is dev or local; Load refuses it anywhere else.
	BillingDevPlusUIDs []string
	// Port is the HTTP listen port. Cloud Run sets PORT explicitly in dev/prod; defaults to 8081 in local
	// dev (M10) so it never collides with the Firestore emulator's fixed port 8080 (firebase.json).
	Port string
	// ProjectID is the GCP/Firebase project. Required; also used as the Firestore/Auth project.
	ProjectID string
	// Env is one of local|dev|prod. Only used for defaults and log fields, never for branching business logic.
	Env string

	Degraded DegradedMode
	AppCheck AppCheckMode

	// CursorHMACKey signs opaque pagination cursors so clients cannot craft unbounded scans.
	// Sourced from a Secret Manager-backed env var in dev/prod; read once here at process start.
	CursorHMACKey []byte

	RateLimit RateLimitConfig
	Quota     QuotaConfig
	// Scheduled holds the SCHEDULED_* limits of scheduled posts (Sweep).
	Scheduled ScheduledConfig
	// Suggestions holds the SUGGESTIONS_* limits and the SUGGESTED_USER_IDS curated list of ListSuggestedUsers.
	Suggestions SuggestionsConfig
	// Messaging holds the MESSAGES_* and CACHE_MESSAGING_* values of direct messages that are neither a rate limit nor a daily
	// quota. The send and read buckets and the daily send cap live in RateLimit; the new-conversation quota in Quota.
	Messaging MessagingConfig
	// ClientFloors holds CLIENT_FLOOR_ANDROID, CLIENT_FLOOR_WEB and CLIENT_FLOOR_IOS (0..1000, default 0 = no floor): the
	// app version floor for messaging (client_floor.go).
	ClientFloors ClientFloorsConfig
	// Lists holds LISTS_MAX_PER_USER, LIST_MAX_MEMBERS, HOME_TABS_MAX_PINNED and CACHE_LISTS_ENTRIES. The list buckets
	// live in RateLimit.
	Lists ListsConfig
	// Communities holds COMMUNITY_CREATORS, the community caps and the cache sizes. The community buckets and daily caps
	// live in RateLimit.
	Communities CommunitiesConfig
	// Beacons holds BEACONS_MAX_OPEN_PER_USER, BEACONS_MAX_PENDING_REQUESTS and BEACONS_MAX_OPEN_SPOTS. The beacon buckets
	// and the daily create cap live in RateLimit.
	Beacons BeaconsConfig
	// Location holds LOCATION_CONSENT_CHANGES_PER_DAY, LOCATION_AREA_CHANGES_PER_DAY, LOCATION_CONSENT_MIN_COPY_VERSION and
	// LOCATION_NEARBY_K_MIN. The
	// location buckets live in RateLimit.
	Location LocationConfig
	// Search holds the cache sizes and trend-refresh values of search and trends. The search buckets and the SearchPeople daily cap
	// live in RateLimit.
	Search SearchConfig
	// Composer holds the poll and GIF limits of the composer extras. The VotePoll bucket
	// lives in RateLimit.
	Composer ComposerConfig
	// Privacy holds PROTECTED_AUTHORS_MAX and PROTECTED_SET_MAX_STALE for private accounts.
	Privacy PrivacyConfig

	// HandleChangeCooldown is the minimum time between successful ChangeHandle calls.
	HandleChangeCooldown time.Duration

	// ShutdownTimeout bounds graceful shutdown; Cloud Run gives the process 10s after SIGTERM.
	ShutdownTimeout time.Duration

	// CacheTTL is the default instance-cache TTL for hot documents (e.g. users/{uid}).
	CacheTTL time.Duration

	// CachePostsEntries and CacheAuthorRecentEntries size the posts module's two instance caches:
	// post docs by id (CACHE_POSTS_ENTRIES, default 40,000) and per-author newest root posts
	// (CACHE_AUTHOR_RECENT_ENTRIES, default 2,000). Both must be > 0. Worst-case memory: entries x ~2.5 KiB for posts
	// (about 100 MiB at 40,000) and entries x 20 shared pointers for author-recent (under 1 MiB).
	//
	// Instance cache budget on a 1 GiB Cloud Run instance (the screening budget is in internal/media/gifscreen.go).
	// The ceiling for all instance caches is about 300 MiB. At the defaults, a typical instance holds about 160 MiB:
	// posts about 100 MiB, identity profiles about 18 MiB (30,000 x ~0.6 KiB) plus the other identity LRUs, graph snapshots
	// about 24 MiB (8,000 x ~3 KiB typical), graph edges about 1.6 MiB, and suggestions about 24 MiB at 10 hydrated per viewer.
	// Two entry bounds do not bound memory. Graph snapshots can reach about 566 KB each, so 8,000 of them could in theory
	// reach about 4.5 GB; the count holds only for typical accounts. Suggestions at HydrateMax 50 reach about 120 MiB at
	// 4,000 viewers. Watch the instance memory metric before raising either bound.
	CachePostsEntries        int
	CacheAuthorRecentEntries int

	// TimelineTokenTTL is how long timeline since/page/gap tokens stay valid, env
	// TIMELINE_TOKEN_TTL, default 720h (30 days). The client persists since and gap tokens across days. It must
	// be between 24h (the graph-token TTL) and MaxTimelineTokenTTL (90 days); a shorter value would turn every morning refresh into a cold open.
	TimelineTokenTTL time.Duration
	// TimelineSettleWindow is the since-watermark settle window, env TIMELINE_SETTLE_WINDOW,
	// default and minimum MinTimelineSettleWindow: a post whose transaction started before the watermark has
	// committed or timed out (3 x the 5 s transaction deadline), so a `since` refresh cannot skip it.
	TimelineSettleWindow  time.Duration
	TimelineMaxChunkReads int

	// InternalOIDCAudience/InternalOIDCAllowedEmails configure /internal/* OIDC verification.
	// Empty only in local dev (no real Pub/Sub push subscriptions exist yet); Load fails closed (M8)
	// if either is unset outside ENV=local, since an unauthenticated /internal/* in dev/prod would accept
	// forged Pub/Sub push/Scheduler calls.
	InternalOIDCAudience      string
	InternalOIDCAllowedEmails []string

	// CORSAllowedOrigins enables browser CORS on the Connect handlers for exactly these origins (M10).
	// Empty means CORS is off — the default outside local, since prod/dev web traffic goes through
	// Firebase Hosting's same-origin `/api/**` rewrite (firebase.json) and never needs a cross-origin
	// request in the first place. Defaulted to common localhost dev origins when Env == "local"; always
	// extended with CORS_ALLOWED_ORIGINS if set (comma-separated), for the rare case dev/prod web needs to
	// call the Cloud Run URL directly instead of through Hosting.
	CORSAllowedOrigins []string

	// TrustedProxyHops, left at the default (<=1), lets ratelimit.ResolveClientIP auto-detect the Firebase
	// Hosting -> Cloud Run path (M2, 2026-09-27 security audit): it recognizes
	// when the rightmost X-Forwarded-For entry is a Google-operated egress address rather than the real
	// client, and if so counts one hop further left. Set above 1 only as an explicit operator override for
	// a topology that heuristic does not fit — it then skips detection and always counts that many entries
	// in from the right, the pre-M2 behavior. Every request logs xff_hops/via_hosting (never the IPs
	// themselves) on the one per-request INFO line (pkg/platform/mw.Logging) so this can be measured from
	// real dev traffic instead of guessed.
	TrustedProxyHops int

	// FeatureGraph is the server feature flag gating every GraphService RPC. Loaded from
	// FEATURE_GRAPH / FEATURE_GRAPH_ALLOWLIST / FEATURE_GRAPH_PERCENT (pkg/platform/flags).
	FeatureGraph flags.Spec

	// FeaturePosts is the server feature flag gating PostService and TimelineService. Loaded from
	// FEATURE_POSTS / FEATURE_POSTS_ALLOWLIST / FEATURE_POSTS_PERCENT (pkg/platform/flags), default off in prod
	// and on in dev and local, like FeatureGraph.
	FeaturePosts flags.Spec

	// FeatureAccountLifecycle is the server flag (wire name `account_lifecycle`) gating RequestAccountExport and
	// GetAccountExport. DeleteAccount is never behind it. FEATURE_ACCOUNT_LIFECYCLE[_ALLOWLIST|_PERCENT], default
	// off in every environment.
	FeatureAccountLifecycle flags.Spec

	// FeatureReports is the server flag (wire name `reports`) gating ModerationService.ReportContent.
	// FEATURE_REPORTS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureReports flags.Spec
	// FeatureReportIntegrity is the server flag (wire name `report_integrity`) gating Phase 2 anti-brigading:
	// reporter reliability weights, short-window velocity limits, cluster summaries, and content lockdown mode.
	// FEATURE_REPORT_INTEGRITY[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureReportIntegrity flags.Spec
	// FeatureAccountRisk is the server flag (wire name `account_risk`) gating Phase 3 verification tiers,
	// heuristic risk scoring, device/risk-cluster rate limiting, and high-risk account flagging.
	// FEATURE_ACCOUNT_RISK[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureAccountRisk flags.Spec
	// FeatureContentChallenges is the server flag (wire name `content_challenges`) gating Phase 4
	// classification challenges and the user-visible open moderation log per post.
	// FEATURE_CONTENT_CHALLENGES[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureContentChallenges flags.Spec
	// FeatureEthicalEngagement is the server flag (wire name `ethical_engagement`) gating Phase 5
	// opt-in calm digests, useful-action streaks with grace day/repair, and recurring community beacons.
	// FEATURE_ETHICAL_ENGAGEMENT[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureEthicalEngagement flags.Spec
	// FeatureEngagement is the server flag (wire name `engagement`) gating EngagementService, the
	// quote path of CreatePost and viewer-flag hydration. FEATURE_ENGAGEMENT[_ALLOWLIST|_PERCENT], default off.
	FeatureEngagement flags.Spec
	// FeatureQuotes is the quote-creation flag (wire name `quotes`) gating only the
	// quote_of_post_id path of CreatePost, in addition to FEATURE_ENGAGEMENT. FEATURE_QUOTES[_ALLOWLIST|_PERCENT],
	// default off in every environment. Existing quote posts keep displaying regardless.
	FeatureQuotes flags.Spec
	// FeatureContentDisclosure is the flag (wire name `content_disclosure`) gating only SETTING
	// paid_partnership / made_with_ai on CreatePost (either true while off is FEATURE_DISABLED). Existing labels keep
	// rendering. FEATURE_CONTENT_DISCLOSURE[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureContentDisclosure flags.Spec
	// FeatureContentLabels is the flag (wire name `content_labels`) gating SETTING ContentLabel on CreatePost and
	// SchedulePost. Existing labels keep rendering when off. FEATURE_CONTENT_LABELS[_ALLOWLIST|_PERCENT], default off.
	FeatureContentLabels flags.Spec
	// FeatureFeedExplainer is the flag (wire name `feed_explainer`) gating PostView.feed_reason on timeline and explore
	// feeds. FEATURE_FEED_EXPLAINER[_ALLOWLIST|_PERCENT], default off.
	FeatureFeedExplainer flags.Spec
	// FeatureTransparentReplies is the flag (wire name `transparent_replies`) gating SetReplyHidden, PostView.hidden_by_author,
	// and Profile.limits_replies / default_reply_policy. FEATURE_TRANSPARENT_REPLIES[_ALLOWLIST|_PERCENT], default off.
	FeatureTransparentReplies flags.Spec
	// FeatureReplyAudience is the flag (wire name `reply_audience`) gating only SETTING a reply_policy
	// on CreatePost (a non-default value while off is FEATURE_DISABLED). ENFORCEMENT of an already-stored policy is
	// never flag-gated, so turning it off cannot reopen a restricted conversation. FEATURE_REPLY_AUDIENCE[_ALLOWLIST|
	// _PERCENT], default off in every environment.
	FeatureReplyAudience flags.Spec
	// FeatureScheduledPosts is the flag (wire name `scheduled_posts`) gating SchedulePost,
	// ListScheduledPosts and CancelScheduledPost (FEATURE_DISABLED feature=scheduled_posts while off) and the publish
	// sweep (a no-op while off). FEATURE_SCHEDULED_POSTS[_ALLOWLIST|_PERCENT], default off in every environment. It
	// leaves off only after 100% of traffic is on a revision that stores it.
	FeatureScheduledPosts flags.Spec
	// FeatureBookmarks is the flag (wire name `bookmarks`) gating AddBookmark (on for the caller),
	// ListBookmarks and RemoveBookmark (only not globally off, so a caller dropped from the allowlist can still list and
	// remove what they saved). FEATURE_DISABLED feature=bookmarks otherwise. FEATURE_BOOKMARKS[_ALLOWLIST|_PERCENT],
	// default off in every environment; it also needs FEATURE_POSTS, not FEATURE_ENGAGEMENT.
	FeatureBookmarks flags.Spec
	// FeatureMessaging is the flag (wire name `messaging`) gating MessagingService. SendMessage and
	// AcceptMessageRequest need it on for the caller; ListConversations, ListMessages, MarkConversationRead and
	// DeleteConversation only need it not globally off, so a caller dropped from the allowlist can still read and clean
	// up. FEATURE_DISABLED feature=messaging otherwise. FEATURE_MESSAGING[_ALLOWLIST|_PERCENT], default off in every
	// environment (dev stays on an allowlist, no prod raise).
	FeatureMessaging flags.Spec
	// FeatureLists is the flag (wire name `lists`) gating every ListService RPC, GetListTimeline and the LIST entries of
	// SetHomeTabs and GetMe.home_tabs. FEATURE_LISTS[_ALLOWLIST|_PERCENT], default off in every environment (dev stays on an allowlist,
	// no prod raise). It also needs FEATURE_POSTS, like Home.
	FeatureLists flags.Spec
	// FeatureCommunities is the flag (wire name `communities`) gating every CommunityService RPC, GetCommunityTimeline,
	// CreatePost.community_id and the COMMUNITY entries of SetHomeTabs and GetMe.home_tabs. FEATURE_COMMUNITIES[_ALLOWLIST|_PERCENT],
	// default off in every environment (dev stays on an allowlist, no prod raise). CreateCommunity also needs the caller in
	// Communities.Creators (COMMUNITY_CREATORS).
	FeatureCommunities flags.Spec
	// FeatureBeacons is the flag (wire name `beacons`) gating every BeaconService RPC (docs/beacons-plan.md). CreateBeacon,
	// UpdateBeacon, RequestToJoin and RespondToJoinRequest need it on for the caller; the reads, WithdrawJoinRequest,
	// LeaveBeacon, RemoveParticipant and CancelBeacon only need it not globally off, so a caller dropped from the allowlist
	// can still read, leave and cancel. A community-audience beacon also needs FEATURE_COMMUNITIES on for the caller.
	// FEATURE_BEACONS[_ALLOWLIST|_PERCENT], default off when unset in every environment; dev sets it on (ADR-0034 §4), no
	// prod raise yet.
	FeatureBeacons flags.Spec
	// FeatureCommunityMemberSearch is the flag (wire name `community_member_search`) gating CommunityService
	// SearchCommunityMembers (F36), checked after FEATURE_COMMUNITIES. FEATURE_COMMUNITY_MEMBER_SEARCH[_ALLOWLIST|_PERCENT],
	// default off in every environment; it never ramps ahead of FEATURE_COMMUNITIES.
	FeatureCommunityMemberSearch flags.Spec
	// FeaturePostBeaconEmbed is the flag (wire name `post_beacon_embed`) gating CreatePostRequest.beacon_id (a plan shared on a
	// root post) and, while globally off, stripping Post.beacon from every response. On for the caller on top of FEATURE_BEACONS
	// on for the caller. FEATURE_POST_BEACON_EMBED[_ALLOWLIST|_PERCENT], default off in every environment.
	FeaturePostBeaconEmbed flags.Spec
	// FeatureChatSharedPlans is the flag (wire name `chat_shared_plans`) gating BeaconService.ListSharedBeacons, the "plans
	// you share" strip of a chat. On for the caller on top of FEATURE_BEACONS not globally off.
	// FEATURE_CHAT_SHARED_PLANS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureChatSharedPlans flags.Spec
	// FeatureDMPostShare is the flag (wire name `dm_post_share`) gating SendMessageRequest.shared_post_id (a post sent in a
	// direct message): on for the caller, on top of FEATURE_MESSAGING. While it is globally off every Message.shared_post
	// card is the unavailable form. FEATURE_DM_POST_SHARE[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDMPostShare flags.Spec
	// FeatureDMShareCheck is the flag (wire name `dm_share_check`) gating MessagingService.CheckPostShare (the server's
	// share check for an encrypted post share): on for the caller, on top of FEATURE_MESSAGING; FEATURE_POSTS and
	// FEATURE_DM_POST_SHARE are checked after it. FEATURE_DM_SHARE_CHECK[_ALLOWLIST|_PERCENT], default off in every
	// environment.
	FeatureDMShareCheck flags.Spec
	// FeatureShareCount is the flag (wire name `share_count`) gating EngagementService.RecordPostShare (on for the caller);
	// a direct-message share is recorded for Post.share_count while it is not globally off. Clients show the count only
	// when it is on for the viewer. FEATURE_SHARE_COUNT[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureShareCount flags.Spec
	// FeatureHandleSuggestions is the flag (wire name `handle_suggestions`) gating free handle suggestions offered when a chosen handle is taken (sign-up and Change handle): on for the caller.
	// FEATURE_HANDLE_SUGGESTIONS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureHandleSuggestions flags.Spec
	// FeatureListFollows is the flag (wire name `list_follows`) gating following a public List, its follower count and the Discover lists page: on for the caller.
	// FEATURE_LIST_FOLLOWS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureListFollows flags.Spec
	// FeatureListSuggestions is the flag (wire name `list_suggestions`) gating suggested members on a List the caller owns: on for the caller.
	// FEATURE_LIST_SUGGESTIONS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureListSuggestions flags.Spec
	// FeatureBookmarkHistory is the flag (wire name `bookmark_history`) gating the History tab beside Bookmarks (posts the caller recently opened): on for the caller.
	// FEATURE_BOOKMARK_HISTORY[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureBookmarkHistory flags.Spec
	// FeatureArticleImages is the flag (wire name `article_images`) gating image blocks inside an article body: on for the caller.
	// FEATURE_ARTICLE_IMAGES[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureArticleImages flags.Spec
	// FeatureExportZip is the flag (wire name `export_zip`) gating a data export delivered as one ZIP archive: on for the caller.
	// FEATURE_EXPORT_ZIP[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureExportZip flags.Spec
	// FeatureMessageSearch is the flag (wire name `message_search`) gating searching the caller's own direct messages: on for the caller.
	// FEATURE_MESSAGE_SEARCH[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureMessageSearch flags.Spec
	// FeatureSearchLists is the flag (wire name `search_lists`) gating searching public lists and communities by name: on for the caller.
	// FEATURE_SEARCH_LISTS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureSearchLists flags.Spec
	// FeatureSearchFilters is the flag (wire name `search_filters`) gating the search "People you follow" filter on SearchPosts: on for the caller.
	// FEATURE_SEARCH_FILTERS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureSearchFilters flags.Spec
	// FeatureLocation is the flag (wire name `location`) gating the caller's chosen area (LocationService, location
	// design 2026-11-15): SetArea on for the caller, ListAreas not globally off; GetLocationSettings and ClearArea work in
	// every flag mode so a user can always see and withdraw. FEATURE_LOCATION[_ALLOWLIST|_PERCENT], default off in every
	// environment.
	FeatureLocation flags.Spec
	// FeatureDMSuggestions is the flag (wire name `dm_suggestions`) gating message recipient suggestions on the new-message screen: on for the caller.
	// FEATURE_DM_SUGGESTIONS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDMSuggestions flags.Spec
	// FeatureE2EEDM is the flag (wire name `e2ee_dm`) gating the key directory (`KeyService`) and, in later work,
	// end-to-end-encrypted direct messages: on for the caller. FEATURE_E2EE_DM[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureE2EEDM flags.Spec
	// FeatureE2EERequired is the flag (wire name `e2ee_required`, E2EE Plan 6 §1.1) that refuses every plaintext
	// SendMessage (ENCRYPTION_REQUIRED) when it is effective for the sender or the recipient, into a conversation that is
	// not encrypted yet included. Effective = this flag && messaging (apiserver.coupleE2EE), and NOT gated by e2ee_dm: it
	// fails closed, so with e2ee_dm off or narrowed a required user can exchange nothing (plaintext refused, mls_init
	// refused) instead of getting plaintext back; startup logs a WARN for that state. Switching THIS flag off is the one
	// lever that reopens plaintext; nothing stored changes. FEATURE_E2EE_REQUIRED[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureE2EERequired flags.Spec
	// FeatureE2EEClaim is the flag (wire name `claim_live`, E2EE Plan 6 §4.7, owner Q-8) that tells the app the public
	// claim "We cannot read your messages." is live; the owner turns the headline on and off without a release. No RPC
	// reads it: it only appears in GetMe.enabled_features. Effective = this flag && effective e2ee_required &&
	// device_sign_out (apiserver.coupleE2EE), so it is never reported where plaintext is still accepted or a removed
	// device does not sign the others out; switching either parent off withdraws it on the server at once (a client sees
	// that at its next GetMe), and startup WARNs when it reaches users a parent does not cover.
	// FEATURE_E2EE_CLAIM[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureE2EEClaim flags.Spec
	// FeatureDeviceSignOut is the flag (wire name `device_sign_out`) of the session cut (security audit H2): on for the
	// remover, a RemoveKeyDevice with reason REMOTE and a recent sign-in ends the account's other sessions; the cut check
	// on every RPC (authn.SessionCutInterceptor) enforces a stored cut unless the flag is globally off, which is the
	// emergency lever. FEATURE_DEVICE_SIGN_OUT[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDeviceSignOut flags.Spec
	// FeatureSignInMethods is the flag (wire name `sign_in_methods`) gating ListSignInMethods, ConfirmSignInMethods,
	// RemoveSignInMethod, and GetMe.sign_in_methods_need_review. FEATURE_SIGN_IN_METHODS[_ALLOWLIST|_PERCENT], default
	// off in every environment.
	FeatureSignInMethods flags.Spec
	// FeatureSignInQuarantine is the flag (wire name `sign_in_quarantine`) gating identity.SignInMethodInterceptor
	// (quarantine of unconfirmed sign-in methods after a session cut) and the keys REMOTE-removal unconfirmed-caller
	// refusal. FEATURE_SIGN_IN_QUARANTINE[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureSignInQuarantine flags.Spec
	// SignInQuarantineMode is SIGN_IN_QUARANTINE_MODE (default "monitor"): "monitor" logs WARN and passes, "enforce"
	// logs WARN and refuses with FAILED_PRECONDITION + ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED. Invalid values fail startup.
	SignInQuarantineMode SignInQuarantineMode
	// AuthRevocationCheck is AUTH_REVOCATION_CHECK (default "sensitive", or "all"); see the type. Invalid values fail startup.
	AuthRevocationCheck AuthRevocationCheck
	// FeaturePostViews is the flag (wire name `post_views`) gating F1 post view counts: EngagementService.RecordImpressions
	// on for the caller, and Post.view_count on every read while it is not globally off (globally off is the kill switch:
	// no count on any surface, the author's own included). FEATURE_POST_VIEWS[_ALLOWLIST|_PERCENT], default off in every
	// environment.
	FeaturePostViews flags.Spec
	// FeatureCreatorInsights is the flag (wire name `creator_insights`) gating F2 Creator Studio insights:
	// IdentityService.GetCreatorInsights on for the caller, and the users/{uid}/dailyStats writes while it is not globally
	// off (globally off, no writer stages a stats increment). FEATURE_CREATOR_INSIGHTS[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureCreatorInsights flags.Spec
	// CreatorInsightsStatsSince is CREATOR_INSIGHTS_STATS_SINCE (default empty = not configured): the IST day key
	// (yyyymmdd) from which users/{uid}/dailyStats is complete in this project, that is the day FEATURE_CREATOR_INSIGHTS
	// left off, or last left off again after being globally off. GetCreatorInsights answers no % change while the
	// previous window starts before it, so a partial baseline never reads as growth. Set it when the flag leaves off.
	CreatorInsightsStatsSince string
	// PostViewsPublicThreshold is POST_VIEWS_PUBLIC_THRESHOLD (default 1000, at least 1): the rolled-up view count a post
	// needs before anyone but its author sees Post.view_count (owner decision 2026-11-14, the hybrid rule). A protected
	// author's count is never shown to anyone else, whatever the count.
	PostViewsPublicThreshold int64
	// HotCounterThreshold is HOT_COUNTER_THRESHOLD (default 0 = off, at least 0): the likeCount, repostCount or shareCount
	// at which a post's writes of that counter go to its sharded counter (posts/{id}/viewShards, folded into the plain
	// field by the rollup on every tick) instead of a plain Increment on the post doc (hot counters design 2026-11-14).
	// Not a feature flag: no RPC changes, every count stays exact; a hot post's count lags by at most one rollup window
	// plus one tick. Raise it only when engagement_txn_contention shows hot posts.
	HotCounterThreshold int64
	// HotSocialCounterThreshold is HOT_SOCIAL_COUNTER_THRESHOLD (default 0 = off, at least 0): the number of followers of an
	// account or list, or members of a community, at which a follow, join, unfollow or leave no longer writes the count on
	// that one document but in the pending documents a cron tick folds back (pkg/platform/hotcount): every 5 minutes in prod, hourly
	// in dev. Counts stay exact; a hot one lags by up to a tick. Turning it off again is safe: the fold goes on until nothing is pending.
	HotSocialCounterThreshold int64
	// FeatureBeaconQuickJoin is the flag (wire name `beacon_quick_join`) gating the follow-gated empty note of
	// BeaconService.RequestToJoin: with it on for the caller, an empty note is accepted only when the organiser follows the
	// caller (else FAILED_PRECONDITION "note_required"), and ViewerState.quick_join_allowed is computed by GetBeacon and the
	// beacon lists. On for the caller on top of FEATURE_BEACONS on for the caller.
	// FEATURE_BEACON_QUICK_JOIN[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureBeaconQuickJoin flags.Spec
	// FeatureReadReceipts is the flag (wire name `read_receipts`) gating read receipts (F3): UpdateProfile.read_receipts=true,
	// the receipt stamp of MarkConversationRead and Conversation.peer_read_at of ListMessages need it on for the caller (peer_read_at
	// also for the peer); Profile.read_receipts is shown unless it is globally off. Needs `messaging` for any effect.
	// FEATURE_READ_RECEIPTS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureReadReceipts flags.Spec
	// FeatureDMPolicy is the flag (wire name `dm_policy`) gating the "Who can message me" setting (F9): setting
	// UpdateProfile.dm_policy to FOLLOWING_ONLY needs it on for the caller, Profile.dm_policy is shown unless it is globally
	// off, and SendMessage applies a recipient's FOLLOWING_ONLY only when it is on for that recipient. Needs `messaging` for
	// any effect. FEATURE_DM_POLICY[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDMPolicy flags.Spec
	// FeatureProfileExtras is the flag (wire name `profile_extras`) gating the UpdateProfile location, website and
	// pin fields. FEATURE_PROFILE_EXTRAS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureProfileExtras flags.Spec
	// FeatureProfileTabs is the flag (wire name `profile_tabs`) gating GetUserTimeline tab MEDIA and REPOSTS
	// (Posts and Replies stay ungated). FEATURE_PROFILE_TABS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureProfileTabs flags.Spec
	// FeatureLikesList is the flag (wire name `likes_list`) gating EngagementService.ListLikedPosts (on for the
	// caller; it also needs FEATURE_POSTS, not FEATURE_ENGAGEMENT). FEATURE_LIKES_LIST[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureLikesList flags.Spec
	// FeatureFollowSuggestions is the flag (wire name `follow_suggestions`) gating GraphService.ListSuggestedUsers
	// (on for the caller; it also needs FEATURE_GRAPH). FEATURE_FOLLOW_SUGGESTIONS[_ALLOWLIST|_PERCENT], default off in every
	// environment.
	FeatureFollowSuggestions flags.Spec
	// FeaturePrivateAccounts is the flag (wire name `private_accounts`) gating UpdateProfile(is_private=true)
	// for the caller, plus ListFollowRequests / RespondToFollowRequest in later tickets. Enforcement of an existing
	// protection is never behind it: only mode off stops new protections, and is_private=false is always accepted.
	// FEATURE_PRIVATE_ACCOUNTS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeaturePrivateAccounts flags.Spec
	// FeatureSearch is the flag (wire name `search`) gating SearchPeople and SearchPosts per caller
	// (FEATURE_DISABLED feature=search, rejected before any lookup). FEATURE_SEARCH[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureSearch flags.Spec
	// FeatureTrends is the flag (wire name `trends`) gating GetTrends per caller and the trends refresh step
	// (which honours only a globally-off flag). FEATURE_TRENDS[_ALLOWLIST|_PERCENT], default off in every environment;
	// it never ramps ahead of FEATURE_SEARCH.
	FeatureTrends flags.Spec
	// FeatureRankings is the flag (wire name `rankings`) gating Regional Influencer Rankings (RankingService).
	// FEATURE_RANKINGS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureRankings flags.Spec
	// FeatureWebPreview is the flag (wire name `web_preview`) gating server-rendered public web previews and
	// Open Graph cards for shared plans, posts, videos, and rankings. FEATURE_WEB_PREVIEW[_ALLOWLIST|_PERCENT],
	// default off in every environment.
	FeatureWebPreview flags.Spec
	// PublicWebOrigin is the canonical web origin (no trailing slash) used in Open Graph og:url / og:image tags
	// on web preview pages (e.g. "https://dzeroth.com" in prod, "https://dzeroth-dev.web.app" in dev).
	PublicWebOrigin string
	// FeatureTrendingMedia is the flag (wire name `trending_media`) gating ExploreMedia, the global media feed of the
	// Trending page, per caller, after FEATURE_SEARCH. FEATURE_TRENDING_MEDIA[_ALLOWLIST|_PERCENT], default off in every
	// environment; it never ramps ahead of FEATURE_SEARCH.
	FeatureTrendingMedia flags.Spec
	// FeatureTrendingPosts is the flag (wire name `trending_posts`) gating ExplorePosts, the global newest-posts feed of the
	// Trending page, per caller, after FEATURE_SEARCH. FEATURE_TRENDING_POSTS[_ALLOWLIST|_PERCENT], default off in every
	// environment; it never ramps ahead of FEATURE_SEARCH.
	FeatureTrendingPosts flags.Spec
	// FeatureExploreFeed is the flag (wire name `explore_feed`) gating ExploreFeed and MarkNotInterested, the personalised
	// Explore grid feed, per caller, after FEATURE_SEARCH. FEATURE_EXPLORE_FEED[_ALLOWLIST|_PERCENT], default off in every
	// environment; it never ramps ahead of FEATURE_SEARCH.
	FeatureExploreFeed flags.Spec
	// FeatureGroups is the flag (wire name `groups`) gating plaintext group chats (the MessagingService group RPCs), checked
	// after FEATURE_MESSAGING. FEATURE_GROUPS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureGroups flags.Spec
	// FeatureGroupsReset is the flag (wire name `groups_reset`) gating ResetGroupEncryption alone: an admin starting an
	// encrypted group's encryption again. Checked after FEATURE_GROUPS (and coupled to it). FEATURE_GROUPS_RESET[_ALLOWLIST|
	// _PERCENT], default off in every environment: turn it on only once every app build in use follows a new generation.
	FeatureGroupsReset flags.Spec
	// FeatureGroupsOutbox is the flag (wire name `groups_outbox`) of the app's group outbox: an encrypted group's message is
	// stored on the device before it is sent. The server only tells the app (it gates no RPC). Coupled to FEATURE_GROUPS.
	// FEATURE_GROUPS_OUTBOX[_ALLOWLIST|_PERCENT]; default off.
	FeatureGroupsOutbox flags.Spec
	// FeatureDMReplies is the flag (wire name `dm_replies`) of replies in encrypted one-to-one chats: whether the app offers
	// to start one. The reply is inside the ciphertext, so the server only tells the app (it gates no RPC), and an app shows
	// a received reply whatever the flag says. Coupled to FEATURE_MESSAGING. FEATURE_DM_REPLIES[_ALLOWLIST|_PERCENT];
	// default off.
	FeatureDMReplies flags.Spec
	// FeatureKeyPrune is the flag (wire name `key_prune`) of the app's clean-up of its private key packages: on for a user,
	// ListMyKeyPackages serves and the app deletes the ones the directory has not listed for 45 days. Coupled to
	// FEATURE_E2EE_DM. FEATURE_KEY_PRUNE[_ALLOWLIST|_PERCENT]; default off.
	FeatureKeyPrune flags.Spec
	// FeatureInboxOrganize is the flag (wire name `inbox_organize`) of pinned, archived and muted chats: on for a user,
	// UpdateChatSettings works for them and their lists carry ChatSettings. Effective only with FEATURE_MESSAGING.
	// FEATURE_INBOX_ORGANIZE[_ALLOWLIST|_PERCENT]; default off.
	FeatureInboxOrganize flags.Spec
	// FeatureAndroidPushPreview is the flag (wire name `android_push_preview`) of the app's "Show message text" setting for
	// Android notifications: the app decrypts the message on the phone, no server path reads it. Effective only with
	// FEATURE_MESSAGING. FEATURE_ANDROID_PUSH_PREVIEW[_ALLOWLIST|_PERCENT]; default off.
	FeatureAndroidPushPreview flags.Spec
	// FeatureChatVoice is the flag (wire name `chat_voice`) of voice messages in encrypted chats: the app offers the
	// microphone, no server path reads it. Effective only with FEATURE_MESSAGING and FEATURE_CHAT_MEDIA.
	// FEATURE_CHAT_VOICE[_ALLOWLIST|_PERCENT]; default off.
	FeatureChatVoice flags.Spec
	// FeatureChatFiles is the flag (wire name `chat_files`) of files in encrypted chats: the app offers them and
	// CreateChatMediaUpload signs objects of more than one part. Effective only with FEATURE_MESSAGING and
	// FEATURE_CHAT_MEDIA. FEATURE_CHAT_FILES[_ALLOWLIST|_PERCENT]; default off.
	FeatureChatFiles flags.Spec
	// FeatureChatVideo is the flag (wire name `chat_video`) of videos in encrypted chats: the app offers them and
	// CreateChatMediaUpload signs objects of up to 96 parts. Effective only with FEATURE_MESSAGING and
	// FEATURE_CHAT_MEDIA. FEATURE_CHAT_VIDEO[_ALLOWLIST|_PERCENT]; default off.
	FeatureChatVideo flags.Spec
	// FeatureLocalVoiceTranscribe is the flag (wire name `local_voice_transcribe`) of turning voice messages into text on
	// the device. The server sees neither sound nor text. Effective only with FEATURE_MESSAGING.
	// FEATURE_LOCAL_VOICE_TRANSCRIBE[_ALLOWLIST|_PERCENT]; default off.
	FeatureLocalVoiceTranscribe flags.Spec
	// FeatureLocalVideoCaptions is the flag (wire name `local_video_captions`) of making video captions on the device
	// instead of with MediaService.TranscribeVideoAudio. FEATURE_LOCAL_VIDEO_CAPTIONS[_ALLOWLIST|_PERCENT]; default off.
	FeatureLocalVideoCaptions flags.Spec
	// FeatureLocalDictation is the flag (wire name `local_dictation`) of speaking instead of typing, recognised on the
	// device. FEATURE_LOCAL_DICTATION[_ALLOWLIST|_PERCENT]; default off.
	FeatureLocalDictation flags.Spec
	// FeatureLocalTranslation is the flag (wire name `local_translation`) of translating what was written down, on the
	// device with Google ML Kit. The server sees none of it. FEATURE_LOCAL_TRANSLATION[_ALLOWLIST|_PERCENT]; default off.
	FeatureLocalTranslation flags.Spec
	// FeatureMessageForward is the flag (wire name `message_forward`) of forwarding in encrypted chats: the app offers
	// it. The server sees only new messages. FEATURE_MESSAGE_FORWARD[_ALLOWLIST|_PERCENT]; default off.
	FeatureMessageForward flags.Spec
	// FeatureMessagePin is the flag (wire name `message_pin`) of pinning messages in encrypted chats: the app offers
	// it. The server sees only control messages. FEATURE_MESSAGE_PIN[_ALLOWLIST|_PERCENT]; default off.
	FeatureMessagePin flags.Spec
	// FeatureTimerChoices is the flag (wire name `timer_choices`) of more disappearing-message timers in encrypted chats:
	// the app offers them. FEATURE_TIMER_CHOICES[_ALLOWLIST|_PERCENT]; default off.
	FeatureTimerChoices flags.Spec
	// FeatureGroupsLarge is the flag (wire name `groups_large`) of larger group chats: for whoever makes or grows one. It adds
	// nothing until they fit the hybrid cipher suite (messaging.MaxLargeGroupMembers). FEATURE_GROUPS_LARGE[_ALLOWLIST|_PERCENT];
	// default off.
	FeatureGroupsLarge flags.Spec
	// FeatureHistoryTransfer is the flag (wire name `history_transfer`) of message archives between the devices of one person
	// (CreateArchiveUpload, OfferArchive, ListArchives, GetArchiveDownload, DeleteArchive). It needs an outside security review
	// before it is on for people. FEATURE_HISTORY_TRANSFER[_ALLOWLIST|_PERCENT]; default off.
	FeatureHistoryTransfer flags.Spec
	// FeatureEncryptedBackup is the flag (wire name `encrypted_backup`) of encrypted backups of the messages of a device
	// (PutBackup, ListBackups and the archive files with backup = true). It needs an outside security review before it is on for
	// people. FEATURE_ENCRYPTED_BACKUP[_ALLOWLIST|_PERCENT]; default off.
	FeatureEncryptedBackup flags.Spec
	// FeatureChatMedia is the flag (wire name `chat_media`) gating encrypted chat images (CreateChatMediaUpload and
	// GetChatMediaDownload), checked after FEATURE_MESSAGING. FEATURE_CHAT_MEDIA[_ALLOWLIST|_PERCENT], default off in every
	// environment. Needs the chat-media bucket (CHAT_MEDIA_BUCKET) first.
	FeatureChatMedia flags.Spec
	// FeatureDeviceHold is the flag (wire name `device_hold`) of the new-device hold (audit P1-14): on for a user, a device
	// registered while the user already has a live one is held for 24 hours or until another device approves it
	// (ApproveKeyDevice). Off stops new holds only; a stored hold still runs out or is approved.
	// FEATURE_DEVICE_HOLD[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDeviceHold flags.Spec
	// FeatureKeysSignedWrites is the flag (wire name `keys_signed_writes`) of device-signed key writes (Keys audit K-2): on
	// for a user, UploadKeyPackages and a SIGN_OUT RemoveKeyDevice need a proof signed by one of the user's devices
	// (keys.DeviceProofHeader), so a stolen sign-in alone cannot fill a device's pool, replace its last-resort package or
	// delete it. Turn it on only for users whose app builds sign. FEATURE_KEYS_SIGNED_WRITES[_ALLOWLIST|_PERCENT], default
	// off in every environment.
	FeatureKeysSignedWrites flags.Spec
	// ChatMediaBucket is CHAT_MEDIA_BUCKET: the private bucket of encrypted chat images (30-day lifecycle). Default
	// `<project>-chat-media`, the name Terraform gives it.
	ChatMediaBucket string
	// FeatureFullStory is the flag (wire name `full_story`) gating Full Story: the StoryService RPCs, Post.story on every
	// post producer, the create-time scam-link check and Explore's misleading filter. FEATURE_FULL_STORY[_ALLOWLIST|_PERCENT],
	// default off in every environment; globally off is the kill switch (no pill, no link check).
	FeatureFullStory flags.Spec
	// FeatureStoryRewards is the flag (wire name `story_rewards`) of Full Story contributor recognition: who sees context
	// points, tiers, the impact card and milestone notifications, and whose opens count as people helped. It needs
	// FeatureFullStory. The points themselves are kept whenever notes are, so turning it on later shows the true history.
	// FEATURE_STORY_REWARDS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureStoryRewards flags.Spec
	// FeaturePlusSales is the flag (wire name `plus_sales`) deciding who may buy Dzeroth Plus. It needs the store
	// configuration as well (BILLING_PURCHASES_ENABLED), which stays the deployment's own switch. It only opens the checkout:
	// off takes nothing from anyone who already pays. FEATURE_PLUS_SALES[_ALLOWLIST|_PERCENT], default off everywhere.
	FeaturePlusSales flags.Spec
	// FeaturePublicIDs is the flag (wire name `public_ids`) for the opaque public user id ("u" + 26 base32 characters)
	// that replaces the Firebase uid on the wire. FEATURE_PUBLIC_IDS[_ALLOWLIST|_PERCENT], default off in every
	// environment. Not globally off (on or any rollout): identity mints an id for every account at signup and lazily on
	// its GetMe, and its PublicIDs lookups answer. On for the caller: GetMe/GetProfile carry Profile.public_id and
	// GetProfile serves the public_id target, and the edge interceptor (pkg/platform/publicid, wired innermost in
	// apiserver) translates every user_ref field of that caller's requests and responses (AuthorSnapshot.public_id
	// filled). Globally off: nothing is minted, read, translated or returned; the interceptor is the identity.
	FeaturePublicIDs flags.Spec
	// FeaturePolls is the flag (wire name `polls`) gating CREATING a poll per caller (CreatePost with `poll`,
	// FEATURE_DISABLED feature=polls, rejected before any lookup). VotePoll needs engagement on for the caller and polls NOT globally off.
	// It never ramps ahead of FEATURE_ENGAGEMENT and leaves off only once 100% of traffic is on a revision that stores
	// and enforces polls. FEATURE_POLLS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeaturePolls flags.Spec
	// FeatureDrafts is the client-only flag (wire name `drafts`): no RPC guard; it is registered
	// so GetMe.enabled_features reports it. FEATURE_DRAFTS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureDrafts flags.Spec
	// FeatureGif is the flag (wire name `gif`) gating CreateUpload with image/gif and CreatePost
	// with a GIF media doc. It never ramps ahead of FEATURE_MEDIA. FEATURE_GIF[_ALLOWLIST|_PERCENT], default off.
	FeatureGif flags.Spec

	// FeatureShells is the client-only UI flag (wire name `shells`) showing the
	// Creator Studio and Subscriptions pages and their drawer and rail entries. No RPC is gated by
	// it, it only reaches clients through GetMe.enabled_features. FEATURE_SHELLS[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureShells flags.Spec

	// FeatureCrashReporting is the client-only telemetry flag (wire name `crash_reporting`) gating the "Send crash reports"
	// switch and Firebase Crashlytics collection in the Android app. No RPC is gated by it, it only reaches clients through
	// GetMe.enabled_features; collection is flag x consent x Android. FEATURE_CRASH_REPORTING[_ALLOWLIST|_PERCENT], default off in
	// every environment.
	FeatureCrashReporting flags.Spec

	// FeatureAnalytics is the client-only telemetry flag (wire name `analytics`) gating the "Share usage statistics"
	// switch and Google Analytics for Firebase collection in the Android app. No RPC is gated by it, it only reaches clients through
	// GetMe.enabled_features; collection is flag x consent x Android. FEATURE_ANALYTICS[_ALLOWLIST|_PERCENT], default off in every
	// environment.
	FeatureAnalytics flags.Spec

	// FeatureRemovedIDs is the server flag (wire name `removed_ids`) gating the moderation removal log
	// read on since_token refreshes (TimelineService removed_ids). FEATURE_REMOVED_IDS[_ALLOWLIST|_PERCENT], default
	// off in every environment: off means no log reads and no suspension-reset cost.
	// The log is still WRITTEN on every hide/restore while this is off, so enabling it later needs no backfill.
	FeatureRemovedIDs flags.Spec
	// FeatureReplies is the server flag (wire name `replies`) gating the reply path of CreatePost and
	// GetThread. FEATURE_REPLIES[_ALLOWLIST|_PERCENT], default off in every environment. It is independent of
	// FEATURE_POSTS but needs it (the posts guard runs first).
	FeatureReplies flags.Spec

	// AccountDeleteReauthMaxAge is ACCOUNT_DELETE_REAUTH_MAX_AGE (default 5m, must be in (0, 10m]): how recent the
	// ID token's auth_time must be for DeleteAccount and RequestAccountExport (authn.RequireRecentSignIn).
	AccountDeleteReauthMaxAge time.Duration

	// StaffReauthMaxAge is MODERATION_STAFF_REAUTH_MAX_AGE (default 8h, must be in (0, 24h]): how recent a staff member's
	// sign-in must be for the moderation console's decisions (ResolveCase, EnforceAccount, ResolveAppeal). Accounts audit
	// P2-6: before it a stolen staff session could suspend accounts for as long as its refresh token lived.
	StaffReauthMaxAge time.Duration

	// FeatureProfileSnapshot is the server flag (wire name `profile_snapshot`) gating the
	// profile-snapshot-refresh job. FEATURE_PROFILE_SNAPSHOT[_ALLOWLIST|_PERCENT],
	// default off in every environment (UpdateProfile/ChangeHandle themselves are not gated).
	FeatureProfileSnapshot flags.Spec
	// FeatureVerifiedTicks is the server flag (wire name `verified_ticks`) gating the verified ticks on accounts: the
	// brand (gold) and paid-subscriber (teal) ticks the response interceptor fills (pkg/platform/ticks).
	// FEATURE_VERIFIED_TICKS[_ALLOWLIST|_PERCENT], default off in every environment; off clears both fields on every
	// response and reads nothing.
	FeatureVerifiedTicks flags.Spec

	// ExportBucket is EXPORT_BUCKET, the private account-export bucket. Default `<project>-exports`,
	// the name Terraform gives it.
	ExportBucket string
	// ExportURLTTL is EXPORT_URL_TTL (default 15m, in (0, 1h]): the lifetime of the signed GET URL minted per
	// GetAccountExport call.
	ExportURLTTL time.Duration
	// ExportRetention is EXPORT_RETENTION (default 168h = 7 d, in (0, 7d]): exports/{id}.expireAt = createdAt + this.
	// The bucket's age = 7 lifecycle rule is Terraform's; this value only drives the Firestore TTL field and the
	// NOT_FOUND-after-expiry rule, so it must not exceed what the bucket keeps.
	ExportRetention time.Duration
	// JobsTopic is JOBS_TOPIC, the shared Pub/Sub topic account deletion and export jobs self-chain on (default "jobs").
	JobsTopic string

	// FeatureNotifications is the server flag (wire name `notifications`) gating the
	// NotificationService RPCs, the event producers and the fan-out handler.
	// FEATURE_NOTIFICATIONS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureNotifications flags.Spec
	// FeatureNotificationPrefs is the flag (wire name `notification_prefs`) gating GetNotificationPrefs and
	// UpdateNotificationPrefs (both also need `notifications`) and the push preferences check in the fan-out (a recipient
	// outside the flag is pushed as before). FEATURE_NOTIFICATION_PREFS[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureNotificationPrefs flags.Spec
	// NotificationsTopic is NOTIFICATIONS_TOPIC, the Pub/Sub topic producers publish notification events on
	// (default "notifications-fanout", the topic the pubsub Terraform module already owns).
	NotificationsTopic string
	// NotificationsDelivery is NOTIFICATIONS_DELIVERY: "pubsub" (publish to NotificationsTopic; Pub/Sub pushes back to
	// /internal/pubsub/notifications-fanout) or "inline" (deliver in-process on a bounded goroutine, FCM replaced by
	// a log line; local dev and emulator tests only, where no push subscription exists). Default inline when
	// ENV=local, pubsub otherwise; inline is refused outside local (it would run after the response).
	NotificationsDelivery string

	// AuthEmulator is true iff FIREBASE_AUTH_EMULATOR_HOST is non-empty. Only then does the
	// verified-identity gate admit anonymous sign-ins (the e2e helpers mint them). Load refuses the variable
	// when ENV is dev or prod: the Admin SDK would then accept unsigned emulator tokens.
	AuthEmulator bool

	// FeatureMedia is the server flag (wire name `media`) gating MediaService, CreatePost media_ids and the
	// avatar path of UpdateProfile. FEATURE_MEDIA[_ALLOWLIST|_PERCENT], default off in every environment.
	FeatureMedia flags.Spec
	// MediaUploadBucket is MEDIA_UPLOAD_BUCKET (private, 2-day lifecycle) and MediaBucket is MEDIA_BUCKET
	// (public-read); defaults `<project>-media-upload` and `<project>-media`, the names Terraform gives them.
	MediaUploadBucket string
	MediaBucket       string
	// MediaPublicBaseURL is MEDIA_PUBLIC_BASE_URL: the URL prefix public objects are served from (no trailing
	// slash). Default https://storage.googleapis.com/<MediaBucket>; local dev points it at the Storage emulator.
	MediaPublicBaseURL string
	// VisionScreenThumb is VISION_SCREEN_THUMB (default true): screen the thumbnail too, so the small image shown
	// in lists is moderated as well as the full image (2 units per image instead of 1). Set false to follow
	// the one-unit wording literally.
	VisionScreenThumb bool
	// VideoCaptions enables Google Cloud Speech-to-Text for user-selected audio.
	VideoCaptions bool
	// RestrictedBlocksEngagement is RESTRICTED_BLOCKS_ENGAGEMENT (default true, owner decision 2026-12-16): while an
	// account's posting restriction is active, LikePost and VotePoll are refused too. false restores the earlier
	// behavior, where a posting-restricted account can still like and vote (Engagement audit E-08).
	RestrictedBlocksEngagement bool
	// GroupReadPositions is GROUP_READ_POSITIONS (default false): opening a group chat notes the read in the reader's own
	// document (users/{uid}/groupReads) instead of writing the group's, so a busy group's sends do not wait for its readers.
	// Turning it off again shows a group's whole count as unread until it is opened once (messaging/groups_read_marks.go).
	GroupReadPositions bool
	// RealtimeWS is REALTIME_WS (default false): registers the /ws/messaging WebSocket and its
	// /internal/pubsub/realtime-fanout push route, and lets CreateRealtimeTicket mint tickets. Off until the realtime
	// design is redone (no cross-instance delivery, 30 s Cloud Run request timeout, unchecked typing frames; production
	// readiness review 2026-12-09). Per-deployment kill switch, not a FEATURE_ flag.
	RealtimeWS bool
	// ProfileMediaRetire is PROFILE_MEDIA_RETIRE (default off): which replaced or removed profile
	// images the profile_media_retired step deletes after the grace. Per-project retention, not a FEATURE_ flag.
	ProfileMediaRetire ProfileMediaRetire
	// MediaOrphanSweep is MEDIA_ORPHAN_SWEEP (default off): the media orphan sweep's kill switch, off | mark (phase 1 and
	// the restore paths, never a delete) | delete. Per-project operations config, not a FEATURE_ flag.
	MediaOrphanSweep MediaOrphanSweep
	// MediaScreenMode is MEDIA_SCREEN_MODE (default local): where GIF and video contact sheets are built, in this process
	// or on the private media-screen service at MediaScreenURL (MEDIA_SCREEN_URL, required when remote). Per-deployment
	// operations config, not a FEATURE_ flag; setting it back to local is the rollback.
	MediaScreenMode MediaScreenMode
	MediaScreenURL  string
	// AuthIdentityAudit is AUTH_IDENTITY_AUDIT (default false): GetMe logs a WARN when the token's signing identity
	// or email differs from what the account had at sign-up. Detection only, it never rejects or changes a
	// response. A plain switch, not a FEATURE_ flag: a flag gates RPCs and would answer FAILED_PRECONDITION.
	AuthIdentityAudit bool
}

// Bounds of the export settings: a signed URL is a bearer credential, and the retention
// promised to users is 7 days.
const (
	MaxExportURLTTL = time.Hour
	// MaxExportRetention matches the exports bucket lifecycle rule (age = 7 d, infra media-buckets): a longer
	// retention would promise a READY export that the bucket has already deleted.
	MaxExportRetention = 7 * 24 * time.Hour
)

// MaxAccountDeleteReauthMaxAge is the upper bound of ACCOUNT_DELETE_REAUTH_MAX_AGE.
const MaxAccountDeleteReauthMaxAge = 10 * time.Minute

// DefaultStaffReauthMaxAge and MaxStaffReauthMaxAge bound MODERATION_STAFF_REAUTH_MAX_AGE: a staff member signs in again
// about once a working day before the console accepts another decision.
const (
	DefaultStaffReauthMaxAge = 8 * time.Hour
	MaxStaffReauthMaxAge     = 24 * time.Hour
)

// Load reads Config from the environment, applying Stage 0 defaults for anything unset.
func Load() (Config, error) {
	deployment, err := loadEnvironment()
	if err != nil {
		return Config{}, err
	}
	env, projectID := deployment.name, deployment.projectID
	shutdownTimeout, err := getDuration("SHUTDOWN_TIMEOUT", 8*time.Second)
	if err != nil {
		return Config{}, err
	}
	timelineTokenTTL, err := getDuration("TIMELINE_TOKEN_TTL", 720*time.Hour)
	if err != nil {
		return Config{}, err
	}
	if timelineTokenTTL < 24*time.Hour || timelineTokenTTL > MaxTimelineTokenTTL {
		return Config{}, fmt.Errorf("config: TIMELINE_TOKEN_TTL %v must be between 24h and %v (default 720h)", timelineTokenTTL, MaxTimelineTokenTTL)
	}
	timelineSettleWindow, err := getDuration("TIMELINE_SETTLE_WINDOW", MinTimelineSettleWindow)
	if err != nil {
		return Config{}, err
	}
	if timelineSettleWindow < MinTimelineSettleWindow {
		return Config{}, fmt.Errorf("config: TIMELINE_SETTLE_WINDOW %v must be at least %v (3 x the 5 s CreatePost transaction deadline, ADR-0010 D13)", timelineSettleWindow, MinTimelineSettleWindow)
	}
	timelineMaxChunkReads, err := getInt("TIMELINE_MAX_CHUNK_READS", 80)
	if err != nil {
		return Config{}, err
	}
	if timelineMaxChunkReads < 1 {
		return Config{}, fmt.Errorf("config: TIMELINE_MAX_CHUNK_READS must be positive")
	}
	cacheTTL, err := getDuration("CACHE_TTL", 60*time.Second)
	if err != nil {
		return Config{}, err
	}
	// The account-deletion start gate is 120 s; instance caches must expire well inside it so
	// a purge cannot race a stale cache entry.
	if cacheTTL > MaxCacheTTL {
		return Config{}, fmt.Errorf(
			"config: CACHE_TTL %v exceeds the maximum of %.0fs: the account-deletion start gate is 120s and the instance cache TTL must stay below it so PurgeUser cannot race stale caches (ADR-0009)",
			cacheTTL, MaxCacheTTL.Seconds())
	}
	// The instance caches treat a TTL <= 0 as "never expires" (cache/lru.go): a session cut or a status change written
	// on one instance would then stay hidden from the others until LRU eviction (security audit L2, PR 3 of H2).
	if cacheTTL <= 0 {
		return Config{}, fmt.Errorf(
			"config: CACHE_TTL %v must be positive: a zero or negative TTL makes the instance caches never expire, so a session cut or status change on one instance would stay hidden from the others",
			cacheTTL)
	}
	cachePostsEntries, err := getInt("CACHE_POSTS_ENTRIES", 40_000)
	if err != nil {
		return Config{}, err
	}
	cacheAuthorRecentEntries, err := getInt("CACHE_AUTHOR_RECENT_ENTRIES", 2_000)
	if err != nil {
		return Config{}, err
	}
	for name, v := range map[string]int{
		"CACHE_POSTS_ENTRIES":         cachePostsEntries,
		"CACHE_AUTHOR_RECENT_ENTRIES": cacheAuthorRecentEntries,
	} {
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", name, v)
		}
	}
	handleCooldown, err := getDuration("HANDLE_CHANGE_COOLDOWN", 7*24*time.Hour)
	if err != nil {
		return Config{}, err
	}
	newAccountWindow, err := getDuration("QUOTA_NEW_ACCOUNT_WINDOW", 24*time.Hour)
	if err != nil {
		return Config{}, err
	}
	// 0 is a choice for both (no cooldown, no new-account window); a negative value is a typo.
	if handleCooldown < 0 || newAccountWindow < 0 {
		return Config{}, fmt.Errorf("config: HANDLE_CHANGE_COOLDOWN (%v) and QUOTA_NEW_ACCOUNT_WINDOW (%v) must not be negative", handleCooldown, newAccountWindow)
	}

	rl := RateLimitConfig{}
	// Every limit must be > 0: a limiter reads 0 or less as 1, which would lock users out instead of turning the limit off.
	if err := loadPositiveInts([]positiveInt{
		{&rl.PerUserPerMinute, "RATE_LIMIT_PER_USER_PER_MIN", 60},
		{&rl.TimelinePerUserPerMinute, "RATE_LIMIT_TIMELINE_PER_MIN", 15},
		// R-N8 (2026-09-28 readiness review): raised from 10 to 20/min.
		{&rl.CheckHandlePerUserPerMinute, "RATE_LIMIT_CHECK_HANDLE_PER_MIN", 20},
		{&rl.LikesPerUserPerMinute, "RATE_LIMIT_LIKES_PER_MIN", 30},
		// Verified callers only (it runs after the token check, and each has limits of their own): sized for the many people
		// behind one mobile carrier or office address. It was 120, about eight people with the app open.
		{&rl.PerIPPerMinute, "RATE_LIMIT_PER_IP_PER_MIN", 1200},
		{&rl.PreAuthIPPerMinute, "RATE_LIMIT_PRE_AUTH_IP_PER_MIN", 120},
		// Follow/Unfollow 30/min; Block/Unblock/Mute/Unmute 20/min; lists 20/min; GetRelationships
		// uses PerUserPerMinute (the 60/min default), with no setting of its own.
		{&rl.GraphFollowPerMinute, "RATE_LIMIT_GRAPH_FOLLOW_PER_MIN", 30},
		{&rl.GraphBlockPerMinute, "RATE_LIMIT_GRAPH_BLOCK_PER_MIN", 20},
		{&rl.GraphListPerMinute, "RATE_LIMIT_GRAPH_LIST_PER_MIN", 20},
	}); err != nil {
		return Config{}, err
	}
	// GetUserTimeline 30/min, CreatePost 10/min, DeletePost 20/min.
	for _, b := range []struct {
		key string
		def int
		dst *int
	}{
		{"RATE_LIMIT_USER_TIMELINE_PER_MIN", 30, &rl.UserTimelinePerMinute},
		{"RATE_LIMIT_POST_CREATE_PER_MIN", 10, &rl.PostCreatePerMinute},
		{"RATE_LIMIT_POST_DELETE_PER_MIN", 20, &rl.PostDeletePerMinute},
		// FinalizeUpload has its own bucket, split from CreateUpload's (10/min per instance, 60 with 6).
		{"RATE_LIMIT_MEDIA_FINALIZE_PER_MIN", 10, &rl.MediaFinalizePerMinute},
		{"RATE_LIMIT_REPORT_PER_MIN", 5, &rl.ReportPerMinute},
		// AddBookmark and RemoveBookmark share one bucket (30/min); ListBookmarks has its own (10/min).
		{"RATE_LIMIT_BOOKMARKS_PER_MIN", 30, &rl.BookmarksPerUserPerMinute},
		{"RATE_LIMIT_BOOKMARKS_LIST_PER_MIN", 10, &rl.BookmarksListPerUserPerMinute},
		// ListSuggestedUsers 10/min, ListLikedPosts 10/min, GetProfileRelationship 60/min (all per instance).
		// SearchPeople 30/min and SearchPosts 20/min (per instance, 180 and 120 with 6). GetTrends uses the default bucket.
		{"RATE_LIMIT_SEARCH_PEOPLE_PER_MIN", 30, &rl.SearchPeoplePerUserPerMinute},
		// VotePoll 30/min per instance (180 with 6).
		{"RATE_LIMIT_POLL_VOTE_PER_MIN", 30, &rl.PollVotePerUserPerMinute},
		// RecordPostShare 20/min per instance (120 with 6).
		{"RATE_LIMIT_SHARES_PER_MIN", 20, &rl.SharesPerUserPerMinute},
		// RecordImpressions 6/min per instance (36 with 6): the client flushes every 30 s and on pause.
		{"RATE_LIMIT_IMPRESSIONS_PER_MIN", 6, &rl.ImpressionsPerUserPerMinute},
		{"RATE_LIMIT_SEARCH_POSTS_PER_MIN", 20, &rl.SearchPostsPerUserPerMinute},
		// SearchLists and SearchCommunities share one bucket, 20/min per instance (120 with 6).
		{"RATE_LIMIT_SEARCH_DIRECTORY_PER_MIN", 20, &rl.SearchDirectoryPerUserPerMinute},
		{"RATE_LIMIT_SUGGESTIONS_PER_MIN", 10, &rl.SuggestionsPerUserPerMinute},
		{"RATE_LIMIT_LIKES_LIST_PER_MIN", 10, &rl.LikesListPerUserPerMinute},
		{"RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN", 60, &rl.ProfileRelationshipPerUserPerMinute},
		// GetProfile 60/min per instance (360 with 6), its own bucket.
		{"RATE_LIMIT_PROFILE_VIEW_PER_MIN", 60, &rl.ProfileViewPerUserPerMinute},
		// RespondToFollowRequest 60/min per instance (360 with 6). ListFollowRequests uses the graph list bucket.
		{"RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN", 60, &rl.FollowRequestsRespondPerUserPerMinute},
		// SendMessage 20/min (per instance, 120 with 6); the read RPCs (lists, polls, mark-read) 30/min.
		{"RATE_LIMIT_MESSAGES_SEND_PER_MIN", 20, &rl.MessagesSendPerUserPerMinute},
		{"RATE_LIMIT_MESSAGES_READ_PER_MIN", 30, &rl.MessagesReadPerUserPerMinute},
		// ListMessageSuggestions (F30) has its own bucket, 10/min per instance (60 with 6).
		{"RATE_LIMIT_DM_SUGGESTIONS_PER_MIN", 10, &rl.DMSuggestionsPerUserPerMinute},
		// CheckPostShare has its own bucket, 10/min per instance (60 with 6).
		{"RATE_LIMIT_MESSAGES_SHARE_CHECK_PER_MIN", 10, &rl.MessagesShareCheckPerUserPerMinute},
		// Encrypted conversations: CommitConversation 20/min; the four sync RPCs (ListConversationCommits, ListEpochMessages,
		// ListWelcomes, AckWelcomes) share 60/min (per instance, x6).
		{"RATE_LIMIT_MESSAGES_COMMIT_PER_MIN", 20, &rl.MessagesCommitPerUserPerMinute},
		{"RATE_LIMIT_MESSAGES_SYNC_PER_MIN", 60, &rl.MessagesSyncPerUserPerMinute},
		// ListNotifications 30/min per instance (180 with 6); it used to fall back to the 60/min default.
		{"RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN", 30, &rl.NotificationsListPerUserPerMinute},
		// GetMe 60/min per instance (360 with 6); it used to fall back to the 60/min default (L1: the badge's read cost).
		{"RATE_LIMIT_GET_ME_PER_MIN", 60, &rl.GetMePerUserPerMinute},
		// GetCreatorInsights 10/min per instance (60 with 6): one call reads up to 56 days (4 shard docs each) plus a 5-post query.
		{"RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN", 10, &rl.CreatorInsightsPerUserPerMinute},
		// The six list mutations 30/min, GetList / ListUserLists / ListListMembers 30/min, GetListTimeline 12/min (all per
		// instance, x6 with 6 instances).
		{"RATE_LIMIT_LISTS_WRITE_PER_MIN", 30, &rl.ListsWritePerUserPerMinute},
		{"RATE_LIMIT_LISTS_READ_PER_MIN", 30, &rl.ListsReadPerUserPerMinute},
		{"RATE_LIMIT_LIST_TIMELINE_PER_MIN", 12, &rl.ListTimelinePerUserPerMinute},
		// The seven community mutations 20/min, the five community reads 30/min, GetCommunityTimeline 12/min (per instance, x6).
		{"RATE_LIMIT_COMMUNITIES_WRITE_PER_MIN", 20, &rl.CommunitiesWritePerUserPerMinute},
		{"RATE_LIMIT_COMMUNITIES_READ_PER_MIN", 30, &rl.CommunitiesReadPerUserPerMinute},
		{"RATE_LIMIT_COMMUNITY_TIMELINE_PER_MIN", 12, &rl.CommunityTimelinePerUserPerMinute},
		// Beacons: Create/Update/Cancel 10/min, the five participation actions 20/min, the four reads 30/min (per instance, x6).
		{"RATE_LIMIT_BEACONS_WRITE_PER_MIN", 10, &rl.BeaconsWritePerUserPerMinute},
		{"RATE_LIMIT_BEACONS_ACTION_PER_MIN", 20, &rl.BeaconsActionPerUserPerMinute},
		{"RATE_LIMIT_BEACONS_READ_PER_MIN", 30, &rl.BeaconsReadPerUserPerMinute},
		// Location: GetLocationSettings and ListAreas 30/min, SetArea 6/min, ClearArea 30/min on its own (per instance, x6).
		{"RATE_LIMIT_LOCATION_READ_PER_MIN", 30, &rl.LocationReadPerUserPerMinute},
		{"RATE_LIMIT_LOCATION_WRITE_PER_MIN", 6, &rl.LocationWritePerUserPerMinute},
		{"RATE_LIMIT_LOCATION_CLEAR_PER_MIN", 30, &rl.LocationClearPerUserPerMinute},
		// Rankings: RecordContentSignal 120/min, SetRankingRegion 6/min (per instance, x6). See RateLimitConfig.
		{"RATE_LIMIT_RANKINGS_SIGNALS_PER_MIN", 120, &rl.RankingsSignalsPerUserPerMinute},
		{"RATE_LIMIT_RANKINGS_REGION_PER_MIN", 6, &rl.RankingsRegionWritePerUserPerMinute},
		// Key directory: Register/Remove/Upload 20/min, ListMyKeyDevices and GetKeyDevices 60/min, ClaimKeyPackages 20/min
		// (per instance, x6).
		{"RATE_LIMIT_KEYS_WRITE_PER_MIN", 20, &rl.KeysWritePerUserPerMinute},
		{"RATE_LIMIT_KEYS_READ_PER_MIN", 60, &rl.KeysReadPerUserPerMinute},
		{"RATE_LIMIT_KEYS_CLAIM_PER_MIN", 70, &rl.KeysClaimPerUserPerMinute},
	} {
		v, err := getInt(b.key, b.def)
		if err != nil {
			return Config{}, err
		}
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", b.key, v)
		}
		*b.dst = v
	}
	graphMutationsPerDay, err := getInt("GRAPH_MUTATIONS_PER_DAY", 500)
	if err != nil {
		return Config{}, err
	}
	if graphMutationsPerDay <= 0 {
		return Config{}, fmt.Errorf("config: GRAPH_MUTATIONS_PER_DAY must be > 0 (got %d)", graphMutationsPerDay)
	}
	rl.GraphMutationsPerDay = int64(graphMutationsPerDay)
	// M-1: ONE daily cap over AddBookmark + RemoveBookmark (limit_name "bookmark_mutation_daily"); see
	// RateLimitConfig.BookmarkMutationsPerDay for the default's math. A cap of 0 would lock every user out of the RPCs.
	bookmarkMutationsPerDay, err := getInt("BOOKMARK_MUTATIONS_PER_DAY", 1500)
	if err != nil {
		return Config{}, err
	}
	if bookmarkMutationsPerDay <= 0 {
		return Config{}, fmt.Errorf("config: BOOKMARK_MUTATIONS_PER_DAY must be > 0 (got %d)", bookmarkMutationsPerDay)
	}
	rl.BookmarkMutationsPerDay = int64(bookmarkMutationsPerDay)
	// SendMessage daily cap (limit_name "messages_daily"); see RateLimitConfig.MessagesSendsPerDay. A cap
	// of 0 would lock every user out of the RPC.
	messagesSendsPerDay, err := getInt("MESSAGES_SENDS_PER_DAY", 300)
	if err != nil {
		return Config{}, err
	}
	if messagesSendsPerDay <= 0 {
		return Config{}, fmt.Errorf("config: MESSAGES_SENDS_PER_DAY must be > 0 (got %d)", messagesSendsPerDay)
	}
	rl.MessagesSendsPerDay = int64(messagesSendsPerDay)
	// Rankings daily call caps (limit_names "rankings_signals_daily", "rankings_region_daily"); see RateLimitConfig.
	for _, c := range []struct {
		env string
		def int
		dst *int64
	}{
		{"RANKINGS_SIGNALS_PER_DAY", 1000, &rl.RankingsSignalsPerDay},
		{"RANKINGS_REGION_CHANGES_PER_DAY", 10, &rl.RankingsRegionChangesPerDay},
	} {
		v, err := getInt(c.env, c.def)
		if err != nil {
			return Config{}, err
		}
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", c.env, v)
		}
		*c.dst = int64(v)
	}
	// RecordPostShare daily call cap (limit_name "shares_daily"); see RateLimitConfig.SharesRecordedPerDay. A cap of 0
	// would lock every user out of the RPC.
	sharesRecordedPerDay, err := getInt("SHARES_RECORDED_PER_DAY", 300)
	if err != nil {
		return Config{}, err
	}
	if sharesRecordedPerDay <= 0 {
		return Config{}, fmt.Errorf("config: SHARES_RECORDED_PER_DAY must be > 0 (got %d)", sharesRecordedPerDay)
	}
	rl.SharesRecordedPerDay = int64(sharesRecordedPerDay)
	// Like/repost daily call cap (limit_name "engagement_mutation_daily"); see RateLimitConfig.EngagementMutationsPerDay.
	// Default 1000; 0 means no daily cap.
	engagementMutationsPerDay, err := getInt("ENGAGEMENT_MUTATIONS_PER_DAY", 1000)
	if err != nil {
		return Config{}, err
	}
	if engagementMutationsPerDay < 0 {
		return Config{}, fmt.Errorf("config: ENGAGEMENT_MUTATIONS_PER_DAY must be >= 0 (got %d)", engagementMutationsPerDay)
	}
	rl.EngagementMutationsPerDay = int64(engagementMutationsPerDay)
	// MarkNotInterested daily call cap (limit_name "explore_hidden_daily"); see RateLimitConfig.ExploreHiddenPerDay. A cap
	// of 0 would lock every user out of the RPC.
	exploreHiddenPerDay, err := getInt("EXPLORE_HIDDEN_PER_DAY", 300)
	if err != nil {
		return Config{}, err
	}
	if exploreHiddenPerDay <= 0 {
		return Config{}, fmt.Errorf("config: EXPLORE_HIDDEN_PER_DAY must be > 0 (got %d)", exploreHiddenPerDay)
	}
	rl.ExploreHiddenPerDay = int64(exploreHiddenPerDay)
	// Full Story daily call caps (limit_names "story_add_daily", "story_vote_daily", "story_report_daily"); see
	// RateLimitConfig.StoryNodesAddedPerDay. A cap of 0 would lock every user out of the RPC.
	for _, c := range []struct {
		env  string
		def  int
		dest *int64
	}{
		{"STORY_NODES_ADDED_PER_DAY", 20, &rl.StoryNodesAddedPerDay},
		{"STORY_VOTES_PER_DAY", 300, &rl.StoryVotesPerDay},
		{"STORY_REPORTS_PER_DAY", 50, &rl.StoryReportsPerDay},
	} {
		v, err := getInt(c.env, c.def)
		if err != nil {
			return Config{}, err
		}
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", c.env, v)
		}
		*c.dest = int64(v)
	}
	// UpdateNotificationPrefs daily call cap (limit_name "notification_prefs_update_daily"); see
	// RateLimitConfig.NotificationPrefsUpdatesPerDay. A cap of 0 would lock every user out of their push settings.
	notificationPrefsUpdatesPerDay, err := getInt("NOTIFICATION_PREFS_UPDATES_PER_DAY", 100)
	if err != nil {
		return Config{}, err
	}
	if notificationPrefsUpdatesPerDay <= 0 {
		return Config{}, fmt.Errorf("config: NOTIFICATION_PREFS_UPDATES_PER_DAY must be > 0 (got %d)", notificationPrefsUpdatesPerDay)
	}
	rl.NotificationPrefsUpdatesPerDay = int64(notificationPrefsUpdatesPerDay)
	// RecordImpressions daily call cap (limit_name "impressions_daily"); see RateLimitConfig.ImpressionsRecordedPerDay. A cap
	// of 0 would lock every user out of the RPC.
	impressionsRecordedPerDay, err := getInt("IMPRESSIONS_RECORDED_PER_DAY", 500)
	if err != nil {
		return Config{}, err
	}
	if impressionsRecordedPerDay <= 0 {
		return Config{}, fmt.Errorf("config: IMPRESSIONS_RECORDED_PER_DAY must be > 0 (got %d)", impressionsRecordedPerDay)
	}
	rl.ImpressionsRecordedPerDay = int64(impressionsRecordedPerDay)
	// Security review M-1: MarkConversationRead's own daily cap (limit_name "messages_mark_read_daily") and ONE
	// cap shared by AcceptMessageRequest + DeleteConversation (limit_name "messages_mutation_daily"); see
	// RateLimitConfig.MessagesMarkReadPerDay / MessagesMutationsPerDay for the defaults' math. A cap of 0 would lock every
	// user out of the RPCs.
	for _, f := range []struct {
		dst *int64
		key string
		def int
	}{
		{&rl.MessagesMarkReadPerDay, "MESSAGES_MARK_READ_PER_DAY", 500},
		{&rl.MessagesMutationsPerDay, "MESSAGES_MUTATIONS_PER_DAY", 500},
		// Encrypted control messages (SendMessage and SendGroupMessage with control_message), limit_name
		// "messages_control_daily": their own cap instead of the send cap.
		{&rl.MessagesControlPerDay, "MESSAGES_CONTROL_PER_DAY", 1000},
		// CommitConversation per uid ("messages_commits_daily", every call), per (uid, conversation)
		// ("messages_commits_per_conversation_daily", drawn on by the messaging service) and its resets
		// ("messages_resets_daily", drawn on by the messaging service); a reset counts against all three.
		{&rl.MessagesCommitsPerDay, "MESSAGES_COMMITS_PER_DAY", 500},
		{&rl.MessagesCommitsPerConversationPerDay, "MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY", 20},
		{&rl.MessagesResetsPerDay, "MESSAGES_RESETS_PER_DAY", 10},
		// CheckPostShare per uid, limit_name "messages_share_checks_daily".
		{&rl.MessagesShareChecksPerDay, "MESSAGES_SHARE_CHECKS_PER_DAY", 300},
		// Community mod actions (Hide, SetMemberRole) per actor, CreatePost into one community per uid|cid, SearchPeople alone,
		// and ListFollowers + ListFollowing together; all in memory per instance.
		{&rl.CommunityModActionsPerDay, "COMMUNITY_MOD_ACTIONS_PER_DAY", 200},
		{&rl.CommunityPostsPerCommunityPerDay, "COMMUNITY_POSTS_PER_COMMUNITY_PER_DAY", 20},
		{&rl.SearchPeopleCallsPerDay, "SEARCH_PEOPLE_CALLS_PER_DAY", 1000},
		{&rl.FollowListCallsPerDay, "FOLLOW_LIST_CALLS_PER_DAY", 1000},
		// GetProfile per uid, limit_name "profile_view_daily".
		{&rl.ProfileViewsPerDay, "PROFILE_VIEWS_PER_DAY", 1500},
		// CreateBeacon per uid, limit_name "beacons_created_daily".
		{&rl.BeaconsCreatedPerDay, "BEACONS_CREATED_PER_DAY", 10},
		// CancelBeacon per uid, limit_name "beacons_cancelled_daily" (R24: bounds the cap-exempt cancellation fan-out).
		{&rl.BeaconsCancelledPerDay, "BEACONS_CANCELLED_PER_DAY", 20},
		// ClaimKeyPackages per uid, limit_name "keys_claims_daily".
		{&rl.KeysClaimsPerDay, "KEYS_CLAIMS_PER_DAY", 300},
		// ClaimKeyPackages per caller and target, limit_name "keys_claims_per_target_daily" (drawn on by the keys service).
		{&rl.KeysClaimsPerTargetPerDay, "KEYS_CLAIMS_PER_TARGET_PER_DAY", 5},
		// ClaimKeyPackages of the caller's own devices, the same limit_name.
		{&rl.KeysOwnClaimsPerDay, "KEYS_OWN_CLAIMS_PER_DAY", 20},
		{&rl.KeysDeviceLookupsPerDay, "KEYS_DEVICE_LOOKUPS_PER_DAY", 2000},
		{&rl.KeysNewAccountDeviceLookupsPerDay, "KEYS_NEW_ACCOUNT_DEVICE_LOOKUPS_PER_DAY", 600},
	} {
		v, err := getInt(f.key, f.def)
		if err != nil {
			return Config{}, err
		}
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", f.key, v)
		}
		*f.dst = int64(v)
	}
	// The REMOTE removal's refresh-token revoke per-uid backstop (H1 review L6, fix round 2), drawn on by the keys service
	// alongside its fixed per-(uid, cut) cap of 3. Unlike the caps above, 0 is valid and turns the per-uid backstop off:
	// over either cap the removal still succeeds, so 0 can never lock a user out.
	keysSessionRevokesPerDay, err := getInt("KEYS_SESSION_REVOKES_PER_DAY", 50)
	if err != nil {
		return Config{}, err
	}
	if keysSessionRevokesPerDay < 0 {
		return Config{}, fmt.Errorf("config: KEYS_SESSION_REVOKES_PER_DAY must be >= 0 (got %d)", keysSessionRevokesPerDay)
	}
	rl.KeysSessionRevokesPerDay = int64(keysSessionRevokesPerDay)
	// L-4: UpdateProfile daily call cap (limit_name "profile_update_daily"); see RateLimitConfig.ProfileUpdatesPerDay
	// for the default's math. A cap of 0 would lock every user out of the RPC.
	profileUpdatesPerDay, err := getInt("PROFILE_UPDATES_PER_DAY", 100)
	if err != nil {
		return Config{}, err
	}
	if profileUpdatesPerDay <= 0 {
		return Config{}, fmt.Errorf("config: PROFILE_UPDATES_PER_DAY must be > 0 (got %d)", profileUpdatesPerDay)
	}
	rl.ProfileUpdatesPerDay = int64(profileUpdatesPerDay)
	// Accounts audit P2-9: RequestAccountExport daily cap (limit_name "account_exports_daily"). Each export reads the
	// caller's whole data set, so a loop of them is a cheap way to burn Firestore reads. 0 would lock users out.
	accountExportsPerDay, err := getInt("ACCOUNT_EXPORTS_PER_DAY", 5)
	if err != nil {
		return Config{}, err
	}
	if accountExportsPerDay <= 0 {
		return Config{}, fmt.Errorf("config: ACCOUNT_EXPORTS_PER_DAY must be > 0 (got %d)", accountExportsPerDay)
	}
	rl.AccountExportsPerDay = int64(accountExportsPerDay)
	// Accounts audit P2-7: CreateProfile and ChangeHandle get their own bucket instead of the 60/min default.
	if rl.HandleWritePerUserPerMinute, err = getInt("RATE_LIMIT_HANDLE_WRITE_PER_MIN", 5); err != nil {
		return Config{}, err
	}
	if rl.HandleWritePerUserPerMinute <= 0 {
		return Config{}, fmt.Errorf("config: RATE_LIMIT_HANDLE_WRITE_PER_MIN must be > 0 (got %d)", rl.HandleWritePerUserPerMinute)
	}
	// Premium audit P2-3: the billing RPCs get their own bucket instead of the 60/min default.
	if rl.BillingPerUserPerMinute, err = getInt("RATE_LIMIT_BILLING_PER_MIN", 12); err != nil {
		return Config{}, err
	}
	if rl.BillingPerUserPerMinute <= 0 {
		return Config{}, fmt.Errorf("config: RATE_LIMIT_BILLING_PER_MIN must be > 0 (got %d)", rl.BillingPerUserPerMinute)
	}
	notifRecipients, err := getInt("NOTIFICATION_RECIPIENTS_PER_ACTOR_PER_DAY", 200)
	if err != nil {
		return Config{}, err
	}
	rl.NotificationRecipientsPerActorPerDay = int64(notifRecipients)
	notifRecipientsNew, err := getInt("NOTIFICATION_RECIPIENTS_PER_NEW_ACTOR_PER_DAY", 50)
	if err != nil {
		return Config{}, err
	}
	rl.NotificationRecipientsPerNewActorPerDay = int64(notifRecipientsNew)
	notifPushes, err := getInt("NOTIFICATION_PUSHES_PER_RECIPIENT_PER_HOUR", 20)
	if err != nil {
		return Config{}, err
	}
	rl.NotificationPushesPerRecipientPerHour = int64(notifPushes)
	notifDirectPushes, err := getInt("NOTIFICATION_DIRECT_PUSHES_PER_RECIPIENT_PER_HOUR", 60)
	if err != nil {
		return Config{}, err
	}
	rl.NotificationDirectPushesPerRecipientPerHour = int64(notifDirectPushes)
	// m3: a zero/negative cap would lock every uid out after one call (NewDailyCap clamps it to 1), so it is
	// a startup error, not a way to "disable" a cap.
	for name, v := range map[string]int{
		"NOTIFICATION_RECIPIENTS_PER_ACTOR_PER_DAY":         notifRecipients,
		"NOTIFICATION_RECIPIENTS_PER_NEW_ACTOR_PER_DAY":     notifRecipientsNew,
		"NOTIFICATION_PUSHES_PER_RECIPIENT_PER_HOUR":        notifPushes,
		"NOTIFICATION_DIRECT_PUSHES_PER_RECIPIENT_PER_HOUR": notifDirectPushes,
	} {
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", name, v)
		}
	}

	trustedProxyHops, err := getInt("TRUSTED_PROXY_HOPS", 1)
	if err != nil {
		return Config{}, err
	}
	if trustedProxyHops < 0 {
		return Config{}, fmt.Errorf("config: TRUSTED_PROXY_HOPS must not be negative (got %d)", trustedProxyHops)
	}

	q := QuotaConfig{NewAccountWindow: newAccountWindow}
	// 20 reports/day, 5 for accounts younger than the new-account window.
	if q.ReportsPerDay, err = getInt("QUOTA_REPORTS_PER_DAY", 20); err != nil {
		return Config{}, err
	}
	if q.NewAccountReportsPerDay, err = getInt("QUOTA_NEW_ACCOUNT_REPORTS_PER_DAY", 5); err != nil {
		return Config{}, err
	}
	// A hard cap of 1,000 bookmarks per user (the userLikes array length is the exact cap check).
	if q.BookmarksMaxPerUser, err = getInt("BOOKMARKS_MAX_PER_USER", 1000); err != nil {
		return Config{}, err
	}
	if q.BookmarksMaxPerUser <= 0 {
		return Config{}, fmt.Errorf("config: BOOKMARKS_MAX_PER_USER must be > 0 (got %d)", q.BookmarksMaxPerUser)
	}
	// 20 new conversations per IST day, 5 for accounts younger than the new-account window (quota.DMNew).
	if q.DMNewConversationsPerDay, err = getInt("QUOTA_DM_NEW_CONVERSATIONS_PER_DAY", 20); err != nil {
		return Config{}, err
	}
	if q.NewAccountDMNewConversationsPerDay, err = getInt("QUOTA_NEW_ACCOUNT_DM_NEW_CONVERSATIONS_PER_DAY", 5); err != nil {
		return Config{}, err
	}
	if q.SignInMethodRemovalsPerDay, err = getInt("QUOTA_SIGN_IN_METHOD_REMOVALS_PER_DAY", 10); err != nil {
		return Config{}, err
	}
	// 300 posts per IST day, 50 for accounts younger than the new-account window (quota.Posts). New key names: the old
	// QUOTA_POSTS_PER_DAY and QUOTA_NEW_ACCOUNT_POSTS_PER_DAY (removed in PR 693) may still be set on a running service
	// with their old, much lower values, and stay ignored.
	if q.PostsPerDay, err = getInt("POSTS_DAILY_CAP", 300); err != nil {
		return Config{}, err
	}
	if q.NewAccountPostsPerDay, err = getInt("POSTS_DAILY_CAP_NEW_ACCOUNT", 50); err != nil {
		return Config{}, err
	}
	if q.NewAccountPostsPerDay > q.PostsPerDay {
		return Config{}, fmt.Errorf("config: POSTS_DAILY_CAP_NEW_ACCOUNT (%d) must not exceed POSTS_DAILY_CAP (%d)", q.NewAccountPostsPerDay, q.PostsPerDay)
	}
	for name, v := range map[string]int{
		"QUOTA_REPORTS_PER_DAY":                          q.ReportsPerDay,
		"QUOTA_NEW_ACCOUNT_REPORTS_PER_DAY":              q.NewAccountReportsPerDay,
		"POSTS_DAILY_CAP":                                q.PostsPerDay,
		"POSTS_DAILY_CAP_NEW_ACCOUNT":                    q.NewAccountPostsPerDay,
		"QUOTA_DM_NEW_CONVERSATIONS_PER_DAY":             q.DMNewConversationsPerDay,
		"QUOTA_NEW_ACCOUNT_DM_NEW_CONVERSATIONS_PER_DAY": q.NewAccountDMNewConversationsPerDay,
		"QUOTA_SIGN_IN_METHOD_REMOVALS_PER_DAY":          q.SignInMethodRemovalsPerDay,
	} {
		if v <= 0 {
			return Config{}, fmt.Errorf("config: %s must be > 0 (got %d)", name, v)
		}
	}
	scheduled, err := loadScheduled()
	if err != nil {
		return Config{}, err
	}
	messaging, err := loadMessaging()
	if err != nil {
		return Config{}, err
	}
	clientFloors, err := loadClientFloors()
	if err != nil {
		return Config{}, err
	}
	communities, err := loadCommunities()
	if err != nil {
		return Config{}, err
	}
	beacons, err := loadBeacons()
	if err != nil {
		return Config{}, err
	}
	location, err := loadLocation()
	if err != nil {
		return Config{}, err
	}
	lists, err := loadLists()
	if err != nil {
		return Config{}, err
	}
	privacy, err := loadPrivacy()
	if err != nil {
		return Config{}, err
	}
	search, err := loadSearch()
	if err != nil {
		return Config{}, err
	}
	composer, err := loadComposer()
	if err != nil {
		return Config{}, err
	}
	suggestions, err := loadSuggestions()
	if err != nil {
		return Config{}, err
	}

	identity, err := loadDeploymentIdentity(env)
	if err != nil {
		return Config{}, err
	}

	// Rollout plan: off in prod, on in dev and local by default (an operator can always
	// override via FEATURE_GRAPH). LoadSpec fails startup fast on an invalid mode/percent.
	graphDefaultMode := flags.On
	if env == "prod" {
		graphDefaultMode = flags.Off
	}
	featureGraph, err := flags.LoadSpec("GRAPH", "graph", graphDefaultMode)
	if err != nil {
		return Config{}, err
	}
	// Same rollout shape as graph (dev on, prod off; Terraform sets it explicitly).
	featurePosts, err := flags.LoadSpec("POSTS", "posts", graphDefaultMode)
	if err != nil {
		return Config{}, err
	}

	// Off everywhere until the founder turns it on; the reauth window is bounded so a typo cannot
	// quietly disable the recent-sign-in check.
	featureAccountLifecycle, err := flags.LoadSpec("ACCOUNT_LIFECYCLE", "account_lifecycle", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureNotifications, err := flags.LoadSpec("NOTIFICATIONS", "notifications", flags.Off)
	if err != nil {
		return Config{}, err
	}
	notifDeliveryDefault := "pubsub"
	if env == "local" {
		notifDeliveryDefault = "inline"
	}
	notifDelivery := getenv("NOTIFICATIONS_DELIVERY", notifDeliveryDefault)
	switch {
	case notifDelivery != "pubsub" && notifDelivery != "inline":
		return Config{}, fmt.Errorf("config: NOTIFICATIONS_DELIVERY must be pubsub or inline (got %q)", notifDelivery)
	case notifDelivery == "inline" && env != "local":
		return Config{}, fmt.Errorf("config: NOTIFICATIONS_DELIVERY=inline is only allowed in env local (got %q)", env)
	}
	// Media is off everywhere until the founder ramps it. Every image is always screened: there is no setting that
	// caps or disables the SafeSearch spend (the old VISION_MONTHLY_CAP and VISION_EXHAUSTED_POLICY keys are ignored).
	featureMedia, err := flags.LoadSpec("MEDIA", "media", flags.Off)
	if err != nil {
		return Config{}, err
	}
	profileMediaRetire, err := ParseProfileMediaRetire(os.Getenv("PROFILE_MEDIA_RETIRE"))
	if err != nil {
		return Config{}, err
	}
	mediaOrphanSweep, err := ParseMediaOrphanSweep(os.Getenv("MEDIA_ORPHAN_SWEEP"))
	if err != nil {
		return Config{}, err
	}
	mediaScreenMode, err := ParseMediaScreenMode(os.Getenv("MEDIA_SCREEN_MODE"))
	if err != nil {
		return Config{}, err
	}
	mediaScreenURL, err := ParseMediaScreenURL(mediaScreenMode, env, os.Getenv("MEDIA_SCREEN_URL"))
	if err != nil {
		return Config{}, err
	}
	visionScreenThumb := true
	switch v := strings.ToLower(getenv("VISION_SCREEN_THUMB", "true")); v {
	case "true", "1":
	case "false", "0":
		visionScreenThumb = false
	default:
		return Config{}, fmt.Errorf("config: invalid VISION_SCREEN_THUMB %q (want true|false)", v)
	}
	authIdentityAudit := false
	if rl.SharedDailyCaps, err = strconv.ParseBool(getenv("RATE_LIMIT_SHARED_DAILY_CAPS", "false")); err != nil {
		return Config{}, fmt.Errorf("config: invalid RATE_LIMIT_SHARED_DAILY_CAPS (want true|false)")
	}
	groupReadPositions := false
	switch v := strings.ToLower(getenv("GROUP_READ_POSITIONS", "false")); v {
	case "true", "1":
		groupReadPositions = true
	case "false", "0":
	default:
		return Config{}, fmt.Errorf("config: invalid GROUP_READ_POSITIONS %q (want true|false)", v)
	}
	realtimeWS := false
	switch v := strings.ToLower(getenv("REALTIME_WS", "false")); v {
	case "true", "1":
		realtimeWS = true
	case "false", "0":
	default:
		return Config{}, fmt.Errorf("config: invalid REALTIME_WS %q (want true|false)", v)
	}
	videoCaptions, err := strconv.ParseBool(getenv("VIDEO_CAPTIONS", "false"))
	if err != nil {
		return Config{}, fmt.Errorf("config: invalid VIDEO_CAPTIONS (want true|false)")
	}
	restrictedBlocksEngagement, err := strconv.ParseBool(getenv("RESTRICTED_BLOCKS_ENGAGEMENT", "true"))
	if err != nil {
		return Config{}, fmt.Errorf("config: invalid RESTRICTED_BLOCKS_ENGAGEMENT (want true|false)")
	}
	switch v := strings.ToLower(getenv("AUTH_IDENTITY_AUDIT", "false")); v {
	case "true", "1":
		authIdentityAudit = true
	case "false", "0":
	default:
		return Config{}, fmt.Errorf("config: invalid AUTH_IDENTITY_AUDIT %q (want true|false)", v)
	}
	mediaBucket := getenv("MEDIA_BUCKET", projectID+"-media")
	mediaPublicBaseURL := strings.TrimRight(getenv("MEDIA_PUBLIC_BASE_URL", "https://storage.googleapis.com/"+mediaBucket), "/")
	if err := checkHTTPSURL(env, "MEDIA_PUBLIC_BASE_URL", mediaPublicBaseURL); err != nil {
		return Config{}, err
	}

	featureProfileSnapshot, err := flags.LoadSpec("PROFILE_SNAPSHOT", "profile_snapshot", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureVerifiedTicks, err := flags.LoadSpec("VERIFIED_TICKS", "verified_ticks", flags.Off)
	if err != nil {
		return Config{}, err
	}
	// Replies are off everywhere until the founder ramps them.
	featureReplies, err := flags.LoadSpec("REPLIES", "replies", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureReports, err := flags.LoadSpec("REPORTS", "reports", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureReportIntegrity, err := flags.LoadSpec("REPORT_INTEGRITY", "report_integrity", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureAccountRisk, err := flags.LoadSpec("ACCOUNT_RISK", "account_risk", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureContentChallenges, err := flags.LoadSpec("CONTENT_CHALLENGES", "content_challenges", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureEthicalEngagement, err := flags.LoadSpec("ETHICAL_ENGAGEMENT", "ethical_engagement", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureEngagement, err := flags.LoadSpec("ENGAGEMENT", "engagement", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureQuotes, err := flags.LoadSpec("QUOTES", "quotes", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureContentDisclosure, err := flags.LoadSpec("CONTENT_DISCLOSURE", "content_disclosure", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureContentLabels, err := flags.LoadSpec("CONTENT_LABELS", "content_labels", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureFeedExplainer, err := flags.LoadSpec("FEED_EXPLAINER", "feed_explainer", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureTransparentReplies, err := flags.LoadSpec("TRANSPARENT_REPLIES", "transparent_replies", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureReplyAudience, err := flags.LoadSpec("REPLY_AUDIENCE", "reply_audience", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureScheduledPosts, err := flags.LoadSpec("SCHEDULED_POSTS", "scheduled_posts", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureBookmarks, err := flags.LoadSpec("BOOKMARKS", "bookmarks", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureMessaging, err := flags.LoadSpec("MESSAGING", "messaging", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLists, err := flags.LoadSpec("LISTS", "lists", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureCommunities, err := flags.LoadSpec("COMMUNITIES", "communities", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureBeacons, err := flags.LoadSpec("BEACONS", "beacons", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureCommunityMemberSearch, err := flags.LoadSpec("COMMUNITY_MEMBER_SEARCH", "community_member_search", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePostBeaconEmbed, err := flags.LoadSpec("POST_BEACON_EMBED", "post_beacon_embed", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureChatSharedPlans, err := flags.LoadSpec("CHAT_SHARED_PLANS", "chat_shared_plans", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDMPostShare, err := flags.LoadSpec("DM_POST_SHARE", "dm_post_share", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDMShareCheck, err := flags.LoadSpec("DM_SHARE_CHECK", "dm_share_check", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureShareCount, err := flags.LoadSpec("SHARE_COUNT", "share_count", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureHandleSuggestions, err := flags.LoadSpec("HANDLE_SUGGESTIONS", "handle_suggestions", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureListFollows, err := flags.LoadSpec("LIST_FOLLOWS", "list_follows", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureListSuggestions, err := flags.LoadSpec("LIST_SUGGESTIONS", "list_suggestions", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureBookmarkHistory, err := flags.LoadSpec("BOOKMARK_HISTORY", "bookmark_history", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureArticleImages, err := flags.LoadSpec("ARTICLE_IMAGES", "article_images", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureExportZip, err := flags.LoadSpec("EXPORT_ZIP", "export_zip", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureMessageSearch, err := flags.LoadSpec("MESSAGE_SEARCH", "message_search", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureSearchLists, err := flags.LoadSpec("SEARCH_LISTS", "search_lists", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureSearchFilters, err := flags.LoadSpec("SEARCH_FILTERS", "search_filters", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLocation, err := flags.LoadSpec("LOCATION", "location", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDMSuggestions, err := flags.LoadSpec("DM_SUGGESTIONS", "dm_suggestions", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureE2EEDM, err := flags.LoadSpec("E2EE_DM", "e2ee_dm", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDeviceSignOut, err := flags.LoadSpec("DEVICE_SIGN_OUT", "device_sign_out", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureSignInMethods, err := flags.LoadSpec("SIGN_IN_METHODS", "sign_in_methods", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureSignInQuarantine, err := flags.LoadSpec("SIGN_IN_QUARANTINE", "sign_in_quarantine", flags.Off)
	if err != nil {
		return Config{}, err
	}
	signInQuarantineMode := SignInQuarantineMode(getenv("SIGN_IN_QUARANTINE_MODE", string(SignInQuarantineMonitor)))
	if !signInQuarantineMode.valid() {
		return Config{}, fmt.Errorf("config: invalid SIGN_IN_QUARANTINE_MODE %q (want monitor|enforce)", signInQuarantineMode)
	}
	authRevocationCheck := AuthRevocationCheck(getenv("AUTH_REVOCATION_CHECK", string(AuthRevocationCheckSensitive)))
	if !authRevocationCheck.valid() {
		return Config{}, fmt.Errorf("config: invalid AUTH_REVOCATION_CHECK %q (want sensitive|all)", authRevocationCheck)
	}
	featureE2EERequired, err := flags.LoadSpec("E2EE_REQUIRED", "e2ee_required", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureE2EEClaim, err := flags.LoadSpec("E2EE_CLAIM", "claim_live", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePostViews, err := flags.LoadSpec("POST_VIEWS", "post_views", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureCreatorInsights, err := flags.LoadSpec("CREATOR_INSIGHTS", "creator_insights", flags.Off)
	if err != nil {
		return Config{}, err
	}
	creatorInsightsStatsSince := os.Getenv("CREATOR_INSIGHTS_STATS_SINCE")
	if creatorInsightsStatsSince != "" {
		if _, err := time.Parse("20060102", creatorInsightsStatsSince); err != nil || len(creatorInsightsStatsSince) != 8 {
			return Config{}, fmt.Errorf("config: CREATOR_INSIGHTS_STATS_SINCE must be an IST day key yyyymmdd (got %q)", creatorInsightsStatsSince)
		}
	}
	postViewsPublicThreshold, err := getInt("POST_VIEWS_PUBLIC_THRESHOLD", 1000)
	if err != nil {
		return Config{}, err
	}
	if postViewsPublicThreshold < 1 {
		return Config{}, fmt.Errorf("config: POST_VIEWS_PUBLIC_THRESHOLD must be >= 1 (got %d)", postViewsPublicThreshold)
	}
	hotCounterThreshold, err := getInt("HOT_COUNTER_THRESHOLD", 0)
	if err != nil {
		return Config{}, err
	}
	if hotCounterThreshold < 0 {
		return Config{}, fmt.Errorf("config: HOT_COUNTER_THRESHOLD must be >= 0 (got %d)", hotCounterThreshold)
	}
	hotSocialCounterThreshold, err := getInt("HOT_SOCIAL_COUNTER_THRESHOLD", 0)
	if err != nil {
		return Config{}, err
	}
	if hotSocialCounterThreshold < 0 {
		return Config{}, fmt.Errorf("config: HOT_SOCIAL_COUNTER_THRESHOLD must be >= 0 (got %d)", hotSocialCounterThreshold)
	}
	featureBeaconQuickJoin, err := flags.LoadSpec("BEACON_QUICK_JOIN", "beacon_quick_join", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureReadReceipts, err := flags.LoadSpec("READ_RECEIPTS", "read_receipts", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDMPolicy, err := flags.LoadSpec("DM_POLICY", "dm_policy", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureNotificationPrefs, err := flags.LoadSpec("NOTIFICATION_PREFS", "notification_prefs", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureProfileExtras, err := flags.LoadSpec("PROFILE_EXTRAS", "profile_extras", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureProfileTabs, err := flags.LoadSpec("PROFILE_TABS", "profile_tabs", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLikesList, err := flags.LoadSpec("LIKES_LIST", "likes_list", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureFollowSuggestions, err := flags.LoadSpec("FOLLOW_SUGGESTIONS", "follow_suggestions", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePrivateAccounts, err := flags.LoadSpec("PRIVATE_ACCOUNTS", "private_accounts", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureSearch, err := flags.LoadSpec("SEARCH", "search", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureTrends, err := flags.LoadSpec("TRENDS", "trends", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureRankings, err := flags.LoadSpec("RANKINGS", "rankings", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureWebPreview, err := flags.LoadSpec("WEB_PREVIEW", "web_preview", flags.Off)
	if err != nil {
		return Config{}, err
	}
	defaultWebOrigin := "http://127.0.0.1:" + getenv("PORT", "8080")
	switch env {
	case "prod":
		defaultWebOrigin = "https://dzeroth.com"
	case "dev":
		defaultWebOrigin = "https://dzeroth-dev.web.app"
	}
	publicWebOrigin := strings.TrimRight(getenv("PUBLIC_WEB_ORIGIN", defaultWebOrigin), "/")
	if err := checkOrigin(env, "PUBLIC_WEB_ORIGIN", publicWebOrigin); err != nil {
		return Config{}, err
	}
	featureTrendingMedia, err := flags.LoadSpec("TRENDING_MEDIA", "trending_media", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureTrendingPosts, err := flags.LoadSpec("TRENDING_POSTS", "trending_posts", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureExploreFeed, err := flags.LoadSpec("EXPLORE_FEED", "explore_feed", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureFullStory, err := flags.LoadSpec("FULL_STORY", "full_story", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureStoryRewards, err := flags.LoadSpec("STORY_REWARDS", "story_rewards", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePlusSales, err := flags.LoadSpec("PLUS_SALES", "plus_sales", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureGroups, err := flags.LoadSpec("GROUPS", "groups", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureGroupsReset, err := flags.LoadSpec("GROUPS_RESET", "groups_reset", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureGroupsOutbox, err := flags.LoadSpec("GROUPS_OUTBOX", "groups_outbox", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDMReplies, err := flags.LoadSpec("DM_REPLIES", "dm_replies", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureKeyPrune, err := flags.LoadSpec("KEY_PRUNE", "key_prune", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureInboxOrganize, err := flags.LoadSpec("INBOX_ORGANIZE", "inbox_organize", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureAndroidPushPreview, err := flags.LoadSpec("ANDROID_PUSH_PREVIEW", "android_push_preview", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureChatVoice, err := flags.LoadSpec("CHAT_VOICE", "chat_voice", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureChatFiles, err := flags.LoadSpec("CHAT_FILES", "chat_files", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureChatVideo, err := flags.LoadSpec("CHAT_VIDEO", "chat_video", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLocalVoiceTranscribe, err := flags.LoadSpec("LOCAL_VOICE_TRANSCRIBE", "local_voice_transcribe", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLocalVideoCaptions, err := flags.LoadSpec("LOCAL_VIDEO_CAPTIONS", "local_video_captions", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLocalDictation, err := flags.LoadSpec("LOCAL_DICTATION", "local_dictation", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureLocalTranslation, err := flags.LoadSpec("LOCAL_TRANSLATION", "local_translation", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureMessageForward, err := flags.LoadSpec("MESSAGE_FORWARD", "message_forward", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureMessagePin, err := flags.LoadSpec("MESSAGE_PIN", "message_pin", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureTimerChoices, err := flags.LoadSpec("TIMER_CHOICES", "timer_choices", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureGroupsLarge, err := flags.LoadSpec("GROUPS_LARGE", "groups_large", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureHistoryTransfer, err := flags.LoadSpec("HISTORY_TRANSFER", "history_transfer", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureEncryptedBackup, err := flags.LoadSpec("ENCRYPTED_BACKUP", "encrypted_backup", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureChatMedia, err := flags.LoadSpec("CHAT_MEDIA", "chat_media", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDeviceHold, err := flags.LoadSpec("DEVICE_HOLD", "device_hold", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureKeysSignedWrites, err := flags.LoadSpec("KEYS_SIGNED_WRITES", "keys_signed_writes", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePublicIDs, err := flags.LoadSpec("PUBLIC_IDS", "public_ids", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featurePolls, err := flags.LoadSpec("POLLS", "polls", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureDrafts, err := flags.LoadSpec("DRAFTS", "drafts", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureGif, err := flags.LoadSpec("GIF", "gif", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureShells, err := flags.LoadSpec("SHELLS", "shells", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureCrashReporting, err := flags.LoadSpec("CRASH_REPORTING", "crash_reporting", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureAnalytics, err := flags.LoadSpec("ANALYTICS", "analytics", flags.Off)
	if err != nil {
		return Config{}, err
	}
	featureRemovedIDs, err := flags.LoadSpec("REMOVED_IDS", "removed_ids", flags.Off)
	if err != nil {
		return Config{}, err
	}
	reauthMaxAge, err := getDuration("ACCOUNT_DELETE_REAUTH_MAX_AGE", 5*time.Minute)
	if err != nil {
		return Config{}, err
	}
	if reauthMaxAge <= 0 || reauthMaxAge > MaxAccountDeleteReauthMaxAge {
		return Config{}, fmt.Errorf("config: ACCOUNT_DELETE_REAUTH_MAX_AGE must be > 0 and <= %s (got %s)", MaxAccountDeleteReauthMaxAge, reauthMaxAge)
	}
	staffReauthMaxAge, err := getDuration("MODERATION_STAFF_REAUTH_MAX_AGE", DefaultStaffReauthMaxAge)
	if err != nil {
		return Config{}, err
	}
	if staffReauthMaxAge <= 0 || staffReauthMaxAge > MaxStaffReauthMaxAge {
		return Config{}, fmt.Errorf("config: MODERATION_STAFF_REAUTH_MAX_AGE must be > 0 and <= %s (got %s)", MaxStaffReauthMaxAge, staffReauthMaxAge)
	}

	exportURLTTL, err := getDuration("EXPORT_URL_TTL", 15*time.Minute)
	if err != nil {
		return Config{}, err
	}
	if exportURLTTL <= 0 || exportURLTTL > MaxExportURLTTL {
		return Config{}, fmt.Errorf("config: EXPORT_URL_TTL must be > 0 and <= %s (got %s)", MaxExportURLTTL, exportURLTTL)
	}
	exportRetention, err := getDuration("EXPORT_RETENTION", 7*24*time.Hour)
	if err != nil {
		return Config{}, err
	}
	if exportRetention <= 0 || exportRetention > MaxExportRetention {
		return Config{}, fmt.Errorf("config: EXPORT_RETENTION must be > 0 and <= %s (got %s)", MaxExportRetention, exportRetention)
	}

	// M10: PORT defaults to 8081 in local dev so `go run ./cmd/api` never collides with the Firestore
	// emulator's fixed port 8080 (firebase.json); Cloud Run always sets PORT explicitly in dev/prod, so
	// that default is unchanged there.
	portDefault := "8080"
	if env == "local" {
		portDefault = "8081"
	}

	// M10: CORS is on by default for common local dev origins (Flutter web via `flutter run -d chrome`
	// talks to the API directly, a different origin than the emulators); off by default otherwise, since
	// Firebase Hosting's same-origin `/api/**` rewrite means dev/prod web never makes a cross-origin
	// request. CORS_ALLOWED_ORIGINS can add origins in any env (e.g. a one-off cross-origin dev/test tool).
	var corsOrigins []string
	if env == "local" {
		corsOrigins = []string{"http://localhost:*", "http://127.0.0.1:*"}
	}
	extraOrigins := splitCSV(os.Getenv("CORS_ALLOWED_ORIGINS"))
	for _, o := range extraOrigins {
		if err := checkOrigin(env, "CORS_ALLOWED_ORIGINS", o); err != nil {
			return Config{}, err
		}
	}
	corsOrigins = append(corsOrigins, extraOrigins...)

	billingWebhook, err := loadBillingWebhook(env)
	if err != nil {
		return Config{}, err
	}
	billingSandbox, err := loadBillingSandbox(env)
	if err != nil {
		return Config{}, err
	}
	billingDevPlus, err := loadBillingDevPlus(env)
	if err != nil {
		return Config{}, err
	}
	return Config{
		BillingSandbox:               billingSandbox,
		BillingDevPlusUIDs:           billingDevPlus,
		BillingWebhook:               billingWebhook,
		Port:                         getenv("PORT", portDefault),
		ProjectID:                    projectID,
		Env:                          env,
		Degraded:                     deployment.degraded,
		AppCheck:                     deployment.appCheck,
		CursorHMACKey:                []byte(deployment.cursorKey),
		RateLimit:                    rl,
		Quota:                        q,
		Scheduled:                    scheduled,
		Suggestions:                  suggestions,
		Privacy:                      privacy,
		Messaging:                    messaging,
		ClientFloors:                 clientFloors,
		Lists:                        lists,
		Communities:                  communities,
		Beacons:                      beacons,
		Location:                     location,
		Search:                       search,
		Composer:                     composer,
		HandleChangeCooldown:         handleCooldown,
		ShutdownTimeout:              shutdownTimeout,
		CacheTTL:                     cacheTTL,
		CachePostsEntries:            cachePostsEntries,
		CacheAuthorRecentEntries:     cacheAuthorRecentEntries,
		TimelineTokenTTL:             timelineTokenTTL,
		TimelineSettleWindow:         timelineSettleWindow,
		TimelineMaxChunkReads:        timelineMaxChunkReads,
		InternalOIDCAudience:         identity.audience,
		InternalOIDCAllowedEmails:    identity.allowedEmails,
		CORSAllowedOrigins:           corsOrigins,
		TrustedProxyHops:             trustedProxyHops,
		FeatureGraph:                 featureGraph,
		FeaturePosts:                 featurePosts,
		AuthEmulator:                 identity.emulator,
		FeatureAccountLifecycle:      featureAccountLifecycle,
		FeatureReports:               featureReports,
		FeatureReportIntegrity:       featureReportIntegrity,
		FeatureAccountRisk:           featureAccountRisk,
		FeatureContentChallenges:     featureContentChallenges,
		FeatureEthicalEngagement:     featureEthicalEngagement,
		FeatureEngagement:            featureEngagement,
		FeatureQuotes:                featureQuotes,
		FeatureContentDisclosure:     featureContentDisclosure,
		FeatureContentLabels:         featureContentLabels,
		FeatureFeedExplainer:         featureFeedExplainer,
		FeatureTransparentReplies:    featureTransparentReplies,
		FeatureReplyAudience:         featureReplyAudience,
		FeatureScheduledPosts:        featureScheduledPosts,
		FeatureBookmarks:             featureBookmarks,
		FeatureMessaging:             featureMessaging,
		FeatureLists:                 featureLists,
		FeatureCommunities:           featureCommunities,
		FeatureCommunityMemberSearch: featureCommunityMemberSearch,
		FeatureBeacons:               featureBeacons,
		FeaturePostBeaconEmbed:       featurePostBeaconEmbed,
		FeatureChatSharedPlans:       featureChatSharedPlans,
		FeatureDMPostShare:           featureDMPostShare,
		FeatureDMShareCheck:          featureDMShareCheck,
		FeatureShareCount:            featureShareCount,
		FeatureHandleSuggestions:     featureHandleSuggestions,
		FeatureListFollows:           featureListFollows,
		FeatureListSuggestions:       featureListSuggestions,
		FeatureBookmarkHistory:       featureBookmarkHistory,
		FeatureArticleImages:         featureArticleImages,
		FeatureExportZip:             featureExportZip,
		FeatureMessageSearch:         featureMessageSearch,
		FeatureSearchLists:           featureSearchLists,
		FeatureSearchFilters:         featureSearchFilters,
		FeatureLocation:              featureLocation,
		FeatureDMSuggestions:         featureDMSuggestions,
		FeatureE2EEDM:                featureE2EEDM,
		FeatureDeviceSignOut:         featureDeviceSignOut,
		FeatureSignInMethods:         featureSignInMethods,
		FeatureSignInQuarantine:      featureSignInQuarantine,
		SignInQuarantineMode:         signInQuarantineMode,
		AuthRevocationCheck:          authRevocationCheck,
		FeatureE2EERequired:          featureE2EERequired,
		FeatureE2EEClaim:             featureE2EEClaim,
		FeaturePostViews:             featurePostViews,
		FeatureCreatorInsights:       featureCreatorInsights,
		CreatorInsightsStatsSince:    creatorInsightsStatsSince,
		PostViewsPublicThreshold:     int64(postViewsPublicThreshold),
		HotCounterThreshold:          int64(hotCounterThreshold),
		HotSocialCounterThreshold:    int64(hotSocialCounterThreshold),
		FeatureBeaconQuickJoin:       featureBeaconQuickJoin,
		FeatureReadReceipts:          featureReadReceipts,
		FeatureProfileExtras:         featureProfileExtras,
		FeatureProfileTabs:           featureProfileTabs,
		FeatureLikesList:             featureLikesList,
		FeatureFollowSuggestions:     featureFollowSuggestions,
		FeaturePrivateAccounts:       featurePrivateAccounts,
		FeatureSearch:                featureSearch,
		FeatureTrends:                featureTrends,
		FeatureRankings:              featureRankings,
		FeatureWebPreview:            featureWebPreview,
		PublicWebOrigin:              publicWebOrigin,
		FeatureTrendingMedia:         featureTrendingMedia,
		FeatureTrendingPosts:         featureTrendingPosts,
		FeatureExploreFeed:           featureExploreFeed,
		FeatureGroups:                featureGroups,
		FeatureGroupsReset:           featureGroupsReset,
		FeatureGroupsOutbox:          featureGroupsOutbox,
		FeatureDMReplies:             featureDMReplies,
		FeatureKeyPrune:              featureKeyPrune,
		FeatureInboxOrganize:         featureInboxOrganize,
		FeatureAndroidPushPreview:    featureAndroidPushPreview,
		FeatureChatVoice:             featureChatVoice,
		FeatureChatFiles:             featureChatFiles,
		FeatureChatVideo:             featureChatVideo,
		FeatureLocalVoiceTranscribe:  featureLocalVoiceTranscribe,
		FeatureLocalVideoCaptions:    featureLocalVideoCaptions,
		FeatureLocalDictation:        featureLocalDictation,
		FeatureLocalTranslation:      featureLocalTranslation,
		FeatureMessageForward:        featureMessageForward,
		FeatureMessagePin:            featureMessagePin,
		FeatureTimerChoices:          featureTimerChoices,
		FeatureGroupsLarge:           featureGroupsLarge,
		FeatureHistoryTransfer:       featureHistoryTransfer,
		FeatureEncryptedBackup:       featureEncryptedBackup,
		FeatureChatMedia:             featureChatMedia,
		FeatureDeviceHold:            featureDeviceHold,
		FeatureKeysSignedWrites:      featureKeysSignedWrites,
		ChatMediaBucket:              getenv("CHAT_MEDIA_BUCKET", projectID+"-chat-media"),
		FeatureFullStory:             featureFullStory,
		FeatureStoryRewards:          featureStoryRewards,
		FeaturePlusSales:             featurePlusSales,
		FeaturePublicIDs:             featurePublicIDs,
		FeaturePolls:                 featurePolls,
		FeatureDrafts:                featureDrafts,
		FeatureGif:                   featureGif,
		FeatureShells:                featureShells,
		FeatureCrashReporting:        featureCrashReporting,
		FeatureAnalytics:             featureAnalytics,
		FeatureRemovedIDs:            featureRemovedIDs,
		FeatureProfileSnapshot:       featureProfileSnapshot,
		FeatureVerifiedTicks:         featureVerifiedTicks,
		FeatureReplies:               featureReplies,
		AccountDeleteReauthMaxAge:    reauthMaxAge,
		StaffReauthMaxAge:            staffReauthMaxAge,
		ExportBucket:                 getenv("EXPORT_BUCKET", projectID+"-exports"),
		ExportURLTTL:                 exportURLTTL,
		ExportRetention:              exportRetention,
		JobsTopic:                    getenv("JOBS_TOPIC", "jobs"),
		FeatureNotifications:         featureNotifications,
		FeatureDMPolicy:              featureDMPolicy,
		FeatureNotificationPrefs:     featureNotificationPrefs,
		NotificationsTopic:           getenv("NOTIFICATIONS_TOPIC", "notifications-fanout"),
		NotificationsDelivery:        notifDelivery,
		FeatureMedia:                 featureMedia,
		MediaUploadBucket:            getenv("MEDIA_UPLOAD_BUCKET", projectID+"-media-upload"),
		MediaBucket:                  mediaBucket,
		MediaPublicBaseURL:           mediaPublicBaseURL,
		VisionScreenThumb:            visionScreenThumb,
		VideoCaptions:                videoCaptions,
		RestrictedBlocksEngagement:   restrictedBlocksEngagement,
		GroupReadPositions:           groupReadPositions,
		RealtimeWS:                   realtimeWS,
		ProfileMediaRetire:           profileMediaRetire,
		MediaOrphanSweep:             mediaOrphanSweep,
		MediaScreenMode:              mediaScreenMode,
		MediaScreenURL:               mediaScreenURL,
		AuthIdentityAudit:            authIdentityAudit,
	}, nil
}
