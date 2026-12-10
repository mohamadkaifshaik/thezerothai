// server.go is the thin Connect handler for EngagementService: caller uid, the FEATURE_POSTS and
// FEATURE_ENGAGEMENT flags, Service, response mapping. No business logic and no Firestore here.
package engagement

import (
	"context"
	"time"

	"connectrpc.com/connect"

	engagementv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// rpcDeadline bounds one engagement call (<= 10 s); the transaction itself has 5 s.
const rpcDeadline = 8 * time.Second

// Server adapts Service to engagementv1connect.EngagementServiceHandler.
type Server struct {
	engagementv1connect.UnimplementedEngagementServiceHandler
	svc       Service
	bookmarks Bookmarks
	likes     LikesList
	polls     Polls
	shares    PostShares
	// impressions is RecordImpressions (F1 post views).
	impressions Impressions
	flags       posts.FlagChecker
	// plans hydrates Post.beacon on ListBookmarks and ListLikedPosts (posts.HydrateBeacons, set by SetBeaconPlans after
	// beacons is built); nil renders every plan card unavailable (fail closed).
	plans posts.BeaconPlans
	// stories hydrates Post.story the same way (posts.HydrateStories, SetStorySummaries); nil renders no story.
	stories posts.StorySummaries
}

// SetBeaconPlans wires the plan reader that hydrates Post.beacon on the owner lists. Called once by apiserver, before
// ListenAndServe (beacons is built after engagement).
func (s *Server) SetBeaconPlans(p posts.BeaconPlans) { s.plans = p }

// SetStorySummaries wires the Full Story summaries of the owner lists (apiserver).
func (s *Server) SetStorySummaries(st posts.StorySummaries) { s.stories = st }

// hydrateBeacons is posts.HydrateBeacons for one owner-list page, deciding every plan card for the caller as the
// timeline does. withheld rows are left out: their placeholder carries no card, so their plans are never read.
// Cost: at most one batched Previews read (one GetAll of the page's distinct plans) per page, and none when no kept row
// carries a plan or FEATURE_POST_BEACON_EMBED is globally off.
func (s *Server) hydrateBeacons(ctx context.Context, vs posts.ViewerSet, uid string, ps []*posts.Post, withheld func(i int) bool) posts.ViewerSet {
	kept := make([]*posts.Post, 0, len(ps))
	for i, p := range ps {
		if !withheld(i) {
			kept = append(kept, p)
		}
	}
	vs = posts.HydrateBeacons(ctx, s.flags, s.plans, vs, uid, kept...)
	return posts.HydrateStories(ctx, s.flags, s.stories, vs, kept...) // one batch story read, none without stories
}

// ServerOption customises NewServer.
type ServerOption func(*Server)

// WithBookmarks supplies the bookmark service behind AddBookmark and RemoveBookmark. Without it both answer
// Unimplemented after the flag gate.
func WithBookmarks(b Bookmarks) ServerOption { return func(s *Server) { s.bookmarks = b } }

// WithLikesList supplies the likes-list service behind ListLikedPosts, overriding the default: NewServer
// already uses svc when it implements LikesList (the Module does), so apiserver needs no extra wiring. Without either,
// ListLikedPosts answers Unimplemented after the flag gate.
func WithLikesList(l LikesList) ServerOption { return func(s *Server) { s.likes = l } }

// WithPolls supplies the poll service behind VotePoll, overriding the default: NewServer already uses svc when it
// implements Polls (the Module does). Without either, VotePoll answers Unimplemented after the flag gate.
func WithPolls(p Polls) ServerOption { return func(s *Server) { s.polls = p } }

// NewServer builds the Connect handler. Use with engagementv1connect.NewEngagementServiceHandler.
func NewServer(svc Service, fc posts.FlagChecker, opts ...ServerOption) *Server {
	s := &Server{svc: svc, flags: fc}
	if l, ok := svc.(LikesList); ok {
		s.likes = l
	}
	if p, ok := svc.(Polls); ok {
		s.polls = p
	}
	if p, ok := svc.(PostShares); ok {
		s.shares = p
	}
	if p, ok := svc.(Impressions); ok {
		s.impressions = p
	}
	for _, o := range opts {
		o(s)
	}
	return s
}

var _ engagementv1connect.EngagementServiceHandler = (*Server)(nil)

// guard runs FEATURE_POSTS (the posts guard) and FEATURE_ENGAGEMENT, in that order, without reading Firestore itself,
// and returns the caller's uid with a deadline-bound context.
func (s *Server) guard(ctx context.Context) (context.Context, context.CancelFunc, string, error) {
	if err := posts.GuardFeature(ctx, s.flags); err != nil {
		return nil, nil, "", err
	}
	uid, _ := authn.UIDFromContext(ctx) // GuardFeature proved it is set
	if err := flags.Guard(ctx, s.flags.Enabled, uid, FlagName); err != nil {
		return nil, nil, "", err
	}
	ctx, cancel := context.WithTimeout(ctx, rpcDeadline)
	return ctx, cancel, uid, nil
}

func toProto(r Result) *engagementv1.PostEngagement {
	return &engagementv1.PostEngagement{
		PostId: r.PostID, LikeCount: r.LikeCount, RepostCount: r.RepostCount,
		LikedByViewer: r.LikedByViewer, RepostedByViewer: r.RepostedByViewer, ShareCount: r.ShareCount,
	}
}

// call is the shared RPC shell: guard, run the service method, hand back the result.
func (s *Server) call(ctx context.Context, fn func(context.Context, string) (Result, error)) (Result, error) {
	ctx, cancel, uid, err := s.guard(ctx)
	if err != nil {
		return Result{}, err
	}
	defer cancel()
	return fn(ctx, uid)
}

// LikePost implements the RPC; the rules are Service.Like.
//
//nolint:dupl // mirrors the sibling RPCs over distinct generated proto types
func (s *Server) LikePost(ctx context.Context, req *connect.Request[engagementv1.LikePostRequest]) (*connect.Response[engagementv1.LikePostResponse], error) {
	r, err := s.call(ctx, func(ctx context.Context, uid string) (Result, error) {
		return s.svc.Like(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetPostId())
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&engagementv1.LikePostResponse{Engagement: toProto(r)}), nil
}

// UnlikePost implements the RPC; the rules are Service.Unlike.
//
//nolint:dupl // mirrors the sibling RPCs over distinct generated proto types
func (s *Server) UnlikePost(ctx context.Context, req *connect.Request[engagementv1.UnlikePostRequest]) (*connect.Response[engagementv1.UnlikePostResponse], error) {
	r, err := s.call(ctx, func(ctx context.Context, uid string) (Result, error) {
		return s.svc.Unlike(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetPostId())
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&engagementv1.UnlikePostResponse{Engagement: toProto(r)}), nil
}

// RepostPost implements the RPC; the rules are Service.Repost.
func (s *Server) RepostPost(ctx context.Context, req *connect.Request[engagementv1.RepostPostRequest]) (*connect.Response[engagementv1.RepostPostResponse], error) {
	r, err := s.call(ctx, func(ctx context.Context, uid string) (Result, error) {
		return s.svc.Repost(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetPostId())
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&engagementv1.RepostPostResponse{Engagement: toProto(r), RepostPostId: r.RepostPostID}), nil
}

// UndoRepost implements the RPC; the rules are Service.UndoRepost.
//
//nolint:dupl // mirrors the sibling RPCs over distinct generated proto types
func (s *Server) UndoRepost(ctx context.Context, req *connect.Request[engagementv1.UndoRepostRequest]) (*connect.Response[engagementv1.UndoRepostResponse], error) {
	r, err := s.call(ctx, func(ctx context.Context, uid string) (Result, error) {
		return s.svc.UndoRepost(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetPostId())
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&engagementv1.UndoRepostResponse{Engagement: toProto(r)}), nil
}
