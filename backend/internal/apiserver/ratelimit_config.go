package apiserver

import (
	"context"
	"time"

	"connectrpc.com/connect"

	articlesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	beaconsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1/beaconsv1connect"
	billingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1/billingv1connect"
	communitiesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	engagementv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	graphv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	identityv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	keysv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1/keysv1connect"
	listsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1/listsv1connect"
	locationv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/location/v1/locationv1connect"
	mediav1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	moderationv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	notificationsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
	postsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	rankingsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/rankings/v1/rankingsv1connect"
	searchv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1/searchv1connect"
	storiesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	timelinev1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1/timelinev1connect"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// idleBucketTTL is how long an idle per-key token bucket is kept before eviction.
const idleBucketTTL = 10 * time.Minute

// keysClaimsDailyName is the limit_name (RATE_LIMITED metadata["limit"]) of the ClaimKeyPackages daily cap.
const keysClaimsDailyName = "keys_claims_daily"

// messagesCommitsDailyName is the limit_name of the CommitConversation daily call cap (the per-conversation cap,
// "messages_commits_per_conversation_daily", and the reset cap, "messages_resets_daily", are the messaging service's).
const messagesCommitsDailyName = "messages_commits_daily"

// messagesShareChecksDailyName is the limit_name of the CheckPostShare daily call cap.
const messagesShareChecksDailyName = "messages_share_checks_daily"

// RateLimitConfig builds the post-auth rate-limit interceptor's config: per-minute buckets, the per-uid daily
// call caps. It is a function of
// cfg alone so the guard test (guard_test.go) can inspect exactly what Build wires.
func RateLimitConfig(cfg config.Config) ratelimit.Config {
	rlDefault := ratelimit.NewLimiter(cfg.RateLimit.PerUserPerMinute, idleBucketTTL)
	rlCheckHandle := ratelimit.NewLimiter(cfg.RateLimit.CheckHandlePerUserPerMinute, idleBucketTTL)
	// Accounts audit P2-7: the two handle writes (CreateProfile also calls Firebase Auth) get their own small bucket.
	rlHandleWrite := ratelimit.NewLimiter(cfg.RateLimit.HandleWritePerUserPerMinute, idleBucketTTL)
	// Premium audit P2-3: the billing RPCs (a status read can call RevenueCat) get their own small bucket.
	rlBilling := ratelimit.NewLimiter(cfg.RateLimit.BillingPerUserPerMinute, idleBucketTTL)
	rlIP := ratelimit.NewLimiter(cfg.RateLimit.PerIPPerMinute, idleBucketTTL)

	// Follow/Unfollow 30/min, Block/Unblock/Mute/Unmute 20/min, lists 20/min; GetRelationships
	// uses rlDefault (the 60/min default).
	rlGraphFollow := ratelimit.NewLimiter(cfg.RateLimit.GraphFollowPerMinute, idleBucketTTL)
	rlGraphBlock := ratelimit.NewLimiter(cfg.RateLimit.GraphBlockPerMinute, idleBucketTTL)
	rlGraphList := ratelimit.NewLimiter(cfg.RateLimit.GraphListPerMinute, idleBucketTTL)
	// M2: ONE shared cap across every graph mutation (same DailyCap type, one counter per uid): replays and
	// no-ops reserve no Firestore quota but still read 1-3 docs. See config.RateLimitConfig.GraphMutationsPerDay
	// for the default's math. Logged as limit_name "graph_mutation_daily".
	graphMutationDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.GraphMutationsPerDay)

	// Home 15/min (the existing RATE_LIMIT_TIMELINE_PER_MIN, default 15), user timeline 30/min, CreatePost 10/min,
	// DeletePost 20/min; GetPost uses rlDefault (60/min). Posts have no daily
	// bound (the daily posts quota was removed): only these per-minute buckets limit them.
	// Like every bucket here they are per instance (memory only), so a user spread over N instances gets up to N
	// times the rate. Accepted for timeline reads: the bucket guards an instance's own chunk-read budget, which is
	// per instance too, and the cost per user is bounded by the app's refresh backoff, not by this limit.
	// It is the same trade-off as every in-memory limiter here (no shared store at Stage 0; see ratelimit.DailyCap).
	rlHomeTimeline := ratelimit.NewLimiter(cfg.RateLimit.TimelinePerUserPerMinute, idleBucketTTL)
	rlUserTimeline := ratelimit.NewLimiter(cfg.RateLimit.UserTimelinePerMinute, idleBucketTTL)
	rlPostCreate := ratelimit.NewLimiter(cfg.RateLimit.PostCreatePerMinute, idleBucketTTL)
	rlPostDelete := ratelimit.NewLimiter(cfg.RateLimit.PostDeletePerMinute, idleBucketTTL)
	// SchedulePost and CancelScheduledPost share the CreatePost bucket (the SAME limiter, so one user's
	// creates, schedules and cancels draw on one 10/min budget; that bound is what limits schedule/cancel churn
	// across the instance-local limiter). ListScheduledPosts is a read: the 60/min default bucket.
	// PublishArticle creates a post, so it shares the CreatePost bucket too: an article post and a normal post draw on one
	// budget. UpdateArticle rewrites a published post's preview, so it draws on the same bucket. SaveArticle is NOT mapped: the editor autosaves after every pause in typing, and on the 10/min bucket
	// that would block posting; it stays on the default bucket with the other article calls.
	// ReportContent 5/min per user; the daily bound is the reports quota (20, 5 for new accounts).
	rlReport := ratelimit.NewLimiter(cfg.RateLimit.ReportPerMinute, idleBucketTTL)
	// Changes to the account itself (deletion, export, sessions, sign-in methods) share 10/min: each is one deliberate
	// tap, and several call Firebase Auth. Ending sessions and deletion need a recent sign-in besides.
	rlAccount := ratelimit.NewLimiter(10, idleBucketTTL)
	// A device registers for push once per start or token change. UnregisterDevice stays on the default bucket, so
	// nothing delays a sign-out.
	rlPushDevice := ratelimit.NewLimiter(20, idleBucketTTL)
	// A ticket opens one realtime connection.
	rlRealtimeTicket := ratelimit.NewLimiter(10, idleBucketTTL)

	// LikePost, UnlikePost, RepostPost and UndoRepost share one per-user bucket
	// (RATE_LIMIT_LIKES_PER_MIN, 30/min). They also share one daily cap, ENGAGEMENT_MUTATIONS_PER_DAY (default 1000;
	// 0 turns it off, see addEngagementDailyCap; Engagement audit E-07).
	rlEngagement := ratelimit.NewLimiter(cfg.RateLimit.LikesPerUserPerMinute, idleBucketTTL)

	// VotePoll has its own per-user bucket (RATE_LIMIT_POLL_VOTE_PER_MIN, 30/min per instance). The natural key admits one
	// vote per account per poll plus POLL_VOTE_CHANGES_MAX changes, so writes are bounded per poll, across the open polls
	// the account can see.
	rlPollVote := ratelimit.NewLimiter(cfg.RateLimit.PollVotePerUserPerMinute, idleBucketTTL)

	// RecordPostShare has its own per-user bucket (RATE_LIMIT_SHARES_PER_MIN, 20/min per instance) and a per-uid daily call
	// cap (SHARES_RECORDED_PER_DAY, 300, limit_name "shares_daily") counting every call. The client-reported share is
	// counted once per account per post (the postShares marker), so counter writes are bounded by the distinct posts an
	// account can see; the bucket and the cap bound the reads.
	rlShares := ratelimit.NewLimiter(cfg.RateLimit.SharesPerUserPerMinute, idleBucketTTL)
	sharesDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.SharesRecordedPerDay)

	// RecordImpressions has its own per-user bucket (RATE_LIMIT_IMPRESSIONS_PER_MIN, 6/min per instance) and a per-uid
	// daily call cap (IMPRESSIONS_RECORDED_PER_DAY, 500, limit_name "impressions_daily") counting every call. A call is at
	// most 50 ids (50 reads and 100 writes at worst); the (viewer, post, IST day) impression doc bounds the counted views.
	rlImpressions := ratelimit.NewLimiter(cfg.RateLimit.ImpressionsPerUserPerMinute, idleBucketTTL)
	impressionsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.ImpressionsRecordedPerDay)
	videoCaptionsDailyCap := ratelimit.NewDailyCap(videoCaptionsPerDay)

	// AddBookmark and RemoveBookmark share one per-user bucket (RATE_LIMIT_BOOKMARKS_PER_MIN, 30/min); ListBookmarks
	// has its own (RATE_LIMIT_BOOKMARKS_LIST_PER_MIN, 10/min). Adds are bounded by the
	// 1,000 cap and the shared bookmark_mutation_daily cap. DEGRADED_MODE=readonly rejects Add and Remove through
	// their idempotency level, with no list here.
	rlBookmarks := ratelimit.NewLimiter(cfg.RateLimit.BookmarksPerUserPerMinute, idleBucketTTL)
	rlBookmarksList := ratelimit.NewLimiter(cfg.RateLimit.BookmarksListPerUserPerMinute, idleBucketTTL)

	// ListSuggestedUsers (RATE_LIMIT_SUGGESTIONS_PER_MIN, 10/min), ListLikedPosts (RATE_LIMIT_LIKES_LIST_PER_MIN,
	// 10/min) and GetProfileRelationship (RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN, 60/min) each have their own per-user bucket;
	// the last, which ListCommonGround and ListSimilarUsers share, is not rlDefault so the header call cannot be starved by, or starve, the shared default. Tabs share the existing
	// GetUserTimeline bucket.
	rlSuggestions := ratelimit.NewLimiter(cfg.RateLimit.SuggestionsPerUserPerMinute, idleBucketTTL)
	rlLikesList := ratelimit.NewLimiter(cfg.RateLimit.LikesListPerUserPerMinute, idleBucketTTL)
	rlProfileRelationship := ratelimit.NewLimiter(cfg.RateLimit.ProfileRelationshipPerUserPerMinute, idleBucketTTL)
	// GetProfile has its own bucket (RATE_LIMIT_PROFILE_VIEW_PER_MIN, 60/min) and a daily cap (limit_name
	// "profile_view_daily", PROFILE_VIEWS_PER_DAY): without them it sat on the shared default with no daily bound,
	// about 86,000 profiles a day per account (profile audit P1-3).
	rlProfileView := ratelimit.NewLimiter(cfg.RateLimit.ProfileViewPerUserPerMinute, idleBucketTTL)
	profileViewDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.ProfileViewsPerDay)
	// SearchPeople (30/min) and SearchPosts (20/min) have their own per-user buckets; GetTrends uses the 60/min
	// default; SearchFollowing shares SearchPeople's. SearchPeople alone also has a daily cap (limit_name "search_people_daily", SEARCH_PEOPLE_CALLS_PER_DAY).
	rlSearchPeople := ratelimit.NewLimiter(cfg.RateLimit.SearchPeoplePerUserPerMinute, idleBucketTTL)
	// ExploreFeed shares this bucket.
	rlSearchPosts := ratelimit.NewLimiter(cfg.RateLimit.SearchPostsPerUserPerMinute, idleBucketTTL)
	// SearchLists and SearchCommunities share one bucket (RATE_LIMIT_SEARCH_DIRECTORY_PER_MIN, 20/min); no daily cap.
	rlSearchDirectory := ratelimit.NewLimiter(cfg.RateLimit.SearchDirectoryPerUserPerMinute, idleBucketTTL)
	searchPeopleDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.SearchPeopleCallsPerDay)
	// ListFollowers and ListFollowing share ONE daily cap (limit_name "follow_list_daily", FOLLOW_LIST_CALLS_PER_DAY); the
	// blocked, muted and follow-request lists are only held by the graph list bucket.
	followListDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.FollowListCallsPerDay)
	// RespondToFollowRequest has its own per-user bucket (RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN, 60/min per
	// instance). ListFollowRequests shares the graph list bucket (20/min).
	// Responses need no quota (the pending requests bound them).
	rlFollowRequestsRespond := ratelimit.NewLimiter(cfg.RateLimit.FollowRequestsRespondPerUserPerMinute, idleBucketTTL)
	// L-4: UpdateProfile had only the 60/min default bucket and rewrote the whole users document on every call, so a
	// save loop was unbounded. Its own per-uid
	// daily call cap, limit_name "profile_update_daily" (PROFILE_UPDATES_PER_DAY, default 100; see
	// config.RateLimitConfig.ProfileUpdatesPerDay for the math). It counts every call, including a no-op one.
	profileUpdateDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.ProfileUpdatesPerDay)
	// Accounts audit P2-9: RequestAccountExport per day (each export reads the caller's whole data set).
	accountExportsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.AccountExportsPerDay)
	// M-1: ONE shared daily call cap over AddBookmark + RemoveBookmark (same DailyCap type, one counter per uid): an
	// already bookmarked Add and a Remove of a missing bookmark reserve no quota but still store an idempotency doc, so the per-minute
	// bucket alone left them unbounded. See config.RateLimitConfig.BookmarkMutationsPerDay for the default's math. Logged as limit_name "bookmark_mutation_daily". ListBookmarks is a read and has no daily cap.
	bookmarkMutationDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.BookmarkMutationsPerDay)
	// MarkNotInterested (an idempotent one-document write, like AddBookmark) shares the bookmarks per-minute bucket
	// (rlBookmarks, RATE_LIMIT_BOOKMARKS_PER_MIN, 30/min) and has its own per-uid daily call cap, limit_name
	// "explore_hidden_daily" (EXPLORE_HIDDEN_PER_DAY, default 300), counting every call, a repeat hide included.
	exploreHiddenDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.ExploreHiddenPerDay)
	// Full Story (Full Story audit P2-3): AddStoryNode, VoteStoryNode and ReportStoryNode each have a per-uid daily call
	// cap on top of their per-minute buckets (an add follows its source link and may look up its domain).
	storyAddDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.StoryNodesAddedPerDay)
	storyVoteDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.StoryVotesPerDay)
	storyReportDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.StoryReportsPerDay)
	// UpdateNotificationPrefs (a full rewrite of users/{uid}/settings/notifications) keeps the default per-minute bucket and
	// has its own per-uid daily call cap, limit_name "notification_prefs_update_daily" (NOTIFICATION_PREFS_UPDATES_PER_DAY,
	// default 100), counting every call. GetNotificationPrefs is a read and has no daily cap.
	notificationPrefsUpdateDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.NotificationPrefsUpdatesPerDay)

	// SendMessage has its own per-user bucket (RATE_LIMIT_MESSAGES_SEND_PER_MIN, 20/min per instance) and a per-uid
	// daily call cap (MESSAGES_SENDS_PER_DAY, limit_name "messages_daily"); ListConversations and ListMessages share one read
	// bucket (RATE_LIMIT_MESSAGES_READ_PER_MIN, 30/min per instance). MarkConversationRead, AcceptMessageRequest and
	// DeleteConversation use the default bucket and, since then (security review M-1),
	// a daily call cap each: MarkConversationRead alone (MESSAGES_MARK_READ_PER_DAY, "messages_mark_read_daily": it writes the
	// caller's entry on every call, repeats included) and ONE shared cap over Accept + Delete (MESSAGES_MUTATIONS_PER_DAY,
	// "messages_mutation_daily", the graph_mutation_daily shape). The new-account tier of the send cap
	// (Messaging.NewAccountSendsPerDay) is applied by the send service, because a DailyCap holds one number per procedure.
	rlMessagesSend := ratelimit.NewLimiter(cfg.RateLimit.MessagesSendPerUserPerMinute, idleBucketTTL)
	rlMessagesRead := ratelimit.NewLimiter(cfg.RateLimit.MessagesReadPerUserPerMinute, idleBucketTTL)
	// ListMessageSuggestions (F30) has its own bucket (RATE_LIMIT_DM_SUGGESTIONS_PER_MIN, 10/min); no daily cap (a read).
	rlDMSuggestions := ratelimit.NewLimiter(cfg.RateLimit.DMSuggestionsPerUserPerMinute, idleBucketTTL)
	messagesDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.MessagesSendsPerDay)
	// Encrypted control messages (delete, receipt, timer, edit, reaction) on SendMessage and SendGroupMessage draw on their
	// own cap (MESSAGES_CONTROL_PER_DAY, "messages_control_daily") instead of messages_daily (audit P1-1).
	messagesControl := &ratelimit.NamedDailyCap{Name: messagesControlDailyName, Cap: ratelimit.NewDailyCap(cfg.RateLimit.MessagesControlPerDay)}
	messagesMarkReadDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.MessagesMarkReadPerDay)
	messagesMutationDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.MessagesMutationsPerDay)
	// CheckPostShare (a read that answers a share's verdict without a recipient) has its own bucket
	// (RATE_LIMIT_MESSAGES_SHARE_CHECK_PER_MIN, 10/min per instance), so checks never drain the send bucket, and its own
	// per-uid daily call cap (MESSAGES_SHARE_CHECKS_PER_DAY, 300, limit_name "messages_share_checks_daily").
	rlMessagesShareCheck := ratelimit.NewLimiter(cfg.RateLimit.MessagesShareCheckPerUserPerMinute, idleBucketTTL)
	messagesShareChecksDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.MessagesShareChecksPerDay)
	// Encrypted conversations: CommitConversation has its own bucket (RATE_LIMIT_MESSAGES_COMMIT_PER_MIN, 20/min per instance)
	// and the per-uid daily call cap "messages_commits_daily" (MESSAGES_COMMITS_PER_DAY, 500), which every call draws on, a
	// reset and a recognised retry included. The per-(uid, conversation) cap "messages_commits_per_conversation_daily"
	// (MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY, 20) and the reset cap "messages_resets_daily" (MESSAGES_RESETS_PER_DAY, 10)
	// are drawn on by the messaging service (they need the request's conversation id and reset field), after the flag and the
	// request's form, so a reset counts against all three. The five sync RPCs
	// (ListConversationCommits, ListEpochMessages, ListWelcomes, AckWelcomes, ListMessageTombstones) share ONE bucket
	// (RATE_LIMIT_MESSAGES_SYNC_PER_MIN, 60/min); no daily cap (AckWelcomes only deletes the caller's own welcomes).
	rlMessagesCommit := ratelimit.NewLimiter(cfg.RateLimit.MessagesCommitPerUserPerMinute, idleBucketTTL)
	rlMessagesSync := ratelimit.NewLimiter(cfg.RateLimit.MessagesSyncPerUserPerMinute, idleBucketTTL)
	messagesCommitsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.MessagesCommitsPerDay)

	// ListNotifications has its own per-user bucket (RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN, 30/min per instance), the
	// read-bucket norm; it used to fall back to the 60/min default. One call reads up to 50 rows and, for a caller whose
	// blockedBy overflowed, asks graph about up to 100 actors; the client refreshes every 60 s and pages 20 rows at a time.
	// The other NotificationService RPCs stay on the default bucket.
	rlNotificationsList := ratelimit.NewLimiter(cfg.RateLimit.NotificationsListPerUserPerMinute, idleBucketTTL)

	// GetMe has its own per-user bucket (RATE_LIMIT_GET_ME_PER_MIN, 60/min per instance, the old shared value); it used to
	// fall back to the 60/min default (audit follow-up L1). A cache miss costs up to about 100 reads for the unread badge
	// of a caller with any block or mute, and the notifications fan-out's ForgetUnread forces misses (below the badge cap; a capped badge stays cached); the bucket bounds
	// that cost without letting GetMe drain, or be drained by, the shared default. No daily cap (a read).
	rlGetMe := ratelimit.NewLimiter(cfg.RateLimit.GetMePerUserPerMinute, idleBucketTTL)

	// GetCreatorInsights (F2) has its own per-user bucket (RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN, 10/min per instance): one
	// call reads 56 days of dailyStats shards (up to 224 docs) and runs a 5-post query; the Creator Studio screen calls it on open and on
	// refresh. No daily cap (a read).
	rlCreatorInsights := ratelimit.NewLimiter(cfg.RateLimit.CreatorInsightsPerUserPerMinute, idleBucketTTL)

	// The six list mutations (CreateList, UpdateList, DeleteList, AddListMember, RemoveListMember and the timeline module's
	// SetHomeTabs) share one per-user bucket (RATE_LIMIT_LISTS_WRITE_PER_MIN, 30/min per instance). GetList,
	// ListUserLists and ListListMembers share a read bucket (RATE_LIMIT_LISTS_READ_PER_MIN, 30/min); GetListTimeline has its own
	// (RATE_LIMIT_LIST_TIMELINE_PER_MIN, 12/min), because tabs switch quickly; Home has its own 15/min bucket (RATE_LIMIT_TIMELINE_PER_MIN).
	rlListsWrite := ratelimit.NewLimiter(cfg.RateLimit.ListsWritePerUserPerMinute, idleBucketTTL)
	rlListsRead := ratelimit.NewLimiter(cfg.RateLimit.ListsReadPerUserPerMinute, idleBucketTTL)
	rlListTimeline := ratelimit.NewLimiter(cfg.RateLimit.ListTimelinePerUserPerMinute, idleBucketTTL)

	// Beacons: CreateBeacon, UpdateBeacon and CancelBeacon share one per-user bucket (RATE_LIMIT_BEACONS_WRITE_PER_MIN,
	// 10/min per instance); the participation RPCs, CheckInBeacon and SetBeaconSaved share another (RATE_LIMIT_BEACONS_ACTION_PER_MIN, 20/min); the
	// nine reads (Get, ListBeacons, ListMyBeacons, ListParticipants, ListSharedBeacons, ListNearbyBeacons,
	// ListAreaPlanCounts, ListHostedBeacons, ListSavedBeacons) a third (RATE_LIMIT_BEACONS_READ_PER_MIN, 30/min). CreateBeacon carries the in-memory daily cap
	// BEACONS_CREATED_PER_DAY (limit_name "beacons_created_daily") and CancelBeacon its own, BEACONS_CANCELLED_PER_DAY
	// (limit_name "beacons_cancelled_daily", R24: the cancellation notices are exempt from the notification recipient
	// cap, so this bounds them). All of them are mapped now so PR 3 touches no rate limits.
	rlBeaconsWrite := ratelimit.NewLimiter(cfg.RateLimit.BeaconsWritePerUserPerMinute, idleBucketTTL)
	rlBeaconsAction := ratelimit.NewLimiter(cfg.RateLimit.BeaconsActionPerUserPerMinute, idleBucketTTL)
	rlBeaconsRead := ratelimit.NewLimiter(cfg.RateLimit.BeaconsReadPerUserPerMinute, idleBucketTTL)
	beaconsCreatedDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.BeaconsCreatedPerDay)
	beaconsCancelledDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.BeaconsCancelledPerDay)

	// Location: GetLocationSettings and ListAreas share a read bucket (RATE_LIMIT_LOCATION_READ_PER_MIN, 30/min per
	// instance); SetArea has a write bucket (RATE_LIMIT_LOCATION_WRITE_PER_MIN, 6/min) and ClearArea its own
	// (RATE_LIMIT_LOCATION_CLEAR_PER_MIN, 30/min), so a burst of SetArea never delays a withdrawal. No in-memory daily
	// cap: the consent cap (LOCATION_CONSENT_CHANGES_PER_DAY) and the area change cap (LOCATION_AREA_CHANGES_PER_DAY) are
	// persisted and checked inside the SetArea transaction.
	rlLocationRead := ratelimit.NewLimiter(cfg.RateLimit.LocationReadPerUserPerMinute, idleBucketTTL)
	rlLocationWrite := ratelimit.NewLimiter(cfg.RateLimit.LocationWritePerUserPerMinute, idleBucketTTL)
	rlLocationClear := ratelimit.NewLimiter(cfg.RateLimit.LocationClearPerUserPerMinute, idleBucketTTL)
	// Rankings: RecordContentSignal 120/min + 1000/day, SetRankingRegion 6/min + 10/day. GetLeaderboard and
	// GetCreatorBreakdown keep the default bucket; ClearRankingRegion (withdrawal) too, so nothing delays leaving.
	rlRankingsSignals := ratelimit.NewLimiter(cfg.RateLimit.RankingsSignalsPerUserPerMinute, idleBucketTTL)
	rlRankingsRegion := ratelimit.NewLimiter(cfg.RateLimit.RankingsRegionWritePerUserPerMinute, idleBucketTTL)
	rankingsSignalsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.RankingsSignalsPerDay)
	rankingsRegionDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.RankingsRegionChangesPerDay)

	// Key directory (KeyService): RegisterKeyDevice, RemoveKeyDevice and UploadKeyPackages share a write bucket
	// (RATE_LIMIT_KEYS_WRITE_PER_MIN, 20/min per instance); ListMyKeyDevices and GetKeyDevices share a read bucket
	// (RATE_LIMIT_KEYS_READ_PER_MIN, 60/min); ClaimKeyPackages has its own (RATE_LIMIT_KEYS_CLAIM_PER_MIN, 70/min: one claim per person of a new group) and the
	// per-uid daily cap "keys_claims_daily" (KEYS_CLAIMS_PER_DAY, 300), because each claim consumes other users' one-time
	// key packages. The per-(caller, target) cap "keys_claims_per_target_daily" (KEYS_CLAIMS_PER_TARGET_PER_DAY, 20) is
	// drawn on by the keys service, not here (the interceptor cannot see the target).
	rlKeysWrite := ratelimit.NewLimiter(cfg.RateLimit.KeysWritePerUserPerMinute, idleBucketTTL)
	rlKeysRead := ratelimit.NewLimiter(cfg.RateLimit.KeysReadPerUserPerMinute, idleBucketTTL)
	rlKeysClaim := ratelimit.NewLimiter(cfg.RateLimit.KeysClaimPerUserPerMinute, idleBucketTTL)
	keysClaimsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.KeysClaimsPerDay)

	// The nine community mutations (CreateCommunity, UpdateCommunity, JoinCommunity, LeaveCommunity,
	// HideCommunityPost, RestoreCommunityPost, SetMemberRole, SetCommunityPin, DecideCommunityPost) share one per-user bucket
	// (RATE_LIMIT_COMMUNITIES_WRITE_PER_MIN, 20/min per instance). HideCommunityPost, SetMemberRole (bans go through it), SetCommunityPin
	// and DecideCommunityPost also share one per-uid daily cap, limit_name
	// "community_mod_actions_daily" (COMMUNITY_MOD_ACTIONS_PER_DAY, 200 per actor); RestoreCommunityPost is left uncapped so an
	// owner can always undo hidden posts. GetCommunity, ListCommunities, ListMyCommunities,
	// ListCommunityMembers, ListModerationLog and ListPendingCommunityPosts share a read bucket (RATE_LIMIT_COMMUNITIES_READ_PER_MIN, 30/min);
	// GetCommunityTimeline has its own (RATE_LIMIT_COMMUNITY_TIMELINE_PER_MIN, 12/min).
	// The uid|cid cap "community_posts_per_community_daily" is drawn on by the posts gate, not here.
	rlCommunitiesWrite := ratelimit.NewLimiter(cfg.RateLimit.CommunitiesWritePerUserPerMinute, idleBucketTTL)
	rlCommunitiesRead := ratelimit.NewLimiter(cfg.RateLimit.CommunitiesReadPerUserPerMinute, idleBucketTTL)
	rlCommunityTimeline := ratelimit.NewLimiter(cfg.RateLimit.CommunityTimelinePerUserPerMinute, idleBucketTTL)
	communityModActionsDailyCap := ratelimit.NewDailyCap(cfg.RateLimit.CommunityModActionsPerDay)

	// CreateUpload keeps the CreatePost rate (a post with images is two media calls plus one CreatePost). Vision spend is
	// bounded by the per-uid units cap and the Vision project's request quota.
	rlMedia := ratelimit.NewLimiter(cfg.RateLimit.PostCreatePerMinute, idleBucketTTL)
	// FinalizeUpload has its own bucket, RATE_LIMIT_MEDIA_FINALIZE_PER_MIN, so client retries cannot starve new
	// uploads and the reverse. The per-uid Vision-units daily cap (media_vision_units_daily) lives in the media service, counted before the claim.
	rlMediaFinalize := ratelimit.NewLimiter(cfg.RateLimit.MediaFinalizePerMinute, idleBucketTTL)
	rlVideoCaptions := ratelimit.NewLimiter(8, idleBucketTTL)

	rlc := ratelimit.Config{
		Default: rlDefault,
		PerProcedure: map[string]*ratelimit.Limiter{
			timelinev1connect.TimelineServiceGetHomeTimelineProcedure:  rlHomeTimeline,
			timelinev1connect.TimelineServiceGetUserTimelineProcedure:  rlUserTimeline,
			postsv1connect.PostServiceCreatePostProcedure:              rlPostCreate,
			postsv1connect.PostServiceDeletePostProcedure:              rlPostDelete,
			postsv1connect.PostServiceSchedulePostProcedure:            rlPostCreate,
			postsv1connect.PostServiceCancelScheduledPostProcedure:     rlPostCreate,
			postsv1connect.PostServicePublishScheduledPostNowProcedure: rlPostCreate,
			postsv1connect.PostServiceUpdateScheduledPostProcedure:     rlPostCreate,
			articlesv1connect.ArticleServicePublishArticleProcedure:    rlPostCreate,
			articlesv1connect.ArticleServiceUpdateArticleProcedure:     rlPostCreate,
			// Full Story: adding context shares the CreatePost budget, a vote the likes bucket, a report the report bucket;
			// GetStory, GetContributorStats, ListMyStoryNodes and ListNotesToRate are reads on the default bucket, and an open of a
			// timeline (RecordStoryRead) shares the impressions bucket.
			storiesv1connect.StoryServiceAddStoryNodeProcedure:                      rlPostCreate,
			storiesv1connect.StoryServiceVoteStoryNodeProcedure:                     rlEngagement,
			storiesv1connect.StoryServiceReportStoryNodeProcedure:                   rlReport,
			storiesv1connect.StoryServiceRecordStoryReadProcedure:                   rlImpressions,
			moderationv1connect.ModerationServiceReportContentProcedure:             rlReport,
			engagementv1connect.EngagementServiceLikePostProcedure:                  rlEngagement,
			engagementv1connect.EngagementServiceUnlikePostProcedure:                rlEngagement,
			engagementv1connect.EngagementServiceRepostPostProcedure:                rlEngagement,
			engagementv1connect.EngagementServiceUndoRepostProcedure:                rlEngagement,
			engagementv1connect.EngagementServiceVotePollProcedure:                  rlPollVote,
			engagementv1connect.EngagementServiceRecordPostShareProcedure:           rlShares,
			engagementv1connect.EngagementServiceRecordImpressionsProcedure:         rlImpressions,
			engagementv1connect.EngagementServiceAddBookmarkProcedure:               rlBookmarks,
			engagementv1connect.EngagementServiceRemoveBookmarkProcedure:            rlBookmarks,
			engagementv1connect.EngagementServiceListBookmarksProcedure:             rlBookmarksList,
			engagementv1connect.EngagementServiceListLikedPostsProcedure:            rlLikesList,
			mediav1connect.MediaServiceCreateUploadProcedure:                        rlMedia,
			mediav1connect.MediaServiceFinalizeUploadProcedure:                      rlMediaFinalize,
			mediav1connect.MediaServiceTranscribeVideoAudioProcedure:                rlVideoCaptions,
			identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure:       rlCheckHandle,
			identityv1connect.IdentityServiceSuggestHandlesProcedure:                rlCheckHandle,
			identityv1connect.IdentityServiceCreateProfileProcedure:                 rlHandleWrite,
			identityv1connect.IdentityServiceChangeHandleProcedure:                  rlHandleWrite,
			identityv1connect.IdentityServiceDeleteAccountProcedure:                 rlAccount,
			identityv1connect.IdentityServiceRequestAccountExportProcedure:          rlAccount,
			identityv1connect.IdentityServiceEndOtherSessionsProcedure:              rlAccount,
			identityv1connect.IdentityServiceEndSessionProcedure:                    rlAccount,
			identityv1connect.IdentityServiceConfirmSignInMethodsProcedure:          rlAccount,
			identityv1connect.IdentityServiceRemoveSignInMethodProcedure:            rlAccount,
			notificationsv1connect.NotificationServiceRegisterDeviceProcedure:       rlPushDevice,
			messagingv1connect.MessagingServiceCreateRealtimeTicketProcedure:        rlRealtimeTicket,
			moderationv1connect.ChallengeServiceCreateChallengeProcedure:            rlReport,
			moderationv1connect.ChallengeServiceRespondToChallengeProcedure:         rlReport,
			moderationv1connect.ChallengeServiceVoteChallengeProcedure:              rlEngagement,
			billingv1connect.BillingServiceGetMySubscriptionProcedure:               rlBilling,
			billingv1connect.BillingServiceGetAvailablePlansProcedure:               rlBilling,
			billingv1connect.BillingServiceEnsureBillingIdentityProcedure:           rlBilling,
			identityv1connect.IdentityServiceGetMeProcedure:                         rlGetMe,
			identityv1connect.IdentityServiceGetProfileProcedure:                    rlProfileView,
			identityv1connect.IdentityServiceGetCreatorInsightsProcedure:            rlCreatorInsights,
			graphv1connect.GraphServiceFollowProcedure:                              rlGraphFollow,
			graphv1connect.GraphServiceUnfollowProcedure:                            rlGraphFollow,
			graphv1connect.GraphServiceBlockProcedure:                               rlGraphBlock,
			graphv1connect.GraphServiceUnblockProcedure:                             rlGraphBlock,
			graphv1connect.GraphServiceMuteProcedure:                                rlGraphBlock,
			graphv1connect.GraphServiceUnmuteProcedure:                              rlGraphBlock,
			graphv1connect.GraphServiceListFollowersProcedure:                       rlGraphList,
			graphv1connect.GraphServiceListFollowingProcedure:                       rlGraphList,
			graphv1connect.GraphServiceListMutualsProcedure:                         rlGraphList,
			graphv1connect.GraphServiceListBlockedUsersProcedure:                    rlGraphList,
			graphv1connect.GraphServiceListMutedUsersProcedure:                      rlGraphList,
			graphv1connect.GraphServiceListFollowRequestsProcedure:                  rlGraphList,
			graphv1connect.GraphServiceRespondToFollowRequestProcedure:              rlFollowRequestsRespond,
			graphv1connect.GraphServiceGetProfileRelationshipProcedure:              rlProfileRelationship,
			graphv1connect.GraphServiceListCommonGroundProcedure:                    rlProfileRelationship,
			graphv1connect.GraphServiceListSuggestedUsersProcedure:                  rlSuggestions,
			graphv1connect.GraphServiceListSimilarUsersProcedure:                    rlProfileRelationship,
			graphv1connect.GraphServiceSearchFollowingProcedure:                     rlSearchPeople,
			searchv1connect.SearchServiceSearchPeopleProcedure:                      rlSearchPeople,
			searchv1connect.SearchServiceSearchPostsProcedure:                       rlSearchPosts,
			searchv1connect.SearchServiceExploreMediaProcedure:                      rlSearchPosts,
			searchv1connect.SearchServiceExplorePostsProcedure:                      rlSearchPosts,
			searchv1connect.SearchServiceExploreFeedProcedure:                       rlSearchPosts,
			searchv1connect.SearchServiceMarkNotInterestedProcedure:                 rlBookmarks,
			searchv1connect.SearchServiceSearchListsProcedure:                       rlSearchDirectory,
			searchv1connect.SearchServiceSearchCommunitiesProcedure:                 rlSearchDirectory,
			messagingv1connect.MessagingServiceSendMessageProcedure:                 rlMessagesSend,
			messagingv1connect.MessagingServiceListConversationsProcedure:           rlMessagesRead,
			messagingv1connect.MessagingServiceListMessagesProcedure:                rlMessagesRead,
			messagingv1connect.MessagingServiceSendGroupMessageProcedure:            rlMessagesSend,
			messagingv1connect.MessagingServiceListGroupsProcedure:                  rlMessagesRead,
			messagingv1connect.MessagingServiceGetGroupProcedure:                    rlMessagesRead,
			messagingv1connect.MessagingServiceListGroupMessagesProcedure:           rlMessagesRead,
			messagingv1connect.MessagingServiceCommitGroupProcedure:                 rlMessagesCommit,
			messagingv1connect.MessagingServiceRejoinGroupProcedure:                 rlMessagesCommit,
			messagingv1connect.MessagingServiceResetGroupEncryptionProcedure:        rlMessagesCommit,
			messagingv1connect.MessagingServiceGetChatMediaDownloadProcedure:        rlMessagesRead,
			messagingv1connect.MessagingServiceListArchivesProcedure:                rlMessagesRead,
			messagingv1connect.MessagingServiceListBackupsProcedure:                 rlMessagesRead,
			messagingv1connect.MessagingServiceGetArchiveDownloadProcedure:          rlMessagesRead,
			messagingv1connect.MessagingServiceListGroupCommitsProcedure:            rlMessagesSync,
			messagingv1connect.MessagingServiceListGroupWelcomesProcedure:           rlMessagesSync,
			messagingv1connect.MessagingServiceAckGroupWelcomesProcedure:            rlMessagesSync,
			messagingv1connect.MessagingServiceListMessageSuggestionsProcedure:      rlDMSuggestions,
			messagingv1connect.MessagingServiceCheckPostShareProcedure:              rlMessagesShareCheck,
			messagingv1connect.MessagingServiceCommitConversationProcedure:          rlMessagesCommit,
			messagingv1connect.MessagingServiceListConversationCommitsProcedure:     rlMessagesSync,
			messagingv1connect.MessagingServiceListEpochMessagesProcedure:           rlMessagesSync,
			messagingv1connect.MessagingServiceListWelcomesProcedure:                rlMessagesSync,
			messagingv1connect.MessagingServiceAckWelcomesProcedure:                 rlMessagesSync,
			messagingv1connect.MessagingServiceListMessageTombstonesProcedure:       rlMessagesSync,
			notificationsv1connect.NotificationServiceListNotificationsProcedure:    rlNotificationsList,
			listsv1connect.ListServiceCreateListProcedure:                           rlListsWrite,
			listsv1connect.ListServiceUpdateListProcedure:                           rlListsWrite,
			listsv1connect.ListServiceDeleteListProcedure:                           rlListsWrite,
			listsv1connect.ListServiceAddListMemberProcedure:                        rlListsWrite,
			listsv1connect.ListServiceRemoveListMemberProcedure:                     rlListsWrite,
			listsv1connect.ListServiceFollowListProcedure:                           rlListsWrite,
			listsv1connect.ListServiceUnfollowListProcedure:                         rlListsWrite,
			timelinev1connect.TimelineServiceSetHomeTabsProcedure:                   rlListsWrite,
			listsv1connect.ListServiceGetListProcedure:                              rlListsRead,
			listsv1connect.ListServiceListUserListsProcedure:                        rlListsRead,
			listsv1connect.ListServiceListListMembersProcedure:                      rlListsRead,
			listsv1connect.ListServiceListFollowedListsProcedure:                    rlListsRead,
			listsv1connect.ListServiceDiscoverListsProcedure:                        rlListsRead,
			listsv1connect.ListServiceListSuggestedMembersProcedure:                 rlListsRead,
			timelinev1connect.TimelineServiceGetListTimelineProcedure:               rlListTimeline,
			communitiesv1connect.CommunityServiceCreateCommunityProcedure:           rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceUpdateCommunityProcedure:           rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceJoinCommunityProcedure:             rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceLeaveCommunityProcedure:            rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceHideCommunityPostProcedure:         rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceRestoreCommunityPostProcedure:      rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceSetMemberRoleProcedure:             rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceSetCommunityPinProcedure:           rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceDecideCommunityPostProcedure:       rlCommunitiesWrite,
			communitiesv1connect.CommunityServiceGetCommunityProcedure:              rlCommunitiesRead,
			communitiesv1connect.CommunityServiceListCommunitiesProcedure:           rlCommunitiesRead,
			communitiesv1connect.CommunityServiceListMyCommunitiesProcedure:         rlCommunitiesRead,
			communitiesv1connect.CommunityServiceListCommunityMembersProcedure:      rlCommunitiesRead,
			communitiesv1connect.CommunityServiceSearchCommunityMembersProcedure:    rlCommunitiesRead,
			communitiesv1connect.CommunityServiceListModerationLogProcedure:         rlCommunitiesRead,
			communitiesv1connect.CommunityServiceListPendingCommunityPostsProcedure: rlCommunitiesRead,
			timelinev1connect.TimelineServiceGetCommunityTimelineProcedure:          rlCommunityTimeline,
			beaconsv1connect.BeaconServiceCreateBeaconProcedure:                     rlBeaconsWrite,
			beaconsv1connect.BeaconServiceUpdateBeaconProcedure:                     rlBeaconsWrite,
			beaconsv1connect.BeaconServiceCancelBeaconProcedure:                     rlBeaconsWrite,
			beaconsv1connect.BeaconServiceRequestToJoinProcedure:                    rlBeaconsAction,
			beaconsv1connect.BeaconServiceWithdrawJoinRequestProcedure:              rlBeaconsAction,
			beaconsv1connect.BeaconServiceRespondToJoinRequestProcedure:             rlBeaconsAction,
			beaconsv1connect.BeaconServiceLeaveBeaconProcedure:                      rlBeaconsAction,
			beaconsv1connect.BeaconServiceCheckInBeaconProcedure:                    rlBeaconsAction,
			beaconsv1connect.BeaconServiceSetBeaconSavedProcedure:                   rlBeaconsAction,
			beaconsv1connect.BeaconServiceRemoveParticipantProcedure:                rlBeaconsAction,
			beaconsv1connect.BeaconServiceGetBeaconProcedure:                        rlBeaconsRead,
			beaconsv1connect.BeaconServiceListBeaconsProcedure:                      rlBeaconsRead,
			beaconsv1connect.BeaconServiceListMyBeaconsProcedure:                    rlBeaconsRead,
			beaconsv1connect.BeaconServiceListParticipantsProcedure:                 rlBeaconsRead,
			beaconsv1connect.BeaconServiceListSharedBeaconsProcedure:                rlBeaconsRead,
			beaconsv1connect.BeaconServiceListNearbyBeaconsProcedure:                rlBeaconsRead,
			beaconsv1connect.BeaconServiceListAreaPlanCountsProcedure:               rlBeaconsRead,
			beaconsv1connect.BeaconServiceListHostedBeaconsProcedure:                rlBeaconsRead,
			beaconsv1connect.BeaconServiceListSavedBeaconsProcedure:                 rlBeaconsRead,
			locationv1connect.LocationServiceGetLocationSettingsProcedure:           rlLocationRead,
			locationv1connect.LocationServiceListCountriesProcedure:                 rlLocationRead,
			locationv1connect.LocationServiceListRegionsProcedure:                   rlLocationRead,
			locationv1connect.LocationServiceListCitiesProcedure:                    rlLocationRead,
			locationv1connect.LocationServiceResolveLocationProcedure:               rlLocationRead,
			locationv1connect.LocationServiceSearchLocationsProcedure:               rlLocationRead,
			locationv1connect.LocationServiceListAreasProcedure:                     rlLocationRead,
			locationv1connect.LocationServiceSetAreaProcedure:                       rlLocationWrite,
			locationv1connect.LocationServiceClearAreaProcedure:                     rlLocationClear,
			rankingsv1connect.RankingServiceRecordContentSignalProcedure:            rlRankingsSignals,
			rankingsv1connect.RankingServiceSetRankingRegionProcedure:               rlRankingsRegion,
			keysv1connect.KeyServiceRegisterKeyDeviceProcedure:                      rlKeysWrite,
			keysv1connect.KeyServiceRemoveKeyDeviceProcedure:                        rlKeysWrite,
			keysv1connect.KeyServiceUploadKeyPackagesProcedure:                      rlKeysWrite,
			keysv1connect.KeyServiceListMyKeyDevicesProcedure:                       rlKeysRead,
			keysv1connect.KeyServiceListMyKeyPackagesProcedure:                      rlKeysRead,
			keysv1connect.KeyServiceGetKeyDevicesProcedure:                          rlKeysRead,
			keysv1connect.KeyServiceClaimKeyPackagesProcedure:                       rlKeysClaim,
		},
		DailyCaps: map[string]ratelimit.NamedDailyCap{
			graphv1connect.GraphServiceFollowProcedure:   {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},
			graphv1connect.GraphServiceUnfollowProcedure: {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},
			graphv1connect.GraphServiceBlockProcedure:    {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},
			graphv1connect.GraphServiceUnblockProcedure:  {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},
			graphv1connect.GraphServiceMuteProcedure:     {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},
			graphv1connect.GraphServiceUnmuteProcedure:   {Name: "graph_mutation_daily", Cap: graphMutationDailyCap},

			engagementv1connect.EngagementServiceAddBookmarkProcedure:       {Name: "bookmark_mutation_daily", Cap: bookmarkMutationDailyCap},
			engagementv1connect.EngagementServiceRemoveBookmarkProcedure:    {Name: "bookmark_mutation_daily", Cap: bookmarkMutationDailyCap},
			engagementv1connect.EngagementServiceRecordPostShareProcedure:   {Name: "shares_daily", Cap: sharesDailyCap},
			engagementv1connect.EngagementServiceRecordImpressionsProcedure: {Name: "impressions_daily", Cap: impressionsDailyCap},
			mediav1connect.MediaServiceTranscribeVideoAudioProcedure:        {Name: videoCaptionsDailyName, Cap: videoCaptionsDailyCap},

			messagingv1connect.MessagingServiceSendMessageProcedure:           {Name: "messages_daily", Cap: messagesDailyCap, Route: controlRoute(messagesControl)},
			messagingv1connect.MessagingServiceMarkConversationReadProcedure:  {Name: "messages_mark_read_daily", Cap: messagesMarkReadDailyCap},
			messagingv1connect.MessagingServiceAcceptMessageRequestProcedure:  {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceDeleteConversationProcedure:    {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceEditMessageProcedure:           {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceUpdateChatSettingsProcedure:    {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceSetMessageTimerProcedure:       {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceSendGroupMessageProcedure:      {Name: "messages_daily", Cap: messagesDailyCap, Route: controlRoute(messagesControl)},
			messagingv1connect.MessagingServiceMarkGroupReadProcedure:         {Name: "messages_mark_read_daily", Cap: messagesMarkReadDailyCap},
			messagingv1connect.MessagingServiceCreateGroupProcedure:           {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceRenameGroupProcedure:           {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceUpdateGroupSettingsProcedure:   {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceCreateChatMediaUploadProcedure: {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceCreateArchiveUploadProcedure:   {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceOfferArchiveProcedure:          {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceDeleteArchiveProcedure:         {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServicePutBackupProcedure:             {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceAddGroupMembersProcedure:       {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceRemoveGroupMemberProcedure:     {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceSetGroupAdminProcedure:         {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceEditGroupMessageProcedure:      {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceUnsendGroupMessageProcedure:    {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceCommitGroupProcedure:           {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceRejoinGroupProcedure:           {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceResetGroupEncryptionProcedure:  {Name: "messages_mutation_daily", Cap: messagesMutationDailyCap},
			messagingv1connect.MessagingServiceCommitConversationProcedure:    {Name: messagesCommitsDailyName, Cap: messagesCommitsDailyCap},
			messagingv1connect.MessagingServiceCheckPostShareProcedure:        {Name: messagesShareChecksDailyName, Cap: messagesShareChecksDailyCap},

			identityv1connect.IdentityServiceUpdateProfileProcedure:        {Name: "profile_update_daily", Cap: profileUpdateDailyCap},
			identityv1connect.IdentityServiceGetProfileProcedure:           {Name: "profile_view_daily", Cap: profileViewDailyCap},
			identityv1connect.IdentityServiceRequestAccountExportProcedure: {Name: accountExportsDailyName, Cap: accountExportsDailyCap},

			rankingsv1connect.RankingServiceRecordContentSignalProcedure: {Name: "rankings_signals_daily", Cap: rankingsSignalsDailyCap},
			rankingsv1connect.RankingServiceSetRankingRegionProcedure:    {Name: "rankings_region_daily", Cap: rankingsRegionDailyCap},

			communitiesv1connect.CommunityServiceHideCommunityPostProcedure:   {Name: communities.LimitModActionsDaily, Cap: communityModActionsDailyCap},
			communitiesv1connect.CommunityServiceSetMemberRoleProcedure:       {Name: communities.LimitModActionsDaily, Cap: communityModActionsDailyCap},
			communitiesv1connect.CommunityServiceSetCommunityPinProcedure:     {Name: communities.LimitModActionsDaily, Cap: communityModActionsDailyCap},
			communitiesv1connect.CommunityServiceDecideCommunityPostProcedure: {Name: communities.LimitModActionsDaily, Cap: communityModActionsDailyCap},

			searchv1connect.SearchServiceSearchPeopleProcedure:      {Name: "search_people_daily", Cap: searchPeopleDailyCap},
			searchv1connect.SearchServiceMarkNotInterestedProcedure: {Name: "explore_hidden_daily", Cap: exploreHiddenDailyCap},

			storiesv1connect.StoryServiceAddStoryNodeProcedure:    {Name: "story_add_daily", Cap: storyAddDailyCap},
			storiesv1connect.StoryServiceVoteStoryNodeProcedure:   {Name: "story_vote_daily", Cap: storyVoteDailyCap},
			storiesv1connect.StoryServiceReportStoryNodeProcedure: {Name: "story_report_daily", Cap: storyReportDailyCap},

			notificationsv1connect.NotificationServiceUpdateNotificationPrefsProcedure: {Name: "notification_prefs_update_daily", Cap: notificationPrefsUpdateDailyCap},

			graphv1connect.GraphServiceListFollowersProcedure: {Name: "follow_list_daily", Cap: followListDailyCap},
			graphv1connect.GraphServiceListFollowingProcedure: {Name: "follow_list_daily", Cap: followListDailyCap},
			graphv1connect.GraphServiceListMutualsProcedure:   {Name: "follow_list_daily", Cap: followListDailyCap},

			beaconsv1connect.BeaconServiceCreateBeaconProcedure: {Name: "beacons_created_daily", Cap: beaconsCreatedDailyCap},
			beaconsv1connect.BeaconServiceCancelBeaconProcedure: {Name: "beacons_cancelled_daily", Cap: beaconsCancelledDailyCap},

			keysv1connect.KeyServiceClaimKeyPackagesProcedure: {Name: keysClaimsDailyName, Cap: keysClaimsDailyCap},
		},
		IP:               rlIP,
		TrustedProxyHops: cfg.TrustedProxyHops,
	}
	addEngagementDailyCap(rlc.DailyCaps, cfg.RateLimit.EngagementMutationsPerDay)
	return rlc
}

// engagementMutationDailyName is the limit_name of the like/repost daily cap.
const engagementMutationDailyName = "engagement_mutation_daily"

// addEngagementDailyCap puts one daily cap, shared by LikePost, UnlikePost, RepostPost and UndoRepost, into caps when
// perDay > 0 (default 1000). perDay 0 adds nothing, so likes and reposts keep only the per-minute bucket. The cap is
// counted per instance (ratelimit.DailyCap), like the other in-memory daily caps; a value of 0 is skipped rather than
// built because ratelimit.NewDailyCap turns a limit <= 0 into 1 (Engagement audit E-07).
func addEngagementDailyCap(caps map[string]ratelimit.NamedDailyCap, perDay int64) {
	if perDay <= 0 {
		return
	}
	dailyCap := ratelimit.NewDailyCap(perDay)
	for _, proc := range engagementMutationProcedures() {
		caps[proc] = ratelimit.NamedDailyCap{Name: engagementMutationDailyName, Cap: dailyCap}
	}
}

// engagementMutationProcedures are the four like/repost writes that share the per-minute engagement bucket.
func engagementMutationProcedures() []string {
	return []string{
		engagementv1connect.EngagementServiceLikePostProcedure,
		engagementv1connect.EngagementServiceUnlikePostProcedure,
		engagementv1connect.EngagementServiceRepostPostProcedure,
		engagementv1connect.EngagementServiceUndoRepostProcedure,
	}
}

// cutPeek answers uid's session cut from identity's profile cache only (ok=false on a miss): never a Firestore read.
type cutPeek func(uid string) (cut time.Time, ok bool)

// identityCutPeek adapts identity's cache peek (identity.Cache.GetProfile) to cutPeek.
func identityCutPeek(peek func(uid string) (identity.Profile, bool)) cutPeek {
	return func(uid string) (time.Time, bool) {
		p, ok := peek(uid)
		if !ok {
			return time.Time{}, false
		}
		return p.SessionsValidAfter, true
	}
}

// withCommitCapCutKey keys CommitConversation's daily call cap "messages_commits_daily" by the caller's session cut as
// well (removal-server design Q8, lane D PR 5): messaging.CommitCapKeyFor tags the uid with the cut's IST day for a session
// that signed in at or after the cut, and a uid without a cut keeps the bare-uid key byte for byte.
//
// Zero reads (fix round 1, code M1): the cut comes from a peek at identity's profile cache, never a read on a miss. With
// device_sign_out enforced the cut interceptor just ran and filled the cache, so the peek hits; a miss (globally off, or
// an evicted entry) keys by the bare uid, the pre-cut counter. The session cut interceptor runs before the rate limiter,
// so only a session that passed the cut draws here. Applied in Build; RateLimitConfig stays a function of cfg.
func withCommitCapCutKey(rl ratelimit.Config, peek cutPeek) ratelimit.Config {
	proc := messagingv1connect.MessagingServiceCommitConversationProcedure
	named, ok := rl.DailyCaps[proc]
	if !ok || peek == nil {
		return rl
	}
	named.Key = func(ctx context.Context, uid string) string {
		cut, hit := peek(uid)
		if !hit {
			return uid
		}
		return messaging.CommitCapKeyFor(ctx, uid, cut)
	}
	rl.DailyCaps[proc] = named
	return rl
}

// RestrictedAllowedProcedures is the exact set of procedures a SUSPENDED or DELETING caller may still reach:
// DeleteAccount, and their own enforcements and an appeal of them (enforcementReachable, the set a temporary
// suspension leaves open too). A suspended user keeps the right to erase their own account, and a client that retries
// DeleteAccount after a lost response must get a replay, not ACCOUNT_RESTRICTED. Build wires it into
// authn.AccountStatusInterceptor and guard_test.go asserts the exact set.
func RestrictedAllowedProcedures() []string {
	return enforcementReachable()
}

// SuspendedAllowedProcedures is what a SUSPENDED or temporarily suspended caller may reach besides
// RestrictedAllowedProcedures: the export of their own data (the owner's decision, 2026-12-25). Both calls keep their
// recent sign-in, one-export-at-a-time and daily-cap rules. A DELETING caller is refused: its data is being erased.
func SuspendedAllowedProcedures() []string {
	return []string{
		identityv1connect.IdentityServiceRequestAccountExportProcedure,
		identityv1connect.IdentityServiceGetAccountExportProcedure,
	}
}

// profileExemptProcedures is the set of procedures allowed before a profile exists. Build and the
// guard test share it, so the ratelimit IP sets cannot drift from it.
func profileExemptProcedures() map[string]struct{} {
	return authn.ProfileExemptProcedures(
		identityv1connect.IdentityServiceCreateProfileProcedure,
		// CheckHandleAvailability is read-only and must work before a profile exists (sign-up form);
		// see the deviation note in pkg/platform/authn.ProfileExemptProcedures.
		identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure,
		// SuggestHandles is its read-only companion on the same sign-up form (and Change handle): same limiter bucket,
		// same verified-identity gate, no profile needed.
		identityv1connect.IdentityServiceSuggestHandlesProcedure,
	)
}

// recheckMissingProcedures look again, past identity's 10 s "no profile yet" cache, before answering PROFILE_REQUIRED
// (onboarding audit P1-1). GetMe alone: it is the call the app makes right after CreateProfile, which may have committed
// through another instance. A profile-less GetMe costs at most one extra read, inside rlGetMe's per-minute limit.
func recheckMissingProcedures() []string {
	return []string{identityv1connect.IdentityServiceGetMeProcedure}
}

// accountExportsDailyName is the limit_name of the RequestAccountExport daily cap (accounts audit P2-9).
const accountExportsDailyName = "account_exports_daily"

// messagesControlDailyName is the limit_name of the control-message cap.
const messagesControlDailyName = "messages_control_daily"

// controlRoute sends a SendMessage or SendGroupMessage that carries control_message to the control cap. It reads only
// the decoded request.
func controlRoute(control *ratelimit.NamedDailyCap) func(connect.AnyRequest) *ratelimit.NamedDailyCap {
	return func(req connect.AnyRequest) *ratelimit.NamedDailyCap {
		if m, ok := req.Any().(interface{ GetControlMessage() bool }); ok && m.GetControlMessage() {
			return control
		}
		return nil
	}
}
