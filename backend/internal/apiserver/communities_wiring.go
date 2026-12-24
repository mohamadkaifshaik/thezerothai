package apiserver

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"slices"

	"connectrpc.com/connect"
	communitiesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	apimoderation "github.com/dzeroth/dzeroth/backend/internal/apiserver/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/search"
	"github.com/dzeroth/dzeroth/backend/internal/timeline"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
)

// communities_wiring.go builds the communities service, mounts the CommunityService, installs the posting gate on
// posts and hands the timeline its community Reader. It also builds the shared handle-prefix cache search reads.
// Extracted from build (review 2026-12-09); the dependencies and the order of the late bindings are unchanged.

// communitiesDeps is what communities reads from the modules build has already wired.
type communitiesDeps struct {
	identitySvc     identity.Service
	timelineServer  *timeline.Server
	communitiesRepo *communities.FirestoreRepo
	graphSvc        graph.Reader
	snowflakeNode   *snowflake.Node
	featureFlags    *flags.Registry
	lateCommunities *apimoderation.LateCommunityLookup
	postsSvc        posts.Service
	sharedCaps      ratelimit.SharedCounter
	notifSlot       *emitterSlot
	activity        communities.ActivitySource
	// audiences are every posts.Audience that decides rows for a viewer (posts' own, which engagement shares, the timelines'
	// and search's). Each gets the private-community rule from the posting gate; a nil one refuses startup.
	audiences []namedAudience
	// privateMembers is postNotifier's late seam: a private post notifies members only.
	privateMembers *privateMembersSlot
}

// namedAudience names one posts.Audience for the startup check.
type namedAudience struct {
	name string
	aud  *posts.Audience
}

// communityNotifier implements communities.Events: each committed role change notifies its target, the actor being the
// owner or moderator who made it. The composition root is the one place that knows both the communities seam and the
// notification types (like beaconNotifier). One recipient per event, so it is charged to the actor's daily recipient
// cap like any social notification.
type communityNotifier struct{ slot *emitterSlot }

var (
	_ communities.Events             = communityNotifier{}
	_ communities.JoinRequestEvents  = communityNotifier{}
	_ communities.PostDecisionEvents = communityNotifier{}
)

// communityRoleTypes maps each role action to its notification type.
var communityRoleTypes = map[communities.RoleAction]notifications.Type{
	communities.RoleActionBan:               notifications.TypeCommunityBanned,
	communities.RoleActionUnban:             notifications.TypeCommunityUnbanned,
	communities.RoleActionMakeModerator:     notifications.TypeCommunityModeratorAdded,
	communities.RoleActionRemoveModerator:   notifications.TypeCommunityModeratorRemoved,
	communities.RoleActionRemoveMember:      notifications.TypeCommunityRemoved,
	communities.RoleActionTransferOwnership: notifications.TypeCommunityOwner,
	communities.RoleActionApproveRequest:    notifications.TypeCommunityJoinApproved,
	// DECLINE_REQUEST notifies nobody (Phase 6 design note: a decline is silent).
}

func (n communityNotifier) RoleChanged(ctx context.Context, e communities.RoleEvent) {
	t, ok := communityRoleTypes[e.Action]
	if !ok {
		return
	}
	n.slot.emit(ctx, notifications.Event{
		Type: t, ActorID: e.ActorUID, RecipientIDs: []string{e.TargetUID}, CommunityID: e.CommunityID, At: e.At,
	})
}

// JoinRequested tells the owner and the moderators of a PRIVATE community about a new join request: one event, the requester
// as the actor (the row is one per community per hour, notifications.TypeCommunityJoinRequest).
func (n communityNotifier) JoinRequested(ctx context.Context, e communities.JoinRequestEvent) {
	to := make([]string, 0, len(e.Moderators))
	for _, m := range e.Moderators {
		if m != "" && m != e.Requester && !slices.Contains(to, m) {
			to = append(to, m)
		}
	}
	if len(to) == 0 {
		return
	}
	n.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeCommunityJoinRequest, ActorID: e.Requester, RecipientIDs: to, CommunityID: e.CommunityID, At: e.At,
	})
}

// PostDecided tells the author of a post an owner or moderator approved or declined (post approval). A decision on one's own post
// (a moderator never waits, so only after a role change) notifies nobody.
func (n communityNotifier) PostDecided(ctx context.Context, e communities.PostDecisionEvent) {
	if e.AuthorUID == "" || e.AuthorUID == e.ActorUID {
		return
	}
	t := notifications.TypeCommunityPostDeclined
	if e.Approved {
		t = notifications.TypeCommunityPostApproved
	}
	n.slot.emit(ctx, notifications.Event{
		Type: t, ActorID: e.ActorUID, RecipientIDs: []string{e.AuthorUID}, CommunityID: e.CommunityID, At: e.At,
	})
}

