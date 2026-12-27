package apiserver

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"

	"connectrpc.com/connect"

	articlesv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	engagementv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	graphv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	identityv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	messagingv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	moderationv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	notificationsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
	postsv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	timelinev1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1/timelinev1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// TestPostsBuckets_AreWiredAtTheADR0010Rates: through the config Build wires, the Nth call of a minute is
// allowed and the N+1th is RATE_LIMITED, per procedure, with the agreed numbers (home 6, user timeline
// 30, create 10, delete 20, GetPost 60 = the default bucket). Each bucket is independent: exhausting one
// procedure does not affect another.
func TestPostsBuckets_AreWiredAtTheADR0010Rates(t *testing.T) {
	tests := []struct {
		name string
		proc string
		n    int
	}{
		{"home timeline 15/min", timelinev1connect.TimelineServiceGetHomeTimelineProcedure, 15},
		{"user timeline 30/min", timelinev1connect.TimelineServiceGetUserTimelineProcedure, 30},
		{"create post 10/min", postsv1connect.PostServiceCreatePostProcedure, 10},
		{"delete post 20/min", postsv1connect.PostServiceDeletePostProcedure, 20},
		{"report content 5/min (ADR-0016)", moderationv1connect.ModerationServiceReportContentProcedure, 5},
		{"add bookmark 30/min (ADR-0023, shared with remove)", engagementv1connect.EngagementServiceAddBookmarkProcedure, 30},
		{"list bookmarks 10/min (ADR-0023)", engagementv1connect.EngagementServiceListBookmarksProcedure, 10},
		{"list suggested users 10/min (ADR-0024 D10)", graphv1connect.GraphServiceListSuggestedUsersProcedure, 10},
		{"list liked posts 10/min (ADR-0024 D10)", engagementv1connect.EngagementServiceListLikedPostsProcedure, 10},
		{"get profile relationship 60/min (ADR-0024 D10, own bucket)", graphv1connect.GraphServiceGetProfileRelationshipProcedure, 60},
		{"list follow requests 20/min (ADR-0025 D13, the graph list bucket)", graphv1connect.GraphServiceListFollowRequestsProcedure, 20},
		{"respond to follow request 60/min (ADR-0025 D13, own bucket)", graphv1connect.GraphServiceRespondToFollowRequestProcedure, 60},
		{"delete account 10/min (account changes)", identityv1connect.IdentityServiceDeleteAccountProcedure, 10},
		{"register device 20/min", notificationsv1connect.NotificationServiceRegisterDeviceProcedure, 20},
		{"realtime ticket 10/min", messagingv1connect.MessagingServiceCreateRealtimeTicketProcedure, 10},
		{"vote on a challenge 30/min (as a like)", moderationv1connect.ChallengeServiceVoteChallengeProcedure, 30},
		{"get post 60/min (default bucket)", postsv1connect.PostServiceGetPostProcedure, 60},
	}
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 60
	cfg.RateLimit.PerIPPerMinute = 100000
	cfg.RateLimit.LikesPerUserPerMinute = 30
	rl := RateLimitConfig(cfg)

	setUID := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			return next(authn.WithClaims(ctx, authn.Claims{UID: "uid-posts", SignInProvider: authn.SignInProviderGoogle}), req)
		}
	})
	opts := connect.WithInterceptors(setUID, ratelimit.Interceptor(rl))
	mux := http.NewServeMux()
	for _, tt := range tests {
		mux.Handle(tt.proc, connect.NewUnaryHandler(tt.proc,
			func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
				return connect.NewResponse(&commonv1.ErrorDetail{}), nil
			}, opts))
	}
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	invoke := func(proc string) error {
		c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc)
		_, err := c.CallUnary(context.Background(), connect.NewRequest(&commonv1.ErrorDetail{}))
		return err
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			for i := 1; i <= tt.n; i++ {
				if err := invoke(tt.proc); err != nil {
					t.Fatalf("call %d of %d must pass: %v", i, tt.n, err)
				}
			}
			err := invoke(tt.proc)
			var ce *connect.Error
			if !errors.As(err, &ce) || ce.Code() != connect.CodeResourceExhausted {
				t.Fatalf("call %d: err = %v, want ResourceExhausted", tt.n+1, err)
			}
			var detail *commonv1.ErrorDetail
			for _, d := range ce.Details() {
				if v, verr := d.Value(); verr == nil {
					if ed, ok := v.(*commonv1.ErrorDetail); ok {
						detail = ed
					}
				}
			}
			if detail == nil {
				t.Fatal("rejection carries no ErrorDetail")
			}
			if detail.GetReason() != commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED {
				t.Errorf("reason = %v, want RATE_LIMITED", detail.GetReason())
			}
			if detail.GetRetryAfter() == nil || detail.GetRetryAfter().AsDuration() <= 0 {
				t.Errorf("retry_after = %v, want a positive duration", detail.GetRetryAfter())
			}
		})
	}
}

