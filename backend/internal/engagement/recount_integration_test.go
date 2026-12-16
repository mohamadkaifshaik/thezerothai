//go:build integration

package engagement

import (
	"context"
	"encoding/json"
	"fmt"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// TestRepo_EngagementRecount (E-05): the doc counts opsctl recount-likes / recount-reposts compare against, and the
// shard-aware repair of likeCount and repostCount.
func TestRepo_EngagementRecount(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, other = "0000000000000000081", "0000000000000000082"
	e.seedPost(t, pid, "author", 7, 5) // drifted: 2 likes, 1 repost exist
	e.seedPost(t, other, "author", 0, 0)
	for _, uid := range []string{"u1", "u2"} {
		if _, err := e.repo.Like(ctx, LikeParams{UID: uid, PostID: pid}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := e.repo.Like(ctx, LikeParams{UID: "u3", PostID: other}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.client.Doc("reposts/"+pid+"_u4").Set(ctx, map[string]any{"postId": pid, "uid": "u4"}); err != nil {
		t.Fatal(err)
	}

	likes, err := e.repo.CountLikes(ctx, pid)
	if err != nil || likes != 2 {
		t.Fatalf("CountLikes = %d %v, want 2", likes, err)
	}
	reposts, err := e.repo.CountReposts(ctx, pid)
	if err != nil || reposts != 1 {
		t.Fatalf("CountReposts = %d %v, want 1", reposts, err)
	}

	stored, found, err := e.posts.StoredEngagementCount(ctx, pid, posts.EngagementLikes)
	if err != nil || !found || stored.Total() != 9 { // seeded 7, plus the two likes
		t.Fatalf("stored likes = %+v %v %v, want 9", stored, found, err)
	}
	if err := e.posts.SetEngagementCount(ctx, pid, posts.EngagementLikes, likes); err != nil {
		t.Fatal(err)
	}
	if err := e.posts.SetEngagementCount(ctx, pid, posts.EngagementReposts, reposts); err != nil {
		t.Fatal(err)
	}
	if got := e.intField(t, "posts/"+pid, "likeCount"); got != 2 {
		t.Errorf("likeCount = %d, want 2", got)
	}
	if got := e.intField(t, "posts/"+pid, "repostCount"); got != 1 {
		t.Errorf("repostCount = %d, want 1", got)
	}
	if _, found, err := e.posts.StoredEngagementCount(ctx, "0000000000000000083", posts.EngagementReposts); err != nil || found {
		t.Fatalf("missing post: found=%v err=%v", found, err)
	}
	if err := e.posts.SetEngagementCount(ctx, "0000000000000000083", posts.EngagementLikes, 1); err == nil {
		t.Fatal("SetEngagementCount on a missing post must fail")
	}
}

// TestJobs_PostDeleteClearsLikersRecent (E-16): the post_delete job drops the deleted post's id from each liker's
// userLikes.recent and leaves their other likes alone.
func TestJobs_PostDeleteClearsLikersRecent(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, keep = "0000000000000000091", "0000000000000000092"
	e.seedPost(t, pid, "author", 0, 0)
	e.seedPost(t, keep, "author", 0, 0)
	for _, uid := range []string{"u1", "u2"} {
		if _, err := e.repo.Like(ctx, LikeParams{UID: uid, PostID: pid}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := e.repo.Like(ctx, LikeParams{UID: "u1", PostID: keep}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.client.Doc("posts/" + pid).Delete(ctx); err != nil {
		t.Fatal(err)
	}

	j := NewJobs(e.repo, idleCleanup{}, stubGone{}, &stubPub{})
	msg, _ := json.Marshal(map[string]any{"kind": JobKindPostDelete, "uid": "author", "postId": pid})
	if outcome, err := j.Handle(ctx, msg); err != nil || outcome != "done" {
		t.Fatalf("outcome=%q err=%v, want done", outcome, err)
	}
	if n, err := e.repo.CountLikes(ctx, pid); err != nil || n != 0 {
		t.Fatalf("likes left = %d %v, want 0", n, err)
	}
	recent := func(uid string) string {
		s, err := e.client.Doc("userLikes/" + uid).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		v, _ := s.DataAt("recent")
		return fmt.Sprint(v)
	}
	if got := recent("u1"); got != "["+keep+"]" {
		t.Errorf("u1 recent = %s, want only the live post", got)
	}
	if got := recent("u2"); got != "[]" {
		t.Errorf("u2 recent = %s, want empty", got)
	}
}
