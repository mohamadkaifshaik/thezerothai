package apiserver

import (
	"fmt"
	"sort"
	"strings"
	"testing"

	articlesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	beaconsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1/beaconsv1connect"
	billingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1/billingv1connect"
	communitiesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	engagementv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	graphv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	identityv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	keysv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1/keysv1connect"
	mediav1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	notificationsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
	postsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	rankingsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/rankings/v1/rankingsv1connect"
	searchv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1/searchv1connect"
	storiesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// expectedDailyCaps is the exact set of per-uid daily call caps the interceptor carries: limit name -> procedures that draw on it.
// Any other procedure on any cap, a missing entry, or a different name fails the test, so a removed cap cannot come back and a kept
// one cannot be dropped unnoticed. Caps drawn on by a service rather than the interceptor (the per-community post cap, the new-account
// send tier, Vision units, notification recipients) are not here.
var expectedDailyCaps = map[string][]string{
	"graph_mutation_daily": {
		graphv1connect.GraphServiceFollowProcedure, graphv1connect.GraphServiceUnfollowProcedure,
		graphv1connect.GraphServiceBlockProcedure, graphv1connect.GraphServiceUnblockProcedure,
		graphv1connect.GraphServiceMuteProcedure, graphv1connect.GraphServiceUnmuteProcedure,
	},
	"bookmark_mutation_daily": {
		engagementv1connect.EngagementServiceAddBookmarkProcedure, engagementv1connect.EngagementServiceRemoveBookmarkProcedure,
	},
	// ENGAGEMENT_MUTATIONS_PER_DAY (Engagement audit E-07): likes and reposts, with their undos, share one counter.
	"engagement_mutation_daily": {
		engagementv1connect.EngagementServiceLikePostProcedure, engagementv1connect.EngagementServiceUnlikePostProcedure,
		engagementv1connect.EngagementServiceRepostPostProcedure, engagementv1connect.EngagementServiceUndoRepostProcedure,
	},
	"messages_daily":           {messagingv1connect.MessagingServiceSendMessageProcedure, messagingv1connect.MessagingServiceSendGroupMessageProcedure},
	"messages_mark_read_daily": {messagingv1connect.MessagingServiceMarkConversationReadProcedure, messagingv1connect.MessagingServiceMarkGroupReadProcedure},
	"messages_mutation_daily": {
		messagingv1connect.MessagingServiceAcceptMessageRequestProcedure, messagingv1connect.MessagingServiceDeleteConversationProcedure,
		messagingv1connect.MessagingServiceEditMessageProcedure, messagingv1connect.MessagingServiceSetMessageTimerProcedure,
		messagingv1connect.MessagingServiceUpdateChatSettingsProcedure,
		messagingv1connect.MessagingServiceCreateGroupProcedure, messagingv1connect.MessagingServiceRenameGroupProcedure,
		messagingv1connect.MessagingServiceAddGroupMembersProcedure, messagingv1connect.MessagingServiceRemoveGroupMemberProcedure,
		messagingv1connect.MessagingServiceSetGroupAdminProcedure, messagingv1connect.MessagingServiceEditGroupMessageProcedure,
		messagingv1connect.MessagingServiceUnsendGroupMessageProcedure, messagingv1connect.MessagingServiceCommitGroupProcedure,
		messagingv1connect.MessagingServiceRejoinGroupProcedure, messagingv1connect.MessagingServiceResetGroupEncryptionProcedure, messagingv1connect.MessagingServiceUpdateGroupSettingsProcedure,
		messagingv1connect.MessagingServiceCreateChatMediaUploadProcedure,
		messagingv1connect.MessagingServiceCreateArchiveUploadProcedure,
		messagingv1connect.MessagingServiceOfferArchiveProcedure,
		messagingv1connect.MessagingServiceDeleteArchiveProcedure,
		messagingv1connect.MessagingServicePutBackupProcedure,
	},
	// CommitConversation (E2EE, MESSAGES_COMMITS_PER_DAY): every call, a reset included. Its per-(caller, conversation) cap
	// "messages_commits_per_conversation_daily" and its reset cap "messages_resets_daily" are drawn on by the messaging
	// service (it reads the request's conversation id and reset field), so they are not here;
	// TestMessagingSyncChain_CommitAndResetCaps pins the reset cap and TestMessagingSyncChain_PerConversationCommitCap the
	// per-conversation cap through the wired server.
	"messages_commits_daily": {messagingv1connect.MessagingServiceCommitConversationProcedure},
	// CheckPostShare (MESSAGES_SHARE_CHECKS_PER_DAY): the side-effect-free share check, its own counter.
	"messages_share_checks_daily": {messagingv1connect.MessagingServiceCheckPostShareProcedure},
	"profile_update_daily":        {identityv1connect.IdentityServiceUpdateProfileProcedure},
	// RequestAccountExport (ACCOUNT_EXPORTS_PER_DAY, accounts audit P2-9): each export reads the caller's whole data set.
	"account_exports_daily": {identityv1connect.IdentityServiceRequestAccountExportProcedure},
	"community_mod_actions_daily": {
		communitiesv1connect.CommunityServiceHideCommunityPostProcedure, communitiesv1connect.CommunityServiceSetMemberRoleProcedure,
		communitiesv1connect.CommunityServiceSetCommunityPinProcedure, communitiesv1connect.CommunityServiceDecideCommunityPostProcedure,
	},
	"search_people_daily": {searchv1connect.SearchServiceSearchPeopleProcedure},
	"profile_view_daily":  {identityv1connect.IdentityServiceGetProfileProcedure},
	// MarkNotInterested (Explore feed RPC, EXPLORE_HIDDEN_PER_DAY): its own counter.
	"explore_hidden_daily": {searchv1connect.SearchServiceMarkNotInterestedProcedure},
	// UpdateNotificationPrefs (NOTIFICATION_PREFS_UPDATES_PER_DAY): every push settings save, a no-op one included.
	"notification_prefs_update_daily": {notificationsv1connect.NotificationServiceUpdateNotificationPrefsProcedure},
	"follow_list_daily": {
		graphv1connect.GraphServiceListFollowersProcedure, graphv1connect.GraphServiceListFollowingProcedure,
		graphv1connect.GraphServiceListMutualsProcedure,
	},
	"beacons_created_daily": {beaconsv1connect.BeaconServiceCreateBeaconProcedure},
	// CancelBeacon (beacons PR 5 R24, BEACONS_CANCELLED_PER_DAY): bounds the recipient-cap-exempt cancellation notices.
	"beacons_cancelled_daily": {beaconsv1connect.BeaconServiceCancelBeaconProcedure},
	// RecordPostShare (shares design §4.7, SHARES_RECORDED_PER_DAY).
	"shares_daily": {engagementv1connect.EngagementServiceRecordPostShareProcedure},
	// RecordImpressions (F1 post views, IMPRESSIONS_RECORDED_PER_DAY).
	"impressions_daily": {engagementv1connect.EngagementServiceRecordImpressionsProcedure},
	// TranscribeVideoAudio: bounds the paid speech recognition one account can use (architecture review, shared_caps.go).
	"video_captions_daily": {mediav1connect.MediaServiceTranscribeVideoAudioProcedure},
	// ClaimKeyPackages (the key directory, KEYS_CLAIMS_PER_DAY): bounds how many other users' one-time packages one caller drains.
	"keys_claims_daily": {keysv1connect.KeyServiceClaimKeyPackagesProcedure},
	// RecordContentSignal (rankings M6, RANKINGS_SIGNALS_PER_DAY) and SetRankingRegion (RANKINGS_REGION_CHANGES_PER_DAY).
	// ClearRankingRegion has no cap: a withdrawal is never delayed.
	"rankings_signals_daily": {rankingsv1connect.RankingServiceRecordContentSignalProcedure},
	"rankings_region_daily":  {rankingsv1connect.RankingServiceSetRankingRegionProcedure},
	// Full Story (Full Story audit P2-3, STORY_NODES_ADDED_PER_DAY, STORY_VOTES_PER_DAY, STORY_REPORTS_PER_DAY).
	"story_add_daily":    {storiesv1connect.StoryServiceAddStoryNodeProcedure},
	"story_vote_daily":   {storiesv1connect.StoryServiceVoteStoryNodeProcedure},
	"story_report_daily": {storiesv1connect.StoryServiceReportStoryNodeProcedure},
}

// requiredPerProcedureBuckets are procedures whose own per-minute bucket must stay: they once had a daily cap and the per-minute
// limiter is what holds them now.
var requiredPerProcedureBuckets = []string{
	graphv1connect.GraphServiceListFollowersProcedure,
	graphv1connect.GraphServiceListFollowingProcedure,
	graphv1connect.GraphServiceListMutualsProcedure,
	graphv1connect.GraphServiceListBlockedUsersProcedure,
	graphv1connect.GraphServiceListMutedUsersProcedure,
	graphv1connect.GraphServiceListFollowRequestsProcedure,
	identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure,
	// CreateProfile and ChangeHandle (RATE_LIMIT_HANDLE_WRITE_PER_MIN, accounts audit P2-7): their own bucket, not the default.
	identityv1connect.IdentityServiceCreateProfileProcedure,
	identityv1connect.IdentityServiceChangeHandleProcedure,
	// The billing RPCs (RATE_LIMIT_BILLING_PER_MIN, Premium audit P2-3): a status read can call RevenueCat.
	billingv1connect.BillingServiceGetMySubscriptionProcedure,
	billingv1connect.BillingServiceGetAvailablePlansProcedure,
	billingv1connect.BillingServiceEnsureBillingIdentityProcedure,
}

// dailyCapInventoryViolations compares the config's DailyCaps with expectedDailyCaps exactly (procedure and name, non-nil cap,
// one shared counter per name) and checks the default limiter and the required per-procedure buckets.
func dailyCapInventoryViolations(rl ratelimit.Config) []string {
	var out []string
	want := map[string]string{} // procedure -> limit name
	for name, procs := range expectedDailyCaps {
		for _, p := range procs {
			want[p] = name
		}
	}
	got := map[string]string{}
	counters := map[string]*ratelimit.DailyCap{} // limit name -> the counter its first procedure holds
	for p, n := range rl.DailyCaps {
		got[p] = n.Name
		if n.Cap == nil {
			out = append(out, "daily cap entry "+p+" has a nil cap")
			continue
		}
		if first, ok := counters[n.Name]; !ok {
			counters[n.Name] = n.Cap
		} else if first != n.Cap {
			out = append(out, fmt.Sprintf("daily cap %s is not one shared counter (see %s)", n.Name, p))
		}
	}
	for p, name := range got {
		if wn, ok := want[p]; !ok {
			out = append(out, fmt.Sprintf("unexpected daily cap %q on %s", name, p))
		} else if wn != name {
			out = append(out, fmt.Sprintf("daily cap on %s is named %q, want %q", p, name, wn))
		}
	}
	for p, name := range want {
		if _, ok := got[p]; !ok {
			out = append(out, fmt.Sprintf("missing daily cap %q on %s", name, p))
		}
	}
	if rl.Default == nil {
		out = append(out, "no default per-minute limiter: every procedure without its own bucket would be unlimited")
	}
	for _, p := range requiredPerProcedureBuckets {
		if rl.PerProcedure[p] == nil {
			out = append(out, "no per-minute bucket on "+p)
		}
	}
	// Publishing an article creates a post, so it must draw on the CreatePost bucket: without it a post made through an
	// article would skip the per-minute bound that CreatePost has.
	create := rl.PerProcedure[postsv1connect.PostServiceCreatePostProcedure]
	if pub := rl.PerProcedure[articlesv1connect.ArticleServicePublishArticleProcedure]; create == nil || pub != create {
		out = append(out, "PublishArticle does not share the CreatePost bucket")
	}
	sort.Strings(out)
	return out
}

// TestDailyCapInventory_IsExact: the shipped wiring carries exactly expectedDailyCaps, and the guard fails when a cap is added on
// another procedure, renamed, dropped, split into its own counter, or when a required per-minute bucket is dropped.
func TestDailyCapInventory_IsExact(t *testing.T) {
	extra := func() ratelimit.NamedDailyCap {
		return ratelimit.NamedDailyCap{Name: "x_daily", Cap: ratelimit.NewDailyCap(10)}
	}
	following := graphv1connect.GraphServiceListFollowingProcedure
	tests := []struct {
		name   string
		mutate func(*ratelimit.Config)
		want   string // "" = no violation
	}{
		{"shipped wiring", func(*ratelimit.Config) {}, ""},
		{"a cap returns on ListBlockedUsers", func(c *ratelimit.Config) {
			c.DailyCaps[graphv1connect.GraphServiceListBlockedUsersProcedure] = extra()
		}, "unexpected daily cap"},
		{"the old graph_list_daily returns on ListFollowRequests", func(c *ratelimit.Config) {
			c.DailyCaps[graphv1connect.GraphServiceListFollowRequestsProcedure] = ratelimit.NamedDailyCap{Name: "graph_list_daily", Cap: ratelimit.NewDailyCap(100)}
		}, "unexpected daily cap \"graph_list_daily\""},
		{"SearchPosts gains a cap", func(c *ratelimit.Config) {
			c.DailyCaps[searchv1connect.SearchServiceSearchPostsProcedure] = extra()
		}, "unexpected daily cap"},
		{"RestoreCommunityPost gains a cap", func(c *ratelimit.Config) {
			c.DailyCaps[communitiesv1connect.CommunityServiceRestoreCommunityPostProcedure] = extra()
		}, "unexpected daily cap"},
		{"a removed cap returns on a new procedure", func(c *ratelimit.Config) {
			c.DailyCaps[identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure] = ratelimit.NamedDailyCap{Name: "check_handle_daily", Cap: ratelimit.NewDailyCap(100)}
		}, "unexpected daily cap \"check_handle_daily\""},
		{"ListFollowing is renamed", func(c *ratelimit.Config) {
			n := c.DailyCaps[following]
			n.Name = "graph_list_daily"
			c.DailyCaps[following] = n
		}, "is named \"graph_list_daily\""},
		{"ListFollowing loses its cap", func(c *ratelimit.Config) { delete(c.DailyCaps, following) }, "missing daily cap \"follow_list_daily\""},
		{"ListFollowing gets its own counter", func(c *ratelimit.Config) {
			c.DailyCaps[following] = ratelimit.NamedDailyCap{Name: "follow_list_daily", Cap: ratelimit.NewDailyCap(1000)}
		}, "not one shared counter"},
		{"a kept cap is dropped", func(c *ratelimit.Config) {
			delete(c.DailyCaps, identityv1connect.IdentityServiceUpdateProfileProcedure)
		}, "missing daily cap \"profile_update_daily\""},
		{"a cap has a nil counter", func(c *ratelimit.Config) {
			n := c.DailyCaps[searchv1connect.SearchServiceSearchPeopleProcedure]
			n.Cap = nil
			c.DailyCaps[searchv1connect.SearchServiceSearchPeopleProcedure] = n
		}, "has a nil cap"},
		{"the default limiter is gone", func(c *ratelimit.Config) { c.Default = nil }, "no default per-minute limiter"},
		{"a required bucket is dropped", func(c *ratelimit.Config) {
			delete(c.PerProcedure, graphv1connect.GraphServiceListMutedUsersProcedure)
		}, "no per-minute bucket on " + graphv1connect.GraphServiceListMutedUsersProcedure},
		{"PublishArticle loses the CreatePost bucket", func(c *ratelimit.Config) {
			delete(c.PerProcedure, articlesv1connect.ArticleServicePublishArticleProcedure)
		}, "PublishArticle does not share the CreatePost bucket"},
		{"PublishArticle gets its own bucket", func(c *ratelimit.Config) {
			c.PerProcedure[articlesv1connect.ArticleServicePublishArticleProcedure] = ratelimit.NewLimiter(10, idleBucketTTL)
		}, "PublishArticle does not share the CreatePost bucket"},
		{"CheckHandleAvailability loses its bucket", func(c *ratelimit.Config) {
			delete(c.PerProcedure, identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure)
		}, "no per-minute bucket on " + identityv1connect.IdentityServiceCheckHandleAvailabilityProcedure},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			rl := RateLimitConfig(defaultRateLimitCfg())
			tt.mutate(&rl)
			got := strings.Join(dailyCapInventoryViolations(rl), "\n")
			if tt.want == "" && got != "" {
				t.Fatalf("unexpected violations: %s", got)
			}
			if tt.want != "" && !strings.Contains(got, tt.want) {
				t.Fatalf("violations %q do not contain %q", got, tt.want)
			}
		})
	}
}