// TestScheduledBuckets_ShareTheCreatePostBucket: SchedulePost and CancelScheduledPost draw on the SAME
// 10/min bucket as CreatePost, so a user's creates, schedules and cancels together cannot exceed it, while
// ListScheduledPosts is a read on the 60/min default bucket and is not starved by an exhausted create bucket.
func TestScheduledBuckets_ShareTheCreatePostBucket(t *testing.T) {
	procs := []string{
		postsv1connect.PostServiceCreatePostProcedure,
		postsv1connect.PostServiceSchedulePostProcedure,
		postsv1connect.PostServiceCancelScheduledPostProcedure,
		postsv1connect.PostServiceListScheduledPostsProcedure,
		postsv1connect.PostServicePublishScheduledPostNowProcedure,
		postsv1connect.PostServiceUpdateScheduledPostProcedure,
	}
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.PerUserPerMinute = 60
	cfg.RateLimit.PerIPPerMinute = 100000
	rl := RateLimitConfig(cfg)

	for _, p := range []string{postsv1connect.PostServiceSchedulePostProcedure, postsv1connect.PostServiceCancelScheduledPostProcedure, postsv1connect.PostServicePublishScheduledPostNowProcedure, postsv1connect.PostServiceUpdateScheduledPostProcedure} {
		if rl.PerProcedure[p] == nil || rl.PerProcedure[p] != rl.PerProcedure[postsv1connect.PostServiceCreatePostProcedure] {
			t.Errorf("%s does not use the CreatePost limiter instance", p)
		}
	}
	if _, has := rl.PerProcedure[postsv1connect.PostServiceListScheduledPostsProcedure]; has {
		t.Error("ListScheduledPosts must use the default read bucket, not a dedicated one")
	}
	setUID := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			return next(authn.WithClaims(ctx, authn.Claims{UID: "uid-sched", SignInProvider: authn.SignInProviderGoogle}), req)
		}
	})
	opts := connect.WithInterceptors(setUID, ratelimit.Interceptor(rl))
	mux := http.NewServeMux()
	for _, p := range procs {
		mux.Handle(p, connect.NewUnaryHandler(p,
			func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
				return connect.NewResponse(&commonv1.ErrorDetail{}), nil
			}, opts))
	}
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	invoke := func(proc string) error {
		c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc)
		_, err := c.CallUnary(context.Background(), connect.NewRequest(&commonv1.ErrorDetail{}))
		return err
	}

	// 4 creates + 2 schedules + 2 cancels + 1 post now + 1 edit = the 10 calls of the minute, in any mix.
	mix := []string{procs[0], procs[1], procs[2], procs[0], procs[1], procs[2], procs[4], procs[0], procs[5], procs[0]}
	for i, p := range mix {
		if err := invoke(p); err != nil {
			t.Fatalf("call %d (%s) must pass: %v", i+1, p, err)
		}
	}
	for _, p := range append(procs[:3:3], procs[4:]...) {
		var ce *connect.Error
		if err := invoke(p); !errors.As(err, &ce) || ce.Code() != connect.CodeResourceExhausted {
			t.Errorf("%s after 10 shared calls: err = %v, want ResourceExhausted", p, err)
		}
	}
	if err := invoke(procs[3]); err != nil {
		t.Errorf("ListScheduledPosts must not draw on the create bucket: %v", err)
	}
}

