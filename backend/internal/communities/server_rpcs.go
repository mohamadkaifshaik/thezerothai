package communities

import (
	"slices"

	"context"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// CreateCommunity is gated by FEATURE_COMMUNITIES; in allowlist mode it needs the caller in COMMUNITY_CREATORS (FORBIDDEN not_creator
// otherwise), in open mode the open-creation guards apply (creation.go).
func (s *Server) CreateCommunity(ctx context.Context, req *connect.Request[communitiesv1.CreateCommunityRequest]) (*connect.Response[communitiesv1.CreateCommunityResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "CreateCommunity")
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	v, err := s.svc.CreateCommunity(ctx, uid, CreateInput{
		Key: m.GetIdempotencyKey(), Name: m.GetName(), Description: m.GetDescription(), Rules: rulesFromProto(m.GetRules()),
		Category: categoryFromProto(m.GetCategory()), Visibility: visibilityFromProto(m.GetVisibility()),
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.CreateCommunityResponse{Community: toProtoCommunity(v), Rules: rulesToProto(v.Community.Rules)}), nil
}

// UpdateCommunity is gated by FEATURE_COMMUNITIES; owner only, and only the fields that are set change.
func (s *Server) UpdateCommunity(ctx context.Context, req *connect.Request[communitiesv1.UpdateCommunityRequest]) (*connect.Response[communitiesv1.UpdateCommunityResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "UpdateCommunity")
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	in := UpdateInput{Key: m.GetIdempotencyKey(), CommunityID: m.GetCommunityId(), Name: m.Name, Description: m.Description}
	if m.GetRules() != nil { // a set CommunityRuleList, even an empty one, replaces every rule
		rs := rulesFromProto(m.GetRules().GetRules())
		in.Rules = &rs
	}
	if m.Category != nil { // UNSPECIFIED maps to "", which the service refuses: a category cannot be cleared
		c := categoryFromProto(m.GetCategory())
		in.Category = &c
	}
	in.AvatarMediaID = m.AvatarMediaId // "" removes the avatar
	if a := m.GetPostApproval(); a != communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_UNSPECIFIED {
		v := postApprovalFromProto(a)
		in.PostApproval = &v
	}
	v, err := s.svc.UpdateCommunity(ctx, uid, in)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.UpdateCommunityResponse{Community: toProtoCommunity(v), Rules: rulesToProto(v.Community.Rules)}), nil
}

// GetCommunity is gated by FEATURE_COMMUNITIES. Any signed-in user reads a community (F6); a SUSPENDED one is NOT_FOUND except to its
// owner.
func (s *Server) GetCommunity(ctx context.Context, req *connect.Request[communitiesv1.GetCommunityRequest]) (*connect.Response[communitiesv1.GetCommunityResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "GetCommunity")
	if err != nil {
		return nil, err
	}
	defer cancel()
	d, err := s.svc.GetCommunity(ctx, uid, req.Msg.GetCommunityId())
	if err != nil {
		return nil, err
	}
	out := &communitiesv1.GetCommunityResponse{Community: toProtoCommunity(d.View), Rules: rulesToProto(d.View.Community.Rules)}
	var items []graph.ListItem
	if d.Owner != nil {
		items = append(items, graph.ListItem{User: d.Owner.Profile, Relationship: d.Owner.Relationship})
	}
	nOwner := len(items)
	for _, p := range d.Moderators {
		items = append(items, graph.ListItem{User: p.Profile, Relationship: p.Relationship})
	}
	rows := graph.ListItemsToProto(items)
	if d.Owner != nil {
		out.Owner = rows[0]
	}
	out.Moderators = rows[nOwner:]
	return connect.NewResponse(out), nil
}

func rulesFromProto(in []*communitiesv1.CommunityRule) []Rule {
	out := make([]Rule, 0, len(in))
	for _, r := range in {
		out = append(out, Rule{Title: r.GetTitle(), Text: r.GetText()})
	}
	return out
}

func rulesToProto(in []Rule) []*communitiesv1.CommunityRule {
	out := make([]*communitiesv1.CommunityRule, len(in))
	for i, r := range in {
		out[i] = &communitiesv1.CommunityRule{Title: r.Title, Text: r.Text}
	}
	return out
}

// toProtoCommunity renders the light header: the document and the caller's role.
func toProtoCommunity(v View) *communitiesv1.Community {
	c := v.Community
	return &communitiesv1.Community{
		CommunityId: c.ID, Name: c.Name, Description: c.Description, MemberCount: c.MemberCount,
		Status: statusToProto(c.Status), Visibility: visibilityToProto(c.Visibility),
		ViewerRole: roleToProto(v.Role), CreatedAt: timestamppb.New(c.CreatedAt), Category: categoryToProto(c.Category),
		AvatarUrl: c.Avatar.URL, AvatarThumbUrl: c.Avatar.ThumbURL, PinnedPostIds: slices.Clone(c.PinnedPostIDs),
		PendingRequestCount: pendingFor(v), PostApproval: postApprovalToProto(c.PostApproval),
		NewPostCount:  int32(min(v.Activity.NewPosts, NewPostsMax)),       //nolint:gosec // bounded
		PlansThisWeek: int32(min(v.Activity.PlansThisWeek, PlansWeekMax)), //nolint:gosec // bounded
	}
}

// pendingFor is pending_request_count as v's viewer may see it: the owner and moderators of a PRIVATE community only.
func pendingFor(v View) int64 {
	if !v.Community.Private() || (v.Role != RoleOwner && v.Role != RoleModerator) {
		return 0
	}
	return v.Community.PendingRequests
}

var postApprovalWire = map[PostApproval]communitiesv1.CommunityPostApproval{
	PostApprovalOff:        communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_OFF,
	PostApprovalNewMembers: communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
	PostApprovalAll:        communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_ALL,
}

// postApprovalToProto is the stored setting on the wire (anything unknown reads OFF).
func postApprovalToProto(a PostApproval) communitiesv1.CommunityPostApproval {
	if v, ok := postApprovalWire[a]; ok {
		return v
	}
	return communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_OFF
}

// postApprovalFromProto maps a set wire value; one this server does not know is postApprovalUnknown (VALIDATION in the service).
func postApprovalFromProto(a communitiesv1.CommunityPostApproval) PostApproval {
	for k, v := range postApprovalWire {
		if v == a {
			return k
		}
	}
	return postApprovalUnknown
}

var categoryWire = map[Category]communitiesv1.CommunityCategory{
	CategorySports:   communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_SPORTS,
	CategoryTech:     communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_TECH,
	CategoryFood:     communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_FOOD,
	CategoryArt:      communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_ART,
	CategoryMusic:    communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_MUSIC,
	CategoryGaming:   communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_GAMING,
	CategoryLearning: communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_LEARNING,
	CategoryOther:    communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_OTHER,
}

// categoryToProto renders a stored category; "" (and a stored value this build does not know) is UNSPECIFIED.
func categoryToProto(c Category) communitiesv1.CommunityCategory {
	return categoryWire[c] // the zero value is UNSPECIFIED
}

// categoryUnknown is what a wire value this server does not know maps to: never Valid, so the service answers VALIDATION
// "category".
const categoryUnknown Category = "UNKNOWN"

// categoryFromProto maps a wire category: UNSPECIFIED => "", a known value => its name, anything else => categoryUnknown.
func categoryFromProto(c communitiesv1.CommunityCategory) Category {
	if c == communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_UNSPECIFIED {
		return ""
	}
	for k, v := range categoryWire {
		if v == c {
			return k
		}
	}
	return categoryUnknown
}

func statusToProto(s Status) communitiesv1.CommunityStatus {
	switch s {
	case StatusActive:
		return communitiesv1.CommunityStatus_COMMUNITY_STATUS_ACTIVE
	case StatusArchived:
		return communitiesv1.CommunityStatus_COMMUNITY_STATUS_ARCHIVED
	case StatusSuspended:
		return communitiesv1.CommunityStatus_COMMUNITY_STATUS_SUSPENDED
	}
	return communitiesv1.CommunityStatus_COMMUNITY_STATUS_UNSPECIFIED
}

func roleToProto(r Role) communitiesv1.CommunityRole {
	switch r {
	case RoleOwner:
		return communitiesv1.CommunityRole_COMMUNITY_ROLE_OWNER
	case RoleModerator:
		return communitiesv1.CommunityRole_COMMUNITY_ROLE_MODERATOR
	case RoleMember:
		return communitiesv1.CommunityRole_COMMUNITY_ROLE_MEMBER
	case RoleBanned:
		return communitiesv1.CommunityRole_COMMUNITY_ROLE_BANNED
	case RoleRequested:
		return communitiesv1.CommunityRole_COMMUNITY_ROLE_REQUESTED
	}
	return communitiesv1.CommunityRole_COMMUNITY_ROLE_NONE
}

// JoinCommunity is gated by FEATURE_COMMUNITIES. A BANNED caller is FORBIDDEN reason=banned; an ARCHIVED community is COMMUNITY_STATE
// reason=community_archived; the 51st joined community is LIMIT_REACHED communities_joined. Already a member (the owner and moderators included) is success. member_count may lag other
// instances by up to 60 s (the transaction never reads the community document).
func (s *Server) JoinCommunity(ctx context.Context, req *connect.Request[communitiesv1.JoinCommunityRequest]) (*connect.Response[communitiesv1.JoinCommunityResponse], error) {
	v, err := s.membership(ctx, "JoinCommunity", MembershipInput{Key: req.Msg.GetIdempotencyKey(), CommunityID: req.Msg.GetCommunityId()}, Service.JoinCommunity)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.JoinCommunityResponse{Community: toProtoCommunity(v)}), nil
}