// registerCommunities returns the communities service and the handle-prefix cache SearchPeople shares with it.
func registerCommunities(routes *routeTable, cfg config.Config, d communitiesDeps) (communities.Service, *search.PrefixCache, error) {
	identitySvc, timelineServer, communitiesRepo, graphSvc := d.identitySvc, d.timelineServer, d.communitiesRepo, d.graphSvc
	snowflakeNode, featureFlags, lateCommunities, postsSvc, sharedCaps := d.snowflakeNode, d.featureFlags, d.lateCommunities, d.postsSvc, d.sharedCaps
	var events communities.Events
	if d.notifSlot != nil {
		events = communityNotifier{slot: d.notifSlot} // ban, unban and moderator changes notify their target (Phase 4)
	}

	// Communities: all thirteen CommunityService routes are mounted behind FEATURE_COMMUNITIES (FEATURE_DISABLED
	// feature=communities) so the interceptor chain covers them. CreateCommunity, UpdateCommunity and GetCommunity and JoinCommunity,
	// LeaveCommunity and ListMyCommunities run the service; replace the other six methods. CreateCommunity also needs the caller in COMMUNITY_CREATORS,
	// unless COMMUNITY_CREATION=open (then the open-creation guards apply).
	// The one shared 60 s handle-prefix cache over identity.SearchHandles (CACHE_SEARCH_PREFIX_ENTRIES): SearchPeople and
	// SearchCommunityMembers (F36) read through the same entries, so a member search after a people search is a cache hit.
	handlePrefixes := search.NewPrefixCache(identitySvc.(identity.Directory), cfg.Search.PrefixCacheEntries)
	communitiesSvc := communities.New(communities.Deps{
		// A committed restore drops this instance's shared feed entry (timeline is built above; communities never imports it).
		OnPostRestored: timelineServer.ForgetCommunityFeed,
		Repo:           communitiesRepo, Directory: identitySvc.(identity.Directory), Graph: graphSvc, IDs: snowflakeNode,
		Creators: cfg.Communities.Creators, CursorKey: cfg.CursorHMACKey,
		Creation: communities.Creation{
			Open: cfg.Communities.Creation == config.CommunityCreationOpen, MinAccountAge: cfg.Communities.CreateMinAccountAge,
			Private: cfg.Communities.PrivateEnabled,
		},
		// FEATURE_COMMUNITY_MEMBER_SEARCH and the candidate reader of SearchCommunityMembers.
		Flags: featureFlags, Handles: handlePrefixes, Events: events, Activity: d.activity,
		Limits: communities.Limits{
			MaxOwned: cfg.Communities.MaxOwned, MaxJoined: cfg.Communities.MaxJoined, MaxRules: cfg.Communities.MaxRules,
			ModlogMax: cfg.Communities.ModlogMax, MaxModerators: cfg.Communities.MaxModerators, RecentRemovalsMax: cfg.Communities.RecentRemovalsMax, CacheEntries: cfg.Communities.CacheEntries, MembersCacheEntries: cfg.Communities.MembersCacheEntries,
		},
	})
	// The posting gate: posts declares posts.CommunityGate and never imports communities; communities implements it over
	// its cached Reader, a fresh in-transaction member read and the per (uid, community) daily cap (COMMUNITY_POSTS_PER_COMMUNITY_PER_DAY,
	// per instance). Set before ListenAndServe, like SetRepostLinks; without it a set community_id stays FEATURE_DISABLED.
	communityReporter, ok := communitiesSvc.(communities.CommunityReporter)
	if !ok {
		return nil, nil, errors.New("communities service does not implement CommunityReporter")
	}
	lateCommunities.R = communityReporter
	gate := communities.NewPostGate(
		communitiesSvc.(communities.Reader), communitiesRepo, ratelimit.NewDailyCap(cfg.RateLimit.CommunityPostsPerCommunityPerDay).WithShared(sharedCaps, communities.LimitPostsPerCommunityDaily))
	postsSvc.(interface{ SetCommunityGate(posts.CommunityGate) }).SetCommunityGate(gate)
	// The private-community rule of every Audience: a PRIVATE community's posts reach its members (the gate's 60 s member cache)
	// and their authors only. An unwired Audience would fail closed (authors only), so a missing one refuses startup instead of
	// silently hiding every private post.
	if err := wirePrivateCommunities(d.audiences, gate); err != nil {
		return nil, nil, err
	}
	if d.privateMembers != nil {
		d.privateMembers.m = gate
	}
	// GetCommunityTimeline and the COMMUNITY kind of SetHomeTabs read communities through the same Reader; set before
	// ListenAndServe because communities is built after the timeline.
	timelineServer.SetCommunities(communitiesSvc.(communities.Reader), cfg.Communities.FeedCacheEntries)
	communitiesServer := communities.NewServer(featureFlags, communitiesSvc)
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return communitiesv1connect.NewCommunityServiceHandler(communitiesServer, o...)
	})
	return communitiesSvc, handlePrefixes, nil
}

// wirePrivateCommunities hands m to every Audience; a nil Audience is a wiring regression and refuses startup.
func wirePrivateCommunities(auds []namedAudience, m posts.CommunityMembers) error {
	for _, a := range auds {
		if a.aud == nil {
			return fmt.Errorf("apiserver: %s is nil: the private-community rule cannot be wired", a.name)
		}
		a.aud.SetCommunityMembers(m)
	}
	return nil
}
