package apiserver

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
)

type fakeScoreWriter struct {
	recorded []rankings.EngagementInput
	revoked  []rankings.RevokeInput
	content  []string
}

func (f *fakeScoreWriter) RecordEngagement(_ context.Context, in rankings.EngagementInput) error {
	f.recorded = append(f.recorded, in)
	return nil
}

func (f *fakeScoreWriter) RevokeEngagement(_ context.Context, in rankings.RevokeInput) error {
	f.revoked = append(f.revoked, in)
	return nil
}

func (f *fakeScoreWriter) RevokeContent(_ context.Context, postID string) error {
	f.content = append(f.content, postID)
	return nil
}

func TestRankingWriterSlot_MapsActions(t *testing.T) {
	w := &fakeScoreWriter{}
	slot := &rankingWriterSlot{w: w}
	ctx, at := context.Background(), time.Now()
	slot.onEngagement(ctx, "c", "a", "p1", false, false, "share", at)
	slot.onEngagement(ctx, "c", "a", "p2", true, false, "share", at)
	slot.onEngagement(ctx, "", "a", "p3", false, false, "unbookmark", at)
	slot.onEngagement(ctx, "c", "a", "p4", false, false, "unlike", at)
	if len(w.recorded) != 2 || w.recorded[0].Kind != rankings.EventPostShare || w.recorded[1].Kind != rankings.EventVideoShare {
		t.Fatalf("recorded = %+v", w.recorded)
	}
	if len(w.revoked) != 2 || w.revoked[0] != (rankings.RevokeInput{ActorUID: "a", ContentID: "p3", Action: "bookmark"}) || w.revoked[1].Action != "like" {
		t.Fatalf("revoked = %+v", w.revoked)
	}
}

func TestRankingPostEvents_ReplyScoresAndDeleteRevokes(t *testing.T) {
	w := &fakeScoreWriter{}
	ev := rankingPostEvents{slot: &rankingWriterSlot{w: w}, meta: &rankingsPostMetaAdapter{}}
	ctx := context.Background()
	reply := &posts.Post{ID: "r1", AuthorID: "fan", IsReply: true, ReplyToID: "p1", ReplyToAuthorID: "creator", CreatedAt: time.Now()}
	ev.Created(ctx, reply)
	// A self-reply, a root post and a reply without a known parent author never score.
	ev.Created(ctx, &posts.Post{ID: "r2", AuthorID: "creator", IsReply: true, ReplyToID: "p1", ReplyToAuthorID: "creator"})
	ev.Created(ctx, &posts.Post{ID: "p9", AuthorID: "fan"})
	ev.Created(ctx, &posts.Post{ID: "r3", AuthorID: "fan", IsReply: true, ReplyToID: "p1"})
	if len(w.recorded) != 1 {
		t.Fatalf("recorded = %+v, want only the reply to another creator", w.recorded)
	}
	got := w.recorded[0]
	if got.CreatorUID != "creator" || got.ActorUID != "fan" || got.ContentID != "p1" || got.SourceID != "r1" || got.Kind != rankings.EventPostComment {
		t.Fatalf("comment award = %+v", got)
	}
	ev.Deleted(ctx, "r1", "fan")
	if len(w.content) != 1 || w.content[0] != "r1" {
		t.Fatalf("revoked content = %v", w.content)
	}
}

type stubPostViewer struct {
	gotViewer string
	gotPostID string
	post      *posts.Post
	err       error
}

func (s *stubPostViewer) GetForViewer(_ context.Context, viewerUID, postID string) (*posts.Post, error) {
	s.gotViewer = viewerUID
	s.gotPostID = postID
	return s.post, s.err
}

