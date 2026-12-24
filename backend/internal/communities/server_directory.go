package communities

import (
	"context"

	"connectrpc.com/connect"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// ListCommunities is gated by FEATURE_COMMUNITIES. One directory page of ACTIVE communities in the order sort names (UNSPECIFIED
// is TOP), in one category or all (UNSPECIFIED); a sort this server does not know is VALIDATION "sort" after the gate, an unknown
// category VALIDATION "category", and a tampered, expired, foreign or other-sort
// page_token is VALIDATION "page_token" before any lookup. page_size is ignored (every page is one query of 50).
func (s *Server) ListCommunities(ctx context.Context, req *connect.Request[communitiesv1.ListCommunitiesRequest]) (*connect.Response[communitiesv1.ListCommunitiesResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "ListCommunities")
	if err != nil {
		return nil, err
	}
	defer cancel()
	in := DirectoryInput{PageToken: req.Msg.GetPageToken(), Category: categoryFromProto(req.Msg.GetCategory())}
	switch req.Msg.GetSort() {
	case communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_UNSPECIFIED, communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_TOP:
	case communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_NEW:
		in.Sort = SortNew
	default:
		return nil, apierr.Validation("sort", "sort is not a known value")
	}
	page, err := s.svc.ListCommunities(ctx, uid, in)
	if err != nil {
		return nil, err
	}
	if req.Msg.GetIncludeActivity() {
		s.svc.WithActivity(ctx, uid, page.Views, nil)
	}
	out := &communitiesv1.ListCommunitiesResponse{Communities: make([]*communitiesv1.Community, len(page.Views)), NextPageToken: page.NextPageToken}
	for i, v := range page.Views {
		out.Communities[i] = toProtoCommunity(v)
	}
	return connect.NewResponse(out), nil
}

// ListCommunityMembers is gated by FEATURE_COMMUNITIES. The BANNED and MODERATORS filters are for the owner and moderators
// only (FORBIDDEN reason=not_moderator after the community read); a filter value this server does not know is VALIDATION
// "filter" after the gate. A tampered, expired, foreign or wrong-filter page_token is VALIDATION "page_token"
// before any lookup.
func (s *Server) ListCommunityMembers(ctx context.Context, req *connect.Request[communitiesv1.ListCommunityMembersRequest]) (*connect.Response[communitiesv1.ListCommunityMembersResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "ListCommunityMembers")
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	in := MembersInput{CommunityID: m.GetCommunityId(), PageSize: m.GetPageSize(), PageToken: m.GetPageToken()}
	switch m.GetFilter() {
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_UNSPECIFIED, communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_JOINED:
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_BANNED:
		in.Filter = FilterBanned
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_MODERATORS:
		in.Filter = FilterModerators
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_REQUESTED:
		in.Filter = FilterRequested
	default:
		return nil, apierr.Validation("filter", "filter is not a known value")
	}
	page, err := s.svc.ListCommunityMembers(ctx, uid, in)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.ListCommunityMembersResponse{Members: membersToProto(page.Items), NextPageToken: page.NextPageToken}), nil
}

// membersToProto renders member rows (ListCommunityMembers and SearchCommunityMembers alike).
func membersToProto(in []MemberItem) []*communitiesv1.CommunityMember {
	items := make([]graph.ListItem, len(in))
	for i, it := range in {
		items[i] = graph.ListItem{User: it.Profile, Since: it.Since, Relationship: it.Relationship}
	}
	rows := graph.ListItemsToProto(items)
	out := make([]*communitiesv1.CommunityMember, len(rows))
	for i, r := range rows {
		out[i] = &communitiesv1.CommunityMember{User: r, Role: roleToProto(in[i].Role)}
	}
	return out
}

// SearchCommunityMembers is gated by FEATURE_COMMUNITIES (the handler's Guard, first) and then by
// FEATURE_COMMUNITY_MEMBER_SEARCH (the service, before any lookup). filter UNSPECIFIED or JOINED searches the members,
// BANNED the banned users (owner and moderators only); any other value is VALIDATION "filter". No page token.
func (s *Server) SearchCommunityMembers(ctx context.Context, req *connect.Request[communitiesv1.SearchCommunityMembersRequest]) (*connect.Response[communitiesv1.SearchCommunityMembersResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, "SearchCommunityMembers")
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	in := SearchInput{CommunityID: m.GetCommunityId(), Prefix: m.GetPrefix(), Limit: m.GetLimit()}
	switch m.GetFilter() {
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_UNSPECIFIED, communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_JOINED:
	case communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_BANNED:
		in.Filter = FilterBanned
	default:
		in.Filter = MemberFilter(-1) // the service answers VALIDATION "filter" after its flag check
	}
	items, err := s.svc.SearchCommunityMembers(ctx, uid, in)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.SearchCommunityMembersResponse{Members: membersToProto(items)}), nil
}
