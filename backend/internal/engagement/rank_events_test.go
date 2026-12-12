package engagement

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type rankCall struct{ creator, actor, post, action string }

// A like, an unlike and an undone repost each reach the rankings callback, with the action that lets rankings
// award or take back the points.
func TestRankEvents_AwardAndRevoke(t *testing.T) {
	var mu sync.Mutex
	var calls []rankCall
	repo := &fakeRepo{unlikeResult: true, undoRes: UndoResult{Removed: true}}
	fp := &fakePosts{docs: map[string]*posts.Post{
		pidA: {ID: pidA, AuthorID: "author", Author: posts.AuthorSnapshot{UserID: "author"}, Kind: posts.KindPost, LikeCount: 4, RepostCount: 2},
	}, hidden: map[string]bool{}}
	m, err := New(Deps{
		Repo: repo, Posts: fp, Reader: fp, Directory: fakeDir{created: time.Now().Add(-48 * time.Hour)},
		Events: &fakeEvents{}, CacheTTL: time.Minute, AllowAnonymous: true,
		OnRankEvent: func(_ context.Context, creator, actor, post string, _, _ bool, action string, _ time.Time) {
			mu.Lock()
			calls = append(calls, rankCall{creator, actor, post, action})
			mu.Unlock()
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "viewer", SignInProvider: authn.SignInProviderGoogle})
	if _, err := m.Like(ctx, "viewer", keyOK, pidA); err != nil {
		t.Fatal(err)
	}
	if _, err := m.Unlike(ctx, "viewer", "engagement-key-0002", pidA); err != nil {
		t.Fatal(err)
	}
	if _, err := m.UndoRepost(ctx, "viewer", "engagement-key-0003", pidA); err != nil {
		t.Fatal(err)
	}
	want := []rankCall{
		{"author", "viewer", pidA, "like"},
		{"author", "viewer", pidA, "unlike"},
		{"author", "viewer", pidA, "unrepost"},
	}
	mu.Lock()
	defer mu.Unlock()
	if len(calls) != len(want) {
		t.Fatalf("calls = %+v, want %+v", calls, want)
	}
	for i := range want {
		if calls[i] != want[i] {
			t.Fatalf("call %d = %+v, want %+v", i, calls[i], want[i])
		}
	}
}