func TestRankingsPostMetaAdapter_EnforcesViewerAuth(t *testing.T) {
	v := &stubPostViewer{err: posts.ErrNotFound}
	a := rankingsPostMetaAdapter{viewer: v}

	// Empty caller fails closed without querying viewer.
	if meta, err := a.RankingPostMeta(context.Background(), "", "123"); err == nil || meta != nil {
		t.Fatalf("empty caller: meta=%v err=%v, want error", meta, err)
	}
	if v.gotPostID != "" {
		t.Fatalf("empty caller should not invoke GetForViewer")
	}

	// Unauthorized/hidden post returns ErrNotFound.
	if meta, err := a.RankingPostMeta(context.Background(), "viewer1", "p-secret"); err == nil || meta != nil {
		t.Fatalf("unauthorized post: meta=%v err=%v, want error", meta, err)
	}
	if v.gotViewer != "viewer1" || v.gotPostID != "p-secret" {
		t.Fatalf("GetForViewer called with (%q, %q), want (viewer1, p-secret)", v.gotViewer, v.gotPostID)
	}

	// Authorized video post returns metadata.
	v.err = nil
	v.post = &posts.Post{
		ID:       "p-vid",
		AuthorID: "creator1",
		Media:    []posts.MediaRef{{ContentType: "video/mp4"}},
	}
	meta, err := a.RankingPostMeta(context.Background(), "viewer1", "p-vid")
	if err != nil || meta == nil || !meta.HasVideo || meta.AuthorID != "creator1" {
		t.Fatalf("authorized video post: meta=%+v err=%v", meta, err)
	}
}

func TestRankingsRollupHandler_ReadOnlyAndRecover(t *testing.T) {
	log := slog.New(slog.NewTextHandler(io.Discard, nil))

	// ReadOnly returns 204 without calling svc (nil svc would panic if reached).
	h := rankingsRollupHandler(nil, true, log, "proj")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/internal/cron/rankings-rollup", nil))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("readonly status = %d, want 204", rec.Code)
	}

	// Non-readonly with nil svc panics inside handler; mw.RecoverHTTP must catch it and return 500.
	hPanic := rankingsRollupHandler(nil, false, log, "proj")
	rec2 := httptest.NewRecorder()
	hPanic.ServeHTTP(rec2, httptest.NewRequest(http.MethodPost, "/internal/cron/rankings-rollup", nil))
	if rec2.Code != http.StatusInternalServerError {
		t.Fatalf("panic recovery status = %d, want 500", rec2.Code)
	}
}

// deadlineWriter records whether each scoring call came with a time limit.
type deadlineWriter struct{ unbounded []string }

func (w *deadlineWriter) note(ctx context.Context, what string) {
	if at, ok := ctx.Deadline(); !ok || time.Until(at) > rankWriteTimeout {
		w.unbounded = append(w.unbounded, what)
	}
}

func (w *deadlineWriter) RecordEngagement(ctx context.Context, in rankings.EngagementInput) error {
	w.note(ctx, "record "+string(in.Kind))
	return nil
}

func (w *deadlineWriter) RevokeEngagement(ctx context.Context, in rankings.RevokeInput) error {
	w.note(ctx, "revoke "+in.Action)
	return nil
}

func (w *deadlineWriter) RevokeContent(ctx context.Context, _ string) error {
	w.note(ctx, "revoke content")
	return nil
}

// Scoring runs before a like, reply or delete is answered, on a context without the request's limit: it needs its own.
func TestRankingHooks_NeverHoldTheRequest(t *testing.T) {
	w := &deadlineWriter{}
	slot := &rankingWriterSlot{w: w}
	ctx := context.WithoutCancel(context.Background())
	slot.onEngagement(ctx, "c", "a", "p1", false, false, "like", time.Now())
	slot.onEngagement(ctx, "", "a", "p1", false, false, "unlike", time.Now())
	ev := rankingPostEvents{slot: slot, meta: &rankingsPostMetaAdapter{}}
	ev.Created(ctx, &posts.Post{ID: "r1", AuthorID: "fan", IsReply: true, ReplyToID: "p1", ReplyToAuthorID: "creator"})
	ev.Deleted(ctx, "p1", "creator")
	if len(w.unbounded) != 0 {
		t.Fatalf("no time limit on: %v", w.unbounded)
	}
}
