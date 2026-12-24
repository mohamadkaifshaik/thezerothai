// server.go is the thin Connect handler: extract the caller's uid, do proto<->domain conversion, call
// Service, convert the result back. No business logic and no Firestore here (project rule: handlers stay
// thin; errors are mapped to Connect codes by pkg/platform/mw.ErrorMapping).
package graph

import (
	"context"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	graphv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// Server adapts Service to graphv1connect.GraphServiceHandler.
type Server struct {
	svc Service
}

// NewServer builds the Connect handler. Use with graphv1connect.NewGraphServiceHandler.
func NewServer(svc Service) *Server {
	return &Server{svc: svc}
}

var _ graphv1connect.GraphServiceHandler = (*Server)(nil)

func callerUID(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		// Should be unreachable: authn.IDTokenInterceptor runs before every handler.
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	return uid, nil
}

func toProtoFollowState(s FollowState) graphv1.FollowState {
	switch s {
	case FollowStateNone:
		return graphv1.FollowState_FOLLOW_STATE_NONE
	case FollowStateFollowing:
		return graphv1.FollowState_FOLLOW_STATE_FOLLOWING
	case FollowStateRequested:
		return graphv1.FollowState_FOLLOW_STATE_REQUESTED
	default:
		return graphv1.FollowState_FOLLOW_STATE_UNSPECIFIED
	}
}

func toProtoRelationship(r Relationship) *graphv1.Relationship {
	return &graphv1.Relationship{
		UserId:      r.UserID,
		FollowState: toProtoFollowState(r.FollowState),
		Blocking:    r.Blocking,
		Muting:      r.Muting,
	}
}

func toProtoRelationships(rs []Relationship) []*graphv1.Relationship {
	out := make([]*graphv1.Relationship, len(rs))
	for i, r := range rs {
		out[i] = toProtoRelationship(r)
	}
	return out
}

func toProtoAuthorSnapshot(p identity.Profile) *commonv1.AuthorSnapshot {
	return &commonv1.AuthorSnapshot{
		UserId:      p.UserID,
		Handle:      p.Handle,
		DisplayName: p.DisplayName,
		// AuthorSnapshot.avatar_url is documented as the 96px thumbnail (common.proto).
		AvatarUrl: p.AvatarThumbURL,
		Verified:  p.Verified,
		// The lock badge, from the profile this list already hydrated (0 extra
		// reads). Display only, never an access decision; at most as stale as the Directory cache (CACHE_TTL, 60 s). Set ONLY here:
		// the frozen copies (posts.v1.Post.author, EmbeddedPost.author, Notification.actor) leave it false.
		IsPrivate: p.IsPrivate,
	}
}

func toProtoListItem(item ListItem) *graphv1.UserListItem {
	if item.Unavailable {
		// Only the id the caller already holds in its own blocked/muted array: no handle, name, avatar or bio of an account
		// that blocked the caller ever leaves the server.
		return &graphv1.UserListItem{
			User:         &commonv1.AuthorSnapshot{UserId: item.User.UserID},
			Relationship: toProtoRelationship(item.Relationship),
			Unavailable:  true,
		}
	}
	out := &graphv1.UserListItem{
		User:         toProtoAuthorSnapshot(item.User),
		Relationship: toProtoRelationship(item.Relationship),
		// The public bio from the same hydrated profile as `user`: no extra read, at most as stale as the Directory cache.
		Bio: item.User.Bio,
	}
	if !item.Since.IsZero() {
		out.Since = timestamppb.New(item.Since)
	}
	return out
}

func toProtoListItems(items []ListItem) []*graphv1.UserListItem {
	out := make([]*graphv1.UserListItem, len(items))
	for i, it := range items {
		out[i] = toProtoListItem(it)
	}
	return out
}

func (s *Server) Follow(ctx context.Context, req *connect.Request[graphv1.FollowRequest]) (*connect.Response[graphv1.FollowResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Follow(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.FollowResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) Unfollow(ctx context.Context, req *connect.Request[graphv1.UnfollowRequest]) (*connect.Response[graphv1.UnfollowResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Unfollow(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.UnfollowResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) Block(ctx context.Context, req *connect.Request[graphv1.BlockRequest]) (*connect.Response[graphv1.BlockResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Block(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.BlockResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) Unblock(ctx context.Context, req *connect.Request[graphv1.UnblockRequest]) (*connect.Response[graphv1.UnblockResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Unblock(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.UnblockResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) Mute(ctx context.Context, req *connect.Request[graphv1.MuteRequest]) (*connect.Response[graphv1.MuteResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Mute(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.MuteResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) Unmute(ctx context.Context, req *connect.Request[graphv1.UnmuteRequest]) (*connect.Response[graphv1.UnmuteResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	rel, err := s.svc.Unmute(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetUserId())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&graphv1.UnmuteResponse{Relationship: toProtoRelationship(rel)}), nil
}

func (s *Server) GetRelationships(ctx context.Context, req *connect.Request[graphv1.GetRelationshipsRequest]) (*connect.Response[graphv1.GetRelationshipsResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.GetRelationshipsResponse, error) {
		rels, err := s.svc.GetRelationships(ctx, uid, req.Msg.GetUserIds())
		if err != nil {
			return nil, err
		}
		return &graphv1.GetRelationshipsResponse{Relationships: toProtoRelationships(rels)}, nil
	})
}

//nolint:dupl // mirrors ListFollowing over distinct generated proto types
func (s *Server) ListFollowers(ctx context.Context, req *connect.Request[graphv1.ListFollowersRequest]) (*connect.Response[graphv1.ListFollowersResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListFollowersResponse, error) {
		page, err := s.svc.ListFollowers(ctx, uid, req.Msg.GetUserId(), req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListFollowersResponse{Users: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

//nolint:dupl // mirrors ListFollowers over distinct generated proto types
func (s *Server) ListFollowing(ctx context.Context, req *connect.Request[graphv1.ListFollowingRequest]) (*connect.Response[graphv1.ListFollowingResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListFollowingResponse, error) {
		page, err := s.svc.ListFollowing(ctx, uid, req.Msg.GetUserId(), req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListFollowingResponse{Users: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

//nolint:dupl // mirrors ListFollowers over distinct generated proto types
func (s *Server) ListMutuals(ctx context.Context, req *connect.Request[graphv1.ListMutualsRequest]) (*connect.Response[graphv1.ListMutualsResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListMutualsResponse, error) {
		page, err := s.svc.ListMutuals(ctx, uid, req.Msg.GetUserId(), req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListMutualsResponse{Users: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

func (s *Server) ListBlockedUsers(ctx context.Context, req *connect.Request[graphv1.ListBlockedUsersRequest]) (*connect.Response[graphv1.ListBlockedUsersResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListBlockedUsersResponse, error) {
		page, err := s.svc.ListBlockedUsers(ctx, uid, req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListBlockedUsersResponse{Users: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

func (s *Server) ListMutedUsers(ctx context.Context, req *connect.Request[graphv1.ListMutedUsersRequest]) (*connect.Response[graphv1.ListMutedUsersResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListMutedUsersResponse, error) {
		page, err := s.svc.ListMutedUsers(ctx, uid, req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListMutedUsersResponse{Users: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

// respond resolves the caller uid, runs fn and wraps the result; on error the response is discarded.
func respond[M any](ctx context.Context, fn func(uid string) (*M, error)) (*connect.Response[M], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	msg, err := fn(uid)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(msg), nil
}

// ListFollowRequests and RespondToFollowRequest sit behind the gate, applied in the service layer
// (follow_requests.go): FEATURE_GRAPH, then private_accounts not globally off or the caller protected now; a refusal is
// FEATURE_DISABLED feature=private_accounts.
func (s *Server) ListFollowRequests(ctx context.Context, req *connect.Request[graphv1.ListFollowRequestsRequest]) (*connect.Response[graphv1.ListFollowRequestsResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListFollowRequestsResponse, error) {
		page, err := s.svc.ListFollowRequests(ctx, uid, req.Msg.GetPageSize(), req.Msg.GetPageToken())
		return &graphv1.ListFollowRequestsResponse{Requests: toProtoListItems(page.Items), NextPageToken: page.NextPageToken}, err
	})
}

func (s *Server) RespondToFollowRequest(ctx context.Context, req *connect.Request[graphv1.RespondToFollowRequestRequest]) (*connect.Response[graphv1.RespondToFollowRequestResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.RespondToFollowRequestResponse, error) {
		rel, err := s.svc.RespondToFollowRequest(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetRequesterUserId(), req.Msg.GetAccept())
		if err != nil {
			return nil, err
		}
		return &graphv1.RespondToFollowRequestResponse{Relationship: toProtoRelationship(rel)}, nil
	})
}

// ListSimilarUsers is behind FEATURE_GRAPH and FEATURE_FOLLOW_SUGGESTIONS; the logic is in similar.go.
func (s *Server) ListSimilarUsers(ctx context.Context, req *connect.Request[graphv1.ListSimilarUsersRequest]) (*connect.Response[graphv1.ListSimilarUsersResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListSimilarUsersResponse, error) {
		items, err := s.svc.ListSimilarUsers(ctx, uid, req.Msg.GetUserId(), req.Msg.GetMaxResults())
		return &graphv1.ListSimilarUsersResponse{Users: toProtoListItems(items)}, err
	})
}

// SearchFollowing is behind FEATURE_GRAPH; the logic is in search_following.go.
func (s *Server) SearchFollowing(ctx context.Context, req *connect.Request[graphv1.SearchFollowingRequest]) (*connect.Response[graphv1.SearchFollowingResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.SearchFollowingResponse, error) {
		items, err := s.svc.SearchFollowing(ctx, uid, req.Msg.GetQuery(), req.Msg.GetLimit())
		return &graphv1.SearchFollowingResponse{Users: toProtoListItems(items)}, err
	})
}

// ListCommonGround is behind FEATURE_GRAPH; the logic is in common_ground.go.
func (s *Server) ListCommonGround(ctx context.Context, req *connect.Request[graphv1.ListCommonGroundRequest]) (*connect.Response[graphv1.ListCommonGroundResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListCommonGroundResponse, error) {
		rows, err := s.svc.ListCommonGround(ctx, uid, req.Msg.GetUserIds(), req.Msg.GetIncludeHosting())
		if err != nil {
			return nil, err
		}
		out := &graphv1.ListCommonGroundResponse{People: make([]*graphv1.CommonGround, len(rows))}
		for i, r := range rows {
			out.People[i] = toProtoCommonGround(r)
		}
		return out, nil
	})
}

func toProtoCommonGround(r CommonGround) *graphv1.CommonGround {
	out := &graphv1.CommonGround{
		UserId: r.UserID, Plan: toProtoCommonPlan(r.Plan), Hosting: toProtoCommonPlan(r.Hosting),
		FollowedByCount: int32(r.FollowedByCount), //nolint:gosec // at most 30
	}
	if c := r.Community; c != nil {
		out.Community = &graphv1.CommonCommunity{CommunityId: c.ID, Name: c.Name}
	}
	for _, p := range r.FollowedBy {
		out.FollowedBy = append(out.FollowedBy, toProtoAuthorSnapshot(p))
	}
	return out
}

func toProtoCommonPlan(p *CommonPlan) *graphv1.CommonPlan {
	if p == nil {
		return nil
	}
	return &graphv1.CommonPlan{BeaconId: p.BeaconID, Title: p.Title, StartAt: timestamppb.New(p.StartAt), Asked: p.Asked}
}

// GetProfileRelationship is behind FEATURE_GRAPH like every GraphService RPC; the logic is in
// relationship.go.
// It reads the caller graph and the edge doc (plus the Directory profile if cold and the target graph on
// blockedByOverflow) and writes nothing.
func (s *Server) GetProfileRelationship(ctx context.Context, req *connect.Request[graphv1.GetProfileRelationshipRequest]) (*connect.Response[graphv1.GetProfileRelationshipResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.GetProfileRelationshipResponse, error) {
		pr, err := s.svc.GetProfileRelationship(ctx, uid, req.Msg.GetUserId())
		if err != nil {
			return nil, err
		}
		return &graphv1.GetProfileRelationshipResponse{Relationship: toProtoRelationship(pr.Relationship), FollowedBy: pr.FollowedBy}, nil
	})
}

// ListSuggestedUsers is behind FEATURE_GRAPH and FEATURE_FOLLOW_SUGGESTIONS on for the caller; the
// logic is in suggestions.go. Reads are bounded: the caller graph, at most EdgeLimit follow edges (default 20) and at most 10 hydrated
// profiles; a warm hit is re-filtered against the 60 s snapshot (L-1). It writes nothing. At
// most 5 rows, no cursor, Since unset, possibly none.
func (s *Server) ListSuggestedUsers(ctx context.Context, req *connect.Request[graphv1.ListSuggestedUsersRequest]) (*connect.Response[graphv1.ListSuggestedUsersResponse], error) {
	return respond(ctx, func(uid string) (*graphv1.ListSuggestedUsersResponse, error) {
		items, err := s.svc.ListSuggestedUsers(ctx, uid, req.Msg.GetMaxResults())
		if err != nil {
			return nil, err
		}
		return &graphv1.ListSuggestedUsersResponse{Users: toProtoListItems(items)}, nil
	})
}
