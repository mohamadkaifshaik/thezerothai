package config

import "time"

// RateLimitConfig holds the in-memory token-bucket limits. Approximate per instance
// (effective ceiling is ~limit x max-instances: x6 in prod, x3 in dev).
type RateLimitConfig struct {
	PerUserPerMinute            int
	TimelinePerUserPerMinute    int
	CheckHandlePerUserPerMinute int
	LikesPerUserPerMinute       int
	PerIPPerMinute              int

	// Posts/timeline per-procedure buckets. GetHomeTimeline uses TimelinePerUserPerMinute (15) and
	// GetPost uses PerUserPerMinute (the 60/min default).
	UserTimelinePerMinute int // GetUserTimeline, env RATE_LIMIT_USER_TIMELINE_PER_MIN, default 30
	PostCreatePerMinute   int // CreatePost, env RATE_LIMIT_POST_CREATE_PER_MIN, default 10
	PostDeletePerMinute   int // DeletePost, env RATE_LIMIT_POST_DELETE_PER_MIN, default 20
	// MediaFinalizePerMinute is the FinalizeUpload bucket, env RATE_LIMIT_MEDIA_FINALIZE_PER_MIN, default 10, per
	// instance (60 with 6). CreateUpload stays on PostCreatePerMinute, so retries cannot starve new uploads and the reverse.
	MediaFinalizePerMinute int
	// ReportPerMinute is the ReportContent bucket, env RATE_LIMIT_REPORT_PER_MIN, default 5.
	ReportPerMinute int

	// BookmarksPerUserPerMinute is the AddBookmark + RemoveBookmark bucket, env RATE_LIMIT_BOOKMARKS_PER_MIN,
	// default 30; BookmarksListPerUserPerMinute is ListBookmarks, env RATE_LIMIT_BOOKMARKS_LIST_PER_MIN, default 10. Both
	// are per instance (effective ceiling x max-instances).
	BookmarksPerUserPerMinute     int
	BookmarksListPerUserPerMinute int

	// BookmarkMutationsPerDay is the in-memory daily cap on AddBookmark + RemoveBookmark calls combined (one counter per
	// uid per instance, ratelimit.DailyCap), env BOOKMARK_MUTATIONS_PER_DAY, logged as limit_name "bookmark_mutation_daily"
	// (security review M-1). An already bookmarked Add and a Remove of a missing bookmark reserve no quota but each
	// store an idempotency doc, so the 30/min bucket alone left them unbounded.
	//
	// Default 1,500: a full clear-out of the BOOKMARKS_MAX_PER_USER 1,000 cap plus room for adds, retries and undo churn. The cap is per instance, so with 6 instances an account can make at most 9,000 calls a day.
	BookmarkMutationsPerDay int64

	// MessagesSendPerUserPerMinute is the SendMessage bucket, env RATE_LIMIT_MESSAGES_SEND_PER_MIN, default 20;
	// MessagesReadPerUserPerMinute is the bucket shared by ListConversations, ListMessages and MarkConversationRead, env
	// RATE_LIMIT_MESSAGES_READ_PER_MIN, default 30. Both are per instance (120/min and 180/min with 6 instances).
	MessagesSendPerUserPerMinute int
	MessagesReadPerUserPerMinute int
	// DMSuggestionsPerUserPerMinute is the ListMessageSuggestions bucket (F30), env RATE_LIMIT_DM_SUGGESTIONS_PER_MIN, default
	// 10, per instance (60 per minute with 6). No daily cap: one call reads at most about 27 source documents plus
	// cache-first profiles and follow edges.
	DMSuggestionsPerUserPerMinute int
	// MessagesShareCheckPerUserPerMinute is the CheckPostShare bucket, env RATE_LIMIT_MESSAGES_SHARE_CHECK_PER_MIN, default
	// 10 per instance (60 with 6): tighter than the send bucket (20), because the check is the side-effect-free,
	// recipient-free form of a share's answer. Its own bucket, so checks never drain sends (one check precedes the sends of
	// one share action).
	MessagesShareCheckPerUserPerMinute int

	// NotificationsListPerUserPerMinute is the ListNotifications bucket, env RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN,
	// default 30 per instance (180 with 6), the read-bucket norm (messages, lists, communities and beacons reads are 30).
	// Normal use is far below it: the client refreshes every 60 s, and a scroll fetches one 20-row page at a time.
	// It bounds the read cost per call: up to 50 rows, plus, for a caller whose blockedBy overflowed, one
	// graph.BlockLookup of up to 100 graph docs (cache first). Before, the RPC fell back to the 60/min default.
	NotificationsListPerUserPerMinute int

	// GetMePerUserPerMinute is the GetMe bucket, env RATE_LIMIT_GET_ME_PER_MIN, default 60 per instance (360 with 6), the
	// value it shared before (above the read-bucket norm of 30: the app refreshes GetMe in bursts during onboarding).
	// GetMe used to fall back to the 60/min default, shared with every unmapped RPC. On a 30 s cache miss its unread
	// badge costs up to about 100 reads for a caller with any block or mute (notifications.UnreadBadge), and the
	// fan-out's ForgetUnread forces misses below the badge cap (a capped badge stays cached), so the bucket bounds that
	// cost on its own (audit follow-up L1).
	// Normal use is far below it: the app calls GetMe at start, on resume and after a few settings changes or a
	// FEATURE_DISABLED answer.
	GetMePerUserPerMinute int

	// CreatorInsightsPerUserPerMinute is the GetCreatorInsights bucket (F2), env RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN,
	// default 10 per instance (60 with 6). One call reads 56 days of users/{uid}/dailyStats (up to 4 shard docs a day) in one range query plus one
	// top-posts query (Limit 5); the Creator Studio screen calls it once per open and on pull-to-refresh. No daily cap.
	CreatorInsightsPerUserPerMinute int

	// MessagesSendsPerDay is the in-memory daily cap on SendMessage calls (one counter per uid per instance,
	// ratelimit.DailyCap), env MESSAGES_SENDS_PER_DAY, default 300, logged as limit_name "messages_daily".
	// Worst case per account: 300 x 6 instances = 1,800 messages a day. The new-account value is Messaging.NewAccountSendsPerDay.
	MessagesSendsPerDay int64

	// MessagesControlPerDay is the in-memory daily cap on encrypted control messages (SendMessage and SendGroupMessage with
	// control_message: delete, receipt, timer, edit, reaction), one counter per uid per instance shared by both RPCs, env
	// MESSAGES_CONTROL_PER_DAY, default 1000, logged as limit_name "messages_control_daily". Control messages do not draw
	// on MessagesSendsPerDay or its new-account tier, so delivery receipts can't use up a person's sends. Sized for receipts:
	// up to two per message received, plus edits, unsends and reactions.
	MessagesControlPerDay int64

	// MessagesShareChecksPerDay is the in-memory daily cap on CheckPostShare calls (one counter per uid per instance,
	// ratelimit.DailyCap), env MESSAGES_SHARE_CHECKS_PER_DAY, default 300 (= MessagesSendsPerDay), logged as limit_name
	// "messages_share_checks_daily". One number per procedure: there is no new-account tier (owner decision 2026-11-20).
	MessagesShareChecksPerDay int64

	// MessagesMarkReadPerDay is the in-memory daily cap on MarkConversationRead calls (one counter per uid per instance,
	// ratelimit.DailyCap), env MESSAGES_MARK_READ_PER_DAY, default 500, logged as limit_name "messages_mark_read_daily"
	// (security review M-1). Every call on an existing entry writes, a repeat included, and the call sat on the 60/min
	// default bucket (360/min at 6 instances). Default 500: a few dozen thread opens and
	// foreground pushes a day for an active user, with a wide margin. The cap is per instance, so with 6 instances
	// an account can make at most 3,000 calls a day.
	MessagesMarkReadPerDay int64

	// MessagesMutationsPerDay is the in-memory daily cap shared by AcceptMessageRequest and DeleteConversation (one counter per
	// uid per instance, ratelimit.DailyCap), env MESSAGES_MUTATIONS_PER_DAY, default 500, logged as limit_name
	// "messages_mutation_daily" (M-1). Sized like GraphMutationsPerDay (500): both are state changes on a social edge,
	// idempotent by state, and a person answers a handful of requests a day. A repeat writes nothing; the cap is per instance, so with 6 instances
	// an account can make at most 3,000 calls a day, and real work is bounded
	// further by the requests there are to answer (3 unanswered per sender, 20 new conversations per sender per day).
	MessagesMutationsPerDay int64

	// End-to-end encrypted conversations (MLS). MessagesCommitPerUserPerMinute is the CommitConversation bucket, env
	// RATE_LIMIT_MESSAGES_COMMIT_PER_MIN, default 20; MessagesSyncPerUserPerMinute is ONE bucket shared by
	// ListConversationCommits, ListEpochMessages, ListWelcomes and AckWelcomes, env RATE_LIMIT_MESSAGES_SYNC_PER_MIN, default
	// 60 (a device catching up pages commits, then every epoch it has not completed, then its welcomes). Both per instance.
	MessagesCommitPerUserPerMinute int
	MessagesSyncPerUserPerMinute   int
	// MessagesCommitsPerDay is the in-memory daily cap on CommitConversation calls, a reset included (one counter per uid per
	// instance, ratelimit.DailyCap, drawn on by the interceptor), env MESSAGES_COMMITS_PER_DAY, default 500, logged as
	// limit_name "messages_commits_daily". MessagesCommitsPerConversationPerDay is the cap on CommitConversation calls per
	// caller and conversation id (keyed by a hash of the pair), a reset included, env
	// MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY, default 20, limit_name "messages_commits_per_conversation_daily": it bounds
	// what one caller can store against one conversation in a day (a requester in an unaccepted request, or the peer of a
	// suspended user, could otherwise store 500 commits a day that the other side's devices must download).
	// MessagesResetsPerDay is the cap on CommitConversation calls with reset = true, env MESSAGES_RESETS_PER_DAY, default
	// 10, limit_name "messages_resets_daily". The interceptor sees neither the conversation id nor the reset field, so the
	// messaging service draws on these two after the flag and the request's form and before any read (the per-conversation
	// cap first; a reset counts against all three caps). All three count every such call, a recognised retry and a
	// refused one included (the limits run before the transaction).
	MessagesCommitsPerDay                int64
	MessagesCommitsPerConversationPerDay int64
	MessagesResetsPerDay                 int64

	// ListsWritePerUserPerMinute is the bucket shared by the six list mutations (CreateList, UpdateList, DeleteList, AddListMember,
	// RemoveListMember and SetHomeTabs), env RATE_LIMIT_LISTS_WRITE_PER_MIN, default 30; ListsReadPerUserPerMinute is GetList,
	// ListUserLists and ListListMembers, env RATE_LIMIT_LISTS_READ_PER_MIN, default 30; ListTimelinePerUserPerMinute is
	// GetListTimeline, env RATE_LIMIT_LIST_TIMELINE_PER_MIN, default 12 (tabs switch quickly; Home has its own 15/min bucket). All per instance, so
	// 180, 180 and 72 per minute with 6 instances.
	ListsWritePerUserPerMinute   int
	ListsReadPerUserPerMinute    int
	ListTimelinePerUserPerMinute int

	// CommunitiesWritePerUserPerMinute is the bucket shared by the seven community mutations (CreateCommunity, UpdateCommunity,
	// JoinCommunity, LeaveCommunity, HideCommunityPost, RestoreCommunityPost, SetMemberRole), env RATE_LIMIT_COMMUNITIES_WRITE_PER_MIN,
	// default 20; CommunitiesReadPerUserPerMinute is GetCommunity, ListCommunities, ListMyCommunities, ListCommunityMembers and
	// ListModerationLog, env RATE_LIMIT_COMMUNITIES_READ_PER_MIN, default 30; CommunityTimelinePerUserPerMinute is GetCommunityTimeline, env
	// RATE_LIMIT_COMMUNITY_TIMELINE_PER_MIN, default 12. All per instance, so 120, 180 and 72 per minute with 6 instances.
	CommunitiesWritePerUserPerMinute  int
	CommunitiesReadPerUserPerMinute   int
	CommunityTimelinePerUserPerMinute int

	// BeaconsWritePerUserPerMinute is the bucket shared by CreateBeacon, UpdateBeacon and CancelBeacon, env
	// RATE_LIMIT_BEACONS_WRITE_PER_MIN, default 10; BeaconsActionPerUserPerMinute is shared by RequestToJoin,
	// WithdrawJoinRequest, RespondToJoinRequest, LeaveBeacon and RemoveParticipant, env RATE_LIMIT_BEACONS_ACTION_PER_MIN,
	// default 20; BeaconsReadPerUserPerMinute is shared by GetBeacon, ListBeacons, ListMyBeacons and ListParticipants, env
	// RATE_LIMIT_BEACONS_READ_PER_MIN, default 30. All per instance (x6 with 6 instances); docs/beacons-plan.md section 5.
	BeaconsWritePerUserPerMinute  int
	BeaconsActionPerUserPerMinute int
	BeaconsReadPerUserPerMinute   int

	// LocationReadPerUserPerMinute is the bucket shared by GetLocationSettings and ListAreas, env
	// RATE_LIMIT_LOCATION_READ_PER_MIN, default 30; LocationWritePerUserPerMinute is the SetArea bucket, env
	// RATE_LIMIT_LOCATION_WRITE_PER_MIN, default 6; LocationClearPerUserPerMinute is the ClearArea bucket, env
	// RATE_LIMIT_LOCATION_CLEAR_PER_MIN, default 30, so a burst of SetArea never delays a withdrawal. Per instance (x6 with
	// 6 instances); location design 2026-11-15 5.4.
	LocationReadPerUserPerMinute  int
	LocationWritePerUserPerMinute int
	LocationClearPerUserPerMinute int

	// RankingsSignalsPerUserPerMinute is the RecordContentSignal bucket, env RATE_LIMIT_RANKINGS_SIGNALS_PER_MIN, default
	// 120; RankingsSignalsPerDay is its in-memory daily call cap, env RANKINGS_SIGNALS_PER_DAY, default 1000, limit_name
	// "rankings_signals_daily". The client sends at most one signal per post per kind per session, so these only bound a
	// misbehaving client. RankingsRegionWritePerUserPerMinute is the SetRankingRegion bucket, env
	// RATE_LIMIT_RANKINGS_REGION_PER_MIN, default 6, and RankingsRegionChangesPerDay its daily cap, env
	// RANKINGS_REGION_CHANGES_PER_DAY, default 10, limit_name "rankings_region_daily" (the 30-day cooldown is the real
	// control). ClearRankingRegion (a withdrawal) has neither: it keeps the default bucket so nothing delays leaving.
	// GetLeaderboard keeps the default 60/min. Per instance (x6 with 6 instances).
	RankingsSignalsPerUserPerMinute     int
	RankingsSignalsPerDay               int64
	RankingsRegionWritePerUserPerMinute int
	RankingsRegionChangesPerDay         int64

	// KeysWritePerUserPerMinute is the bucket shared by RegisterKeyDevice, RemoveKeyDevice and UploadKeyPackages, env
	// RATE_LIMIT_KEYS_WRITE_PER_MIN, default 20; KeysReadPerUserPerMinute is ListMyKeyDevices and GetKeyDevices, env
	// RATE_LIMIT_KEYS_READ_PER_MIN, default 60; KeysClaimPerUserPerMinute is ClaimKeyPackages alone, env
	// RATE_LIMIT_KEYS_CLAIM_PER_MIN, default 20 (a claim consumes another user's one-time packages). Per instance (x6 with
	// 6 instances); the key directory (keys.proto).
	KeysWritePerUserPerMinute int
	KeysReadPerUserPerMinute  int
	KeysClaimPerUserPerMinute int

	// SuggestionsPerUserPerMinute is the ListSuggestedUsers bucket, env RATE_LIMIT_SUGGESTIONS_PER_MIN, default 10;
	// LikesListPerUserPerMinute is ListLikedPosts, env RATE_LIMIT_LIKES_LIST_PER_MIN, default 10; ProfileRelationshipPerUserPerMinute
	// is GetProfileRelationship, env RATE_LIMIT_PROFILE_RELATIONSHIP_PER_MIN, default 60. All are per instance, so the
	// effective ceiling is x max-instances (60, 60 and 360 per minute with 6).
	SuggestionsPerUserPerMinute         int
	LikesListPerUserPerMinute           int
	ProfileRelationshipPerUserPerMinute int
	// ProfileViewPerUserPerMinute is GetProfile's own bucket, env RATE_LIMIT_PROFILE_VIEW_PER_MIN, default 60 (360 per
	// minute with 6 instances), so profile reads neither starve nor are starved by the shared default.
	ProfileViewPerUserPerMinute int

	// SearchPeoplePerUserPerMinute is SearchPeople, env RATE_LIMIT_SEARCH_PEOPLE_PER_MIN, default 30;
	// SearchPostsPerUserPerMinute is SearchPosts, env RATE_LIMIT_SEARCH_POSTS_PER_MIN, default 20. Both per instance, so the
	// effective ceiling is x max-instances (180 and 120 per minute with 6). GetTrends uses the PerUserPerMinute default bucket.
	SearchPeoplePerUserPerMinute int
	SearchPostsPerUserPerMinute  int
	// SearchDirectoryPerUserPerMinute is the one bucket SearchLists and SearchCommunities share (F20, F21), env
	// RATE_LIMIT_SEARCH_DIRECTORY_PER_MIN, default 20, per instance (120 per minute with 6). No daily cap: each call is one
	// query of at most 20 documents.
	SearchDirectoryPerUserPerMinute int
	// ExploreHiddenPerDay is MarkNotInterested's in-memory daily call cap (one counter per uid per instance,
	// ratelimit.DailyCap), env EXPLORE_HIDDEN_PER_DAY, default 300, logged as limit_name "explore_hidden_daily"; it counts
	// every call, a repeat hide included. The per-minute limit is the AddBookmark / RemoveBookmark bucket.
	ExploreHiddenPerDay int64
	// StoryNodesAddedPerDay, StoryVotesPerDay and StoryReportsPerDay are Full Story's in-memory daily call caps (one
	// counter per uid per instance, ratelimit.DailyCap) over AddStoryNode, VoteStoryNode and ReportStoryNode, env
	// STORY_NODES_ADDED_PER_DAY (default 20), STORY_VOTES_PER_DAY (default 300) and STORY_REPORTS_PER_DAY (default 50),
	// logged as limit_name "story_add_daily", "story_vote_daily" and "story_report_daily". Each add follows its source
	// link and may look up its domain, so the per-minute CreatePost bucket alone left those outside calls unbounded.
	StoryNodesAddedPerDay int64
	StoryVotesPerDay      int64
	StoryReportsPerDay    int64
	// NotificationPrefsUpdatesPerDay is UpdateNotificationPrefs's in-memory daily call cap (one counter per uid per
	// instance, ratelimit.DailyCap), env NOTIFICATION_PREFS_UPDATES_PER_DAY, default 100, logged as limit_name
	// "notification_prefs_update_daily"; it counts every call, a no-op save included. Before it the RPC had only the
	// 60/min default bucket, so one account could rewrite its settings document about 86,000 times a day per instance.
	NotificationPrefsUpdatesPerDay int64

	// PollVotePerUserPerMinute is the VotePoll bucket, env RATE_LIMIT_POLL_VOTE_PER_MIN, default 30, per
	// instance (180 per minute with 6).
	PollVotePerUserPerMinute int

	// SharesPerUserPerMinute is the RecordPostShare bucket, env RATE_LIMIT_SHARES_PER_MIN, default 20, per instance (120 per
	// minute with 6). SharesRecordedPerDay is its in-memory daily call cap (one counter per uid per instance,
	// ratelimit.DailyCap), env SHARES_RECORDED_PER_DAY, default 300, logged as limit_name "shares_daily"; it counts every
	// call, a repeat share included. The once-per-account marker already bounds counter writes per account to the number of
	// distinct posts it can see (shares design §4.7).
	SharesPerUserPerMinute int
	SharesRecordedPerDay   int64

	// EngagementMutationsPerDay is an optional in-memory daily call cap (one counter per uid per instance,
	// ratelimit.DailyCap) that LikePost, UnlikePost, RepostPost and UndoRepost share, env ENGAGEMENT_MUTATIONS_PER_DAY,
	// logged as limit_name "engagement_mutation_daily"; it counts every call. Default 1000 (owner decision 2026-12-16,
	// Engagement audit E-07). 0 turns it off, leaving only the shared per-minute engagement bucket.
	EngagementMutationsPerDay int64

	// ImpressionsPerUserPerMinute is the RecordImpressions bucket, env RATE_LIMIT_IMPRESSIONS_PER_MIN, default 6, per
	// instance (36 per minute with 6; the client flushes every 30 s and on pause). ImpressionsRecordedPerDay is its
	// in-memory daily call cap (one counter per uid per instance, ratelimit.DailyCap), env IMPRESSIONS_RECORDED_PER_DAY,
	// default 500, logged as limit_name "impressions_daily"; it counts every call. With at most 50 ids per call it bounds
	// one account to 25,000 impression checks (50 reads and 100 writes per call at worst) per instance and IST day; the
	// (viewer, post, day) impression doc bounds the counted views to the distinct posts the account can see.
	ImpressionsPerUserPerMinute int
	ImpressionsRecordedPerDay   int64

	// CommunityModActionsPerDay is the in-memory daily cap per actor over HideCommunityPost and SetMemberRole (bans go through
	// it), env COMMUNITY_MOD_ACTIONS_PER_DAY, default 200, logged as limit_name "community_mod_actions_daily". RestoreCommunityPost
	// is not capped. CommunityPostsPerCommunityPerDay is the cap on CreatePost into one community per uid and community (key
	// uid|cid, built by the posts gate), env COMMUNITY_POSTS_PER_COMMUNITY_PER_DAY, default 20,
	// "community_posts_per_community_daily". Both are per instance, so the effective limit is x max-instances.
	CommunityModActionsPerDay        int64
	CommunityPostsPerCommunityPerDay int64

	// SearchPeopleCallsPerDay is the in-memory daily cap on SearchPeople alone (one counter per uid per instance,
	// ratelimit.DailyCap), env SEARCH_PEOPLE_CALLS_PER_DAY, default 1000, logged as limit_name "search_people_daily".
	// SearchPosts and GetTrends are not capped. FollowListCallsPerDay is one counter shared by ListFollowers and
	// ListFollowing only, env FOLLOW_LIST_CALLS_PER_DAY, default 1000, "follow_list_daily"; the blocked, muted and follow
	// request lists are not capped. The older SEARCH_CALLS_PER_DAY and LIST_CALLS_PER_DAY keys are ignored, so a deployment that
	// still sets them keeps the new defaults.
	SearchPeopleCallsPerDay int64
	FollowListCallsPerDay   int64
	// ProfileViewsPerDay is the in-memory daily cap on GetProfile per uid (ratelimit.DailyCap), env PROFILE_VIEWS_PER_DAY,
	// default 1500, logged as limit_name "profile_view_daily": the scraping bound on profile reads, alongside
	// search_people_daily and follow_list_daily. Per instance, so the effective limit is x max-instances.
	ProfileViewsPerDay int64

	// BeaconsCreatedPerDay is the in-memory daily cap on CreateBeacon per uid (ratelimit.DailyCap), env
	// BEACONS_CREATED_PER_DAY, default 10, logged as limit_name "beacons_created_daily". Per instance, so the effective
	// limit is x max-instances.
	BeaconsCreatedPerDay int64
	// BeaconsCancelledPerDay is the in-memory daily cap on CancelBeacon per uid (ratelimit.DailyCap), env
	// BEACONS_CANCELLED_PER_DAY, default 20, logged as limit_name "beacons_cancelled_daily" (beacons PR 5 R24). A
	// cancellation's notices go to up to BEACONS_MAX_OPEN_SPOTS participants in chunks of 10 and are exempt from the
	// per-actor notification recipient cap (notifications.capExempt), and a replayed or no-op cancel re-runs a still
	// present cancellation outbox item, so this cap is what bounds an organiser's daily cancel fan-out. The default
	// never binds a real organiser: at most BEACONS_MAX_OPEN_PER_USER (5) open plans plus BEACONS_CREATED_PER_DAY (10)
	// created that day can be cancelled, and the rest is headroom for client retries (the interceptor counts every call,
	// replays included). Per instance, so the effective limit is x max-instances.
	BeaconsCancelledPerDay int64
	// KeysClaimsPerDay is the in-memory daily cap on ClaimKeyPackages per uid (ratelimit.DailyCap), env
	// KEYS_CLAIMS_PER_DAY, default 300, logged as limit_name "keys_claims_daily". It bounds how many one-time key
	// packages one caller can drain from other users' pools in a day (each claim takes at most one per device, at most
	// 5 devices). Per instance, so the effective limit is x max-instances.
	KeysClaimsPerDay int64
	// KeysClaimsPerTargetPerDay is the in-memory daily cap on ClaimKeyPackages per caller and other person
	// (ratelimit.DailyCap keyed by a hash of the pair), env KEYS_CLAIMS_PER_TARGET_PER_DAY, default 5, logged as limit_name
	// "keys_claims_per_target_daily". It bounds how fast one caller can drain one user's pools, and how fast claimed but
	// unused packages fill a device: each stays there for 45 days at about 10 KiB. A new chat, a reset and each group
	// the person is added to take one. The keys service draws on it for every well-formed target before the permission
	// check, so a refusal says nothing about the target. Per instance, so the effective limit is x max-instances.
	KeysClaimsPerTargetPerDay int64
	// KeysOwnClaimsPerDay is the same cap for the caller's own other devices, env KEYS_OWN_CLAIMS_PER_DAY, default 20, under
	// the same limit_name. It is larger because every new chat claims them, whoever it is with.
	KeysOwnClaimsPerDay int64
	// GetKeyDevices charges one unit per requested target to the caller's per-instance IST-day counter.
	KeysDeviceLookupsPerDay, KeysNewAccountDeviceLookupsPerDay int64
	// KeysSessionRevokesPerDay is the in-memory per-uid daily backstop on the Firebase Admin refresh-token revoke a REMOTE
	// RemoveKeyDevice makes after its session cut (security audit H1; H1 review L6, fix round 2), per uid
	// (ratelimit.DailyCap), env KEYS_SESSION_REVOKES_PER_DAY, default 50, 0 = off (the per-uid backstop is off; keys'
	// fixed per-(uid, cut) cap of 3 always applies). The keys service draws on both, not the interceptor: over either cap
	// the removal still succeeds, sweeps the device and is never replayed by the client; the cut is still written so our
	// API refuses pre-cut sessions, while pre-cut refresh tokens stay valid at Firebase until an operator runs the manual
	// revoke follow-up (WARN keys_session_revoke_capped with cap=cut|uid). Per instance, so the effective limit is
	// x max-instances.
	KeysSessionRevokesPerDay int64

	// FollowRequestsRespondPerUserPerMinute is RespondToFollowRequest, env
	// RATE_LIMIT_FOLLOW_REQUESTS_RESPOND_PER_MIN, default 60, per instance (360 with 6). ListFollowRequests shares the graph
	// list bucket (GraphListPerMinute).
	FollowRequestsRespondPerUserPerMinute int

	// ProfileUpdatesPerDay is the in-memory daily cap on UpdateProfile calls (one counter per uid per instance,
	// ratelimit.DailyCap), env PROFILE_UPDATES_PER_DAY, logged as limit_name "profile_update_daily" (L-4).
	// Before it, UpdateProfile had only the 60/min default bucket, and rewrote the whole users
	// document on every call even when nothing changed, so a save loop could rewrite it thousands of times a day
	// per account.
	//
	// Default 100. A real user changes their profile a handful of times a day (name, bio, avatar, location, website,
	// pin, plus retries), so 100 is generous. The cap is per instance, so with 6 instances an account
	// can make at most 600 calls a day, each writing at most once (not at all when nothing changes).
	ProfileUpdatesPerDay int64

	// AccountExportsPerDay caps RequestAccountExport calls per uid per day (env ACCOUNT_EXPORTS_PER_DAY, default 5,
	// limit_name "account_exports_daily", accounts audit P2-9): about three exports plus a client's retries, since a replay
	// with the same idempotency key counts too. Shared across instances when RATE_LIMIT_SHARED_DAILY_CAPS is on.
	AccountExportsPerDay int64

	// HandleWritePerUserPerMinute is the CreateProfile + ChangeHandle bucket (env RATE_LIMIT_HANDLE_WRITE_PER_MIN, default
	// 5, per instance; accounts audit P2-7). Both write a handle and CreateProfile makes a Firebase Auth call, so they no
	// longer share the 60/min default bucket.
	HandleWritePerUserPerMinute int

	// BillingPerUserPerMinute is the BillingService bucket (env RATE_LIMIT_BILLING_PER_MIN, default 12, per instance;
	// Premium audit P2-3). A status read can call RevenueCat and commit to Firestore, so the three billing RPCs no longer
	// share the 60/min default bucket. The app reads status at start, every 10 minutes and around a purchase.
	BillingPerUserPerMinute int

	// SharedDailyCaps is RATE_LIMIT_SHARED_DAILY_CAPS (default false): the abuse-sensitive daily caps also count on a
	// Firestore counter (ratelimit.FirestoreCounter, collection sharedDailyCaps) that every instance shares, so they hold
	// per account per IST day instead of per instance lifetime. The in-memory counter is still charged first, and a
	// Firestore error admits on it alone. Which caps: apiserver shared_caps.go. Cost: one write and one read per
	// counted call (two writes when refused). Apply the sharedDailyCaps TTL policy before turning it on.
	SharedDailyCaps bool

	// PreAuthIPPerMinute is the coarse, pre-auth per-IP token bucket (M1):
	// plain net/http middleware in front of the whole Connect handler chain, so an unauthenticated flood
	// is rejected before it costs any App Check / ID token JWT-verify CPU. Deliberately generous — this is
	// a flood backstop, not the fine-grained per-uid/IP limiting PerIPPerMinute already does once a request
	// is inside the Connect chain (a separate bucket; see ratelimit.PreAuthIPMiddleware).
	PreAuthIPPerMinute int

	// Graph per-procedure buckets. GetRelationships uses PerUserPerMinute (the 60/min default).
	GraphFollowPerMinute int // Follow, Unfollow
	GraphBlockPerMinute  int // Block, Unblock, Mute, Unmute
	GraphListPerMinute   int // ListFollowers, ListFollowing, ListBlockedUsers, ListMutedUsers

	// GraphMutationsPerDay is the in-memory daily cap on ALL graph mutations (Follow, Unfollow, Block,
	// Unblock, Mute, Unmute share one counter) per uid per instance, ratelimit.DailyCap, logged as
	// limit_name "graph_mutation_daily" (security review M2). It bounds replays and no-ops,
	// which reserve no Firestore quota but still read documents.
	//
	// Default 500. The cap is per instance, so with 6 instances an account can make at most 3,000 calls a day,
	// far below what replay loops at the per-minute buckets allowed before the cap. Legitimate use fits with room: 200 follows +
	// 200 blocks/mutes (the Firestore quotas) plus their undos is under 500.
	GraphMutationsPerDay int64

	// NotificationRecipientsPerActorPerDay is the per-actor daily cap on notification recipients, charged at the
	// producer before anything is published (security audit N-1; a notifications.RecipientCap), env
	// NOTIFICATION_RECIPIENTS_PER_ACTOR_PER_DAY, default 200. Each recipient costs the fan-out handler a few reads and a write, which bounds the work one actor can cause in a day. NotificationRecipientsPerNewActorPerDay is the tier for accounts younger than
	// Quota.NewAccountWindow (NOTIFICATION_RECIPIENTS_PER_NEW_ACTOR_PER_DAY, default 50).
	NotificationRecipientsPerActorPerDay    int64
	NotificationRecipientsPerNewActorPerDay int64
	// NotificationPushesPerRecipientPerHour is the inbound push limit per recipient for engagement social types
	// (like/repost/follow), env NOTIFICATION_PUSHES_PER_RECIPIENT_PER_HOUR, default 20. Rows are still written;
	// only the FCM send is skipped.
	NotificationPushesPerRecipientPerHour int64
	// NotificationDirectPushesPerRecipientPerHour is the separate inbound push limit per recipient for high-intent
	// direct social types (reply/mention/quote/follow_request/follow_accepted/beacon_*), env
	// NOTIFICATION_DIRECT_PUSHES_PER_RECIPIENT_PER_HOUR, default 60.
	NotificationDirectPushesPerRecipientPerHour int64
}

