package apiserver

import (
	"context"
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