// LeaveCommunity is gated by FEATURE_COMMUNITIES. The owner is COMMUNITY_STATE reason=owner; a moderator also leaves
// moderator_ids, logged MODERATOR_LEFT; a non-member (a banned user included, the ban stays) is success with the idempotency document
// only. Allowed in an ARCHIVED community.
func (s *Server) LeaveCommunity(ctx context.Context, req *connect.Request[communitiesv1.LeaveCommunityRequest]) (*connect.Response[communitiesv1.LeaveCommunityResponse], error) {
	v, err := s.membership(ctx, "LeaveCommunity", MembershipInput{Key: req.Msg.GetIdempotencyKey(), CommunityID: req.Msg.GetCommunityId()}, Service.LeaveCommunity)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.LeaveCommunityResponse{Community: toProtoCommunity(v)}), nil
}

// ListMyCommunities is gated by FEATURE_COMMUNITIES. Not paged at Stage 0: page_size is ignored and a non-empty page_token is VALIDATION
// "page_token" before any lookup.
func (s *Server) ListMyCommunities(ctx context.Context, req *connect.Request[communitiesv1.ListMyCommunitiesRequest]) (*connect.Response[communitiesv1.ListMyCommunitiesResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "ListMyCommunities")
	if err != nil {
		return nil, err
	}
	defer cancel()
	l, err := s.svc.ListMyCommunities(ctx, uid, req.Msg.GetPageToken())
	if err != nil {
		return nil, err
	}
	if req.Msg.GetIncludeActivity() {
		seen := make(map[string]string, len(l.Items))
		for _, e := range req.Msg.GetSeen() {
			seen[e.GetCommunityId()] = e.GetPostId()
		}
		s.svc.WithActivity(ctx, uid, l.Items, seen)
	}
	out := &communitiesv1.ListMyCommunitiesResponse{CanCreate: l.CanCreate, Communities: make([]*communitiesv1.Community, len(l.Items))}
	for i, v := range l.Items {
		out.Communities[i] = toProtoCommunity(v)
	}
	return connect.NewResponse(out), nil
}

// membership is the shared body of JoinCommunity and LeaveCommunity: the flag gate, the wiring check and the deadline, then call.
func (s *Server) membership(ctx context.Context, rpc string, in MembershipInput, call func(Service, context.Context, string, MembershipInput) (View, error)) (View, error) {
	ctx, cancel, uid, err := s.entry(ctx, rpc)
	if err != nil {
		return View{}, err
	}
	defer cancel()
	return call(s.svc, ctx, uid, in)
}

// visibilityFromProto maps CreateCommunityRequest.visibility: UNSPECIFIED is "" (PUBLIC), an unknown value is kept as a
// marker the service refuses with VALIDATION "visibility".
func visibilityFromProto(v communitiesv1.CommunityVisibility) string {
	switch v {
	case communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_UNSPECIFIED:
		return ""
	case communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC:
		return VisibilityPublic
	case communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PRIVATE:
		return VisibilityPrivate
	}
	return "unknown"
}

// visibilityToProto is the stored visibility on the wire; anything but PRIVATE is PUBLIC (every community written before
// 6c is PUBLIC).
func visibilityToProto(v string) communitiesv1.CommunityVisibility {
	if v == VisibilityPrivate {
		return communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PRIVATE
	}
	return communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC
}
