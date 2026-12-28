package rankings

import (
	"context"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	rankingsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/rankings/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/rankings/v1/rankingsv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// Handler exposes Service over Connect-RPC.
type Handler struct {
	svc *Service
}

// NewHandler creates the Connect-RPC RankingServiceHandler.
func NewHandler(svc *Service) *Handler {
	return &Handler{svc: svc}
}

var _ rankingsv1connect.RankingServiceHandler = (*Handler)(nil)

func (h *Handler) GetLeaderboard(ctx context.Context, req *connect.Request[rankingsv1.GetLeaderboardRequest]) (*connect.Response[rankingsv1.GetLeaderboardResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	msg := req.Msg
	view, err := h.svc.GetLeaderboard(ctx, uid, fromProtoScope(msg.Scope), msg.GeoCode, fromProtoWindow(msg.Window), fromProtoCategory(msg.Category))
	if err != nil {
		return nil, err
	}
	entries := make([]*rankingsv1.LeaderboardEntry, 0, len(view.Entries))
	for _, e := range view.Entries {
		pbEntry := &rankingsv1.LeaderboardEntry{
			Rank:            e.Rank,
			PreviousRank:    e.PreviousRank,
			User:            toAuthorSnapshot(e.UID, e.Profile),
			PrimaryStrength: e.PrimaryStrength,
			TotalPoints:     e.TotalPoints,
			Breakdown:       toProtoBreakdown(e.Breakdown),
		}
		if e.ActiveBeaconID != "" {
			pbEntry.ActivePlan = &rankingsv1.ActivePlanPreview{
				BeaconId: e.ActiveBeaconID,
				Title:    e.ActivePlanTitle,
				Venue:    e.ActivePlanVenue,
				StartAt:  timestamppb.New(e.ActivePlanStart),
			}
		}
		entries = append(entries, pbEntry)
	}

	var computed *timestamppb.Timestamp
	if !view.ComputedAt.IsZero() {
		computed = timestamppb.New(view.ComputedAt)
	}
	return connect.NewResponse(&rankingsv1.GetLeaderboardResponse{
		SnapshotId:         view.SnapshotID,
		ComputedAt:         computed,
		IsStale:            view.Stale,
		ScorePolicyVersion: ScorePolicyVersion,
		Scope:              toProtoScope(view.Scope),
		GeoCode:            view.GeoCode,
		RegionLabel:        view.RegionLabel,
		Window:             toProtoWindow(view.Window),
		Category:           toProtoCategory(view.Category),
		Entries:            entries,
		ViewerRank:         toProtoViewerRank(view.Viewer),
		UpdatedAt:          timestamppb.New(view.UpdatedAt),
		NextRefreshAt:      timestamppb.New(view.NextRefreshAt),
		ScoredCreators:     view.ScoredCreators,
		MinCreators:        view.MinCreators,
	}), nil
}

func (h *Handler) GetCreatorBreakdown(ctx context.Context, req *connect.Request[rankingsv1.GetCreatorBreakdownRequest]) (*connect.Response[rankingsv1.GetCreatorBreakdownResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	view, err := h.svc.GetCreatorBreakdown(ctx, uid, req.Msg.CreatorUserId, fromProtoWindow(req.Msg.Window))
	if err != nil {
		return nil, err
	}
	resp := &rankingsv1.GetCreatorBreakdownResponse{
		User:            toAuthorSnapshot(req.Msg.CreatorUserId, view.Profile),
		PrimaryStrength: view.PrimaryStrength,
		Breakdown:       toProtoBreakdown(view.Breakdown),
		RegionLabel:     view.RegionLabel,
		Rank:            view.Rank,
	}
	for _, w := range view.Weeks {
		resp.Weeks = append(resp.Weeks, &rankingsv1.WeekPlace{Week: w.Week, Rank: w.Rank})
	}
	if view.ActivePlan != nil {
		resp.ActivePlan = &rankingsv1.ActivePlanPreview{
			BeaconId: view.ActivePlan.BeaconID,
			Title:    view.ActivePlan.Title,
			Venue:    view.ActivePlan.Venue,
			StartAt:  timestamppb.New(view.ActivePlan.StartAt),
		}
	}
	return connect.NewResponse(resp), nil
}

func (h *Handler) SetRankingRegion(ctx context.Context, req *connect.Request[rankingsv1.SetRankingRegionRequest]) (*connect.Response[rankingsv1.SetRankingRegionResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	vr, err := h.svc.SetRankingRegion(ctx, uid, req.Msg.AreaId, req.Msg.IdempotencyKey)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&rankingsv1.SetRankingRegionResponse{
		ViewerRank: toProtoViewerRank(*vr),
	}), nil
}

func (h *Handler) ClearRankingRegion(ctx context.Context, req *connect.Request[rankingsv1.ClearRankingRegionRequest]) (*connect.Response[rankingsv1.ClearRankingRegionResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	vr, err := h.svc.ClearRankingRegion(ctx, uid, req.Msg.IdempotencyKey)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&rankingsv1.ClearRankingRegionResponse{
		ViewerRank: toProtoViewerRank(*vr),
	}), nil
}

func (h *Handler) RecordContentSignal(ctx context.Context, req *connect.Request[rankingsv1.RecordContentSignalRequest]) (*connect.Response[rankingsv1.RecordContentSignalResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	var kind EventKind
	switch req.Msg.Kind {
	case rankingsv1.ContentSignalKind_CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE:
		kind = EventVideoWatch
	case rankingsv1.ContentSignalKind_CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL:
		kind = EventArticleDwell
	}
	recorded, err := h.svc.RecordContentSignal(ctx, uid, req.Msg.PostId, kind, req.Msg.IdempotencyKey)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&rankingsv1.RecordContentSignalResponse{
		Recorded: recorded,
	}), nil
}

func callerUID(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "authentication required")
	}
	return uid, nil
}

func fromProtoScope(s rankingsv1.RankingScope) Scope {
	switch s {
	case rankingsv1.RankingScope_RANKING_SCOPE_STATE:
		return ScopeState
	case rankingsv1.RankingScope_RANKING_SCOPE_GLOBAL:
		return ScopeGlobal
	case rankingsv1.RankingScope_RANKING_SCOPE_COUNTRY:
		return ScopeCountry
	default:
		return ScopeCity
	}
}

func toProtoScope(s Scope) rankingsv1.RankingScope {
	switch s {
	case ScopeState:
		return rankingsv1.RankingScope_RANKING_SCOPE_STATE
	case ScopeGlobal:
		return rankingsv1.RankingScope_RANKING_SCOPE_GLOBAL
	case ScopeCountry:
		return rankingsv1.RankingScope_RANKING_SCOPE_COUNTRY
	default:
		return rankingsv1.RankingScope_RANKING_SCOPE_CITY
	}
}

func fromProtoWindow(w rankingsv1.RankingWindow) Window {
	if w == rankingsv1.RankingWindow_RANKING_WINDOW_MONTH {
		return WindowMonth
	}
	return WindowWeek
}

func toProtoWindow(w Window) rankingsv1.RankingWindow {
	if w == WindowMonth {
		return rankingsv1.RankingWindow_RANKING_WINDOW_MONTH
	}
	return rankingsv1.RankingWindow_RANKING_WINDOW_WEEK
}

func fromProtoCategory(c rankingsv1.RankingCategory) Category {
	switch c {
	case rankingsv1.RankingCategory_RANKING_CATEGORY_PLANS:
		return CategoryPlans
	case rankingsv1.RankingCategory_RANKING_CATEGORY_VIDEOS:
		return CategoryVideos
	case rankingsv1.RankingCategory_RANKING_CATEGORY_ARTICLES:
		return CategoryArticles
	case rankingsv1.RankingCategory_RANKING_CATEGORY_POSTS:
		return CategoryPosts
	default:
		return CategoryAll
	}
}

func toProtoCategory(c Category) rankingsv1.RankingCategory {
	switch c {
	case CategoryPlans:
		return rankingsv1.RankingCategory_RANKING_CATEGORY_PLANS
	case CategoryVideos:
		return rankingsv1.RankingCategory_RANKING_CATEGORY_VIDEOS
	case CategoryArticles:
		return rankingsv1.RankingCategory_RANKING_CATEGORY_ARTICLES
	case CategoryPosts:
		return rankingsv1.RankingCategory_RANKING_CATEGORY_POSTS
	default:
		return rankingsv1.RankingCategory_RANKING_CATEGORY_ALL
	}
}

func toProtoBreakdown(b ScoreBreakdown) *rankingsv1.ScoreBreakdown {
	return &rankingsv1.ScoreBreakdown{
		PlansPoints:    b.PlansPoints,
		VideosPoints:   b.VideosPoints,
		ArticlesPoints: b.ArticlesPoints,
		PostsPoints:    b.PostsPoints,
		TotalPoints:    b.TotalPoints,
		PlansCount:     max(b.PlansCount, 0),
		VideosCount:    max(b.VideosCount, 0),
		ArticlesCount:  max(b.ArticlesCount, 0),
		PostsCount:     max(b.PostsCount, 0),
	}
}

func toProtoViewerRank(v ViewerRankView) *rankingsv1.ViewerRank {
	out := &rankingsv1.ViewerRank{
		OptedIn:        v.OptedIn,
		Rank:           v.Rank,
		TotalPoints:    v.TotalPoints,
		PointsToTop_10: v.PointsToTop10,
		PointsToNext:   v.PointsToNext,
		NextRank:       v.NextRank,
		GeoCode:        v.GeoCode,
		RegionLabel:    v.RegionLabel,
		Breakdown:      toProtoBreakdown(v.Breakdown),
	}
	if !v.GeoCooldownUntil.IsZero() {
		out.GeoCooldownUntil = timestamppb.New(v.GeoCooldownUntil)
	}
	if !v.GraceUntil.IsZero() {
		out.GraceUntil = timestamppb.New(v.GraceUntil)
	}
	return out
}

func toAuthorSnapshot(uid string, p *identity.Profile) *commonv1.AuthorSnapshot {
	if p == nil {
		return &commonv1.AuthorSnapshot{UserId: uid}
	}
	return &commonv1.AuthorSnapshot{
		UserId:               p.UserID,
		Handle:               p.Handle,
		DisplayName:          p.DisplayName,
		AvatarUrl:            p.AvatarThumbURL,
		Verified:             p.Verified,
		SubscriptionVerified: p.SubscriptionVerified,
		IsPrivate:            p.IsPrivate,
	}
}