// TestBookmarkBuckets_AddAndRemoveShareOne: AddBookmark and RemoveBookmark draw on the SAME per-user
// bucket (RATE_LIMIT_BOOKMARKS_PER_MIN), and ListBookmarks has its own (RATE_LIMIT_BOOKMARKS_LIST_PER_MIN).
func TestBookmarkBuckets_AddAndRemoveShareOne(t *testing.T) {
	rl := RateLimitConfig(defaultRateLimitCfg())
	add := rl.PerProcedure[engagementv1connect.EngagementServiceAddBookmarkProcedure]
	rem := rl.PerProcedure[engagementv1connect.EngagementServiceRemoveBookmarkProcedure]
	list := rl.PerProcedure[engagementv1connect.EngagementServiceListBookmarksProcedure]
	if add == nil || add != rem {
		t.Error("AddBookmark and RemoveBookmark must share one limiter instance")
	}
	if list == nil || list == add {
		t.Error("ListBookmarks must have its own limiter")
	}
}

// TestPublishArticle_DrawsOnTheCreatePostBucket: publishing an article creates a post, so PublishArticle and CreatePost
// draw on one per-minute budget, in either order, through the real interceptor. SaveArticle is an autosave (the editor saves
// after every pause in typing), so it stays on the default bucket and neither spends nor waits on the post budget.
func TestPublishArticle_DrawsOnTheCreatePostBucket(t *testing.T) {
	create := postsv1connect.PostServiceCreatePostProcedure
	publish := articlesv1connect.ArticleServicePublishArticleProcedure
	save := articlesv1connect.ArticleServiceSaveArticleProcedure
	for _, tt := range []struct{ name, first, second string }{
		{"creates then publish", create, publish},
		{"publishes then create", publish, create},
	} {
		t.Run(tt.name, func(t *testing.T) {
			cfg := defaultRateLimitCfg()
			cfg.RateLimit.PerUserPerMinute = 60
			cfg.RateLimit.PerIPPerMinute = 100000
			rl := RateLimitConfig(cfg)
			setUID := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
				return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
					return next(authn.WithClaims(ctx, authn.Claims{UID: "uid-article", SignInProvider: authn.SignInProviderGoogle}), req)
				}
			})
			opts := connect.WithInterceptors(setUID, ratelimit.Interceptor(rl))
			mux := http.NewServeMux()
			for _, p := range []string{create, publish, save} {
				mux.Handle(p, connect.NewUnaryHandler(p,
					func(context.Context, *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
						return connect.NewResponse(&commonv1.ErrorDetail{}), nil
					}, opts))
			}
			srv := httptest.NewServer(mux)
			t.Cleanup(srv.Close)
			invoke := func(proc string) error {
				c := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc)
				_, err := c.CallUnary(context.Background(), connect.NewRequest(&commonv1.ErrorDetail{}))
				return err
			}
			// The whole minute's budget goes through the first procedure, so the second one finds it spent.
			for i := 0; i < cfg.RateLimit.PostCreatePerMinute; i++ {
				if err := invoke(tt.first); err != nil {
					t.Fatalf("call %d to %s must pass: %v", i+1, tt.first, err)
				}
			}
			var ce *connect.Error
			if err := invoke(tt.second); !errors.As(err, &ce) || ce.Code() != connect.CodeResourceExhausted {
				t.Errorf("%s after the budget went through %s: err = %v, want ResourceExhausted", tt.second, tt.first, err)
			}
			if err := invoke(save); err != nil {
				t.Errorf("SaveArticle must not draw on the post budget: %v", err)
			}
		})
	}
}
