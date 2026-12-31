package apiserver

import (
	"context"
	"strings"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1/beaconsv1connect"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1/listsv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// restrictions_interceptor.go enforces moderation restrictions (accountRestrictions/{uid}, written with each
// enforcement) on every call, right after account status: a temporary suspension refuses everything but
// enforcementReachable and SuspendedAllowedProcedures, a posting restriction refuses postingProcedures, a messaging restriction messagingProcedures.
// Leaderboard disqualification is applied by the rankings rollup instead. The summary is cached per instance for
// moderation.RestrictionTTL, so an account costs at most one read a minute per instance.

// enforcementReachable is what a temporarily suspended caller may still call, besides SuspendedAllowedProcedures:
// their enforcements, an appeal, and erasing the account. RestrictedAllowedProcedures gives a SUSPENDED (banned) or
// DELETING account the same set.
func enforcementReachable() []string {
	return []string{
		identityv1connect.IdentityServiceDeleteAccountProcedure,
		moderationv1connect.ModerationServiceGetMyEnforcementsProcedure,
		moderationv1connect.ModerationServiceSubmitAppealProcedure,
	}
}

// postingProcedures publish or change public content: refused while posting is restricted.
func postingProcedures() []string {
	return []string{
		postsv1connect.PostServiceCreatePostProcedure,
		postsv1connect.PostServiceSchedulePostProcedure,
		postsv1connect.PostServiceUpdateScheduledPostProcedure,
		postsv1connect.PostServicePublishScheduledPostNowProcedure,
		engagementv1connect.EngagementServiceRepostPostProcedure,
		articlesv1connect.ArticleServicePublishArticleProcedure,
		articlesv1connect.ArticleServiceUpdateArticleProcedure,
		beaconsv1connect.BeaconServiceCreateBeaconProcedure,
		beaconsv1connect.BeaconServiceUpdateBeaconProcedure,
		listsv1connect.ListServiceCreateListProcedure,
		listsv1connect.ListServiceUpdateListProcedure,
		communitiesv1connect.CommunityServiceCreateCommunityProcedure,
		communitiesv1connect.CommunityServiceUpdateCommunityProcedure,
		storiesv1connect.StoryServiceAddStoryNodeProcedure,
		identityv1connect.IdentityServiceUpdateProfileProcedure,
		mediav1connect.MediaServiceCreateUploadProcedure,
		mediav1connect.MediaServiceTranscribeVideoAudioProcedure,
	}
}

// engagementProcedures are the light public engagement calls a posting-restricted account could make before E-08:
// a like and a poll vote. With RESTRICTED_BLOCKS_ENGAGEMENT on (the default) they are refused while posting is restricted, like
// postingProcedures (RepostPost already is). Unlike and UndoRepost stay open so the account can take its own
// engagement back (Engagement audit E-08).
func engagementProcedures() []string {
	return []string{
		engagementv1connect.EngagementServiceLikePostProcedure,
		engagementv1connect.EngagementServiceVotePollProcedure,
	}
}

// messagingProcedures send or change messages, what a group shows its members, or the note a plan's organiser reads:
// refused while messaging is restricted, except the requests messagingExempt lets through.
func messagingProcedures() []string {
	return []string{
		messagingv1connect.MessagingServiceSendMessageProcedure,
		messagingv1connect.MessagingServiceEditMessageProcedure,
		messagingv1connect.MessagingServiceCreateGroupProcedure,
		messagingv1connect.MessagingServiceAddGroupMembersProcedure,
		messagingv1connect.MessagingServiceSendGroupMessageProcedure,
		messagingv1connect.MessagingServiceEditGroupMessageProcedure,
		messagingv1connect.MessagingServiceRenameGroupProcedure,
		messagingv1connect.MessagingServiceUpdateGroupSettingsProcedure,
		messagingv1connect.MessagingServiceCreateChatMediaUploadProcedure,
		beaconsv1connect.BeaconServiceRequestToJoinProcedure,
	}
}

// messagingExempt reports whether a messagingProcedures request stays open under a messaging restriction: an encrypted
// control message (a delete, a receipt or a timer, so the conversation stays consistent for everyone; messaging refuses
// the flag on a plaintext send), an UpdateGroupSettings that only mutes the group for the caller, and a join request
// without a note.
func messagingExempt(msg any) bool {
	switch m := msg.(type) {
	case interface{ GetControlMessage() bool }:
		return m.GetControlMessage()
	case *messagingv1.UpdateGroupSettingsRequest:
		return m.Muted != nil && m.Description == nil && m.InfoAdminsOnly == nil && m.BeaconId == nil && m.AvatarMediaId == nil
	case *beaconsv1.RequestToJoinRequest:
		return strings.TrimSpace(m.GetNote()) == ""
	default:
		return false
	}
}

// restrictionGetter is moderation.RestrictionCache.
type restrictionGetter interface {
	Get(ctx context.Context, uid string) (moderation.Restrictions, error)
}

// postingBlocked is the check of the posting restriction for content that is published without a call of its author: a
// scheduled post, the next plan of a series.
func postingBlocked(rc restrictionGetter, now func() time.Time) func(ctx context.Context, uid string) (bool, error) {
	if now == nil {
		now = time.Now
	}
	return func(ctx context.Context, uid string) (bool, error) {
		r, err := rc.Get(ctx, uid)
		if err != nil {
			return false, err
		}
		t := now()
		return r.Suspended(t) || r.Posting(t), nil
	}
}

func procedureSet(ps []string) map[string]struct{} {
	m := make(map[string]struct{}, len(ps))
	for _, p := range ps {
		m[p] = struct{}{}
	}
	return m
}

func restricted(what string, until time.Time) error {
	return apierr.ToConnect(apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_ACCOUNT_RESTRICTED,
		what+" is restricted until "+until.UTC().Format(time.RFC3339)).WithMeta("restriction", what).WithMeta("until", until.UTC().Format(time.RFC3339)))
}

// restrictionsInterceptorWith refuses what the caller's live restrictions forbid. A call without a uid (profile-exempt,
// already gated upstream) passes. A failed read is an internal error, like account status (fail closed).
// blockEngagement is RESTRICTED_BLOCKS_ENGAGEMENT: when true, engagementProcedures (likes and poll votes) are refused
// while posting is restricted too; when false they stay open.
func restrictionsInterceptorWith(rc restrictionGetter, now func() time.Time, blockEngagement bool) connect.UnaryInterceptorFunc {
	reachable, posting, messaging := procedureSet(append(enforcementReachable(), SuspendedAllowedProcedures()...)), procedureSet(postingProcedures()), procedureSet(messagingProcedures())
	if blockEngagement {
		for _, p := range engagementProcedures() {
			posting[p] = struct{}{}
		}
	}
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			proc := req.Spec().Procedure
			uid, ok := authn.UIDFromContext(ctx)
			if !ok || uid == "" {
				return next(ctx, req)
			}
			if _, ok := reachable[proc]; ok {
				return next(ctx, req)
			}
			r, err := rc.Get(ctx, uid)
			if err != nil {
				return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error").WithCause(err)
			}
			t := now()
			if r.Suspended(t) {
				return nil, restricted("account", r.SuspendedUntil)
			}
			if _, ok := posting[proc]; ok && r.Posting(t) {
				return nil, restricted("posting", r.PostingUntil)
			}
			if _, ok := messaging[proc]; ok && r.Messaging(t) {
				if messagingExempt(req.Any()) {
					return next(ctx, req)
				}
				return nil, restricted("messaging", r.MessagingUntil)
			}
			return next(ctx, req)
		}
	}
}