// QuotaConfig holds the daily per-user quotas kept against spam (persisted in quotas/{uid}) and the bookmarks cap.
type QuotaConfig struct {
	// NewAccountWindow is how long an account counts as new: the lower tiers below, and the new-account tiers of
	// other modules, apply inside it.
	NewAccountWindow time.Duration

	// ReportsPerDay/NewAccountReportsPerDay cap ReportContent writes (quota.Reports).
	ReportsPerDay           int
	NewAccountReportsPerDay int

	// BookmarksMaxPerUser is the hard cap of bookmarks a user can hold (LIMIT_REACHED).
	BookmarksMaxPerUser int

	// DMNewConversationsPerDay/NewAccountDMNewConversationsPerDay cap the new conversations a user opens per IST day
	// (quota.DMNew), env QUOTA_DM_NEW_CONVERSATIONS_PER_DAY (20) and QUOTA_NEW_ACCOUNT_DM_NEW_CONVERSATIONS_PER_DAY
	// (5, accounts younger than NewAccountWindow). Messages in an existing conversation are not charged.
	DMNewConversationsPerDay           int
	NewAccountDMNewConversationsPerDay int

	// SignInMethodRemovalsPerDay caps IdentityService.RemoveSignInMethod per IST day (quota.SignInMethodRemovals),
	// env QUOTA_SIGN_IN_METHOD_REMOVALS_PER_DAY (default 10).
	SignInMethodRemovalsPerDay int

	// PostsPerDay/NewAccountPostsPerDay are the daily CreatePost and SchedulePost spam caps per IST day (quota.Posts), env
	// POSTS_DAILY_CAP (300) and POSTS_DAILY_CAP_NEW_ACCOUNT (50, accounts younger than NewAccountWindow). Set
	// well above normal use: they stop a runaway script, not a busy poster. The same cap carries the same-day
	// repeat-text check on root posts.
	PostsPerDay           int
	NewAccountPostsPerDay int
}
