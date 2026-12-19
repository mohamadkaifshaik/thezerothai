//go:build integration

package engagement

import (
	"context"
	"sync"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// repostState is what one user's repost of pid left behind: reposts docs, REPOST posts and the counters.
func (e *repoEnv) repostState(t *testing.T, pid, uid string) (docs, repostPosts int64) {
	t.Helper()
	ctx := context.Background()
	if e.exists(t, "reposts/"+pid+"_"+uid) {
		docs = 1
	}
	all, err := e.client.Collection("posts").Where("authorId", "==", uid).Where("repostOfId", "==", pid).Documents(ctx).GetAll()
	if err != nil {
		t.Fatalf("list REPOST posts: %v", err)
	}
	return docs, int64(len(all))
}

func (e *repoEnv) repostOnce(t *testing.T, pid, uid string, known int64) *posts.Post {
	t.Helper()
	res, err := e.repo.Repost(context.Background(), RepostParams{UID: uid, Original: &posts.Post{ID: pid, AuthorID: "author", RepostCount: known},
		Author: posts.AuthorSnapshot{UserID: uid, Handle: "h"}})
	if err != nil || res.Post == nil {
		t.Fatalf("Repost: %+v %v", res, err)
	}
	return res.Post
}

// One person reposting and undoing in quick succession from several devices: whatever order the calls land in,
// repostCount matches the reposts docs, every reposts doc has exactly its REPOST post and no REPOST post is left
// without one (an orphan would stay in followers' feeds), and postsCount agrees.
func TestRepo_RacingRepostUndoLeavesCountMatchingDocs(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, uid, rounds = "0000000000000000041", "racer", 12
	e.seedPost(t, pid, "author", 0, 0)
	if _, err := e.client.Doc("users/"+uid).Set(ctx, map[string]any{"postsCount": int64(0)}); err != nil {
		t.Fatal(err)
	}

	var wg sync.WaitGroup
	for i := 0; i < rounds; i++ {
		wg.Add(2)
		go func() {
			defer wg.Done()
			if _, err := e.repo.Repost(ctx, RepostParams{UID: uid, Original: &posts.Post{ID: pid, AuthorID: "author"},
				Author: posts.AuthorSnapshot{UserID: uid, Handle: "h"}}); err != nil {
				t.Logf("Repost: %v", err)
			}
		}()
		go func() {
			defer wg.Done()
			if _, err := e.repo.UndoRepost(ctx, uid, pid, 0, "author"); err != nil {
				t.Logf("UndoRepost: %v", err) // contention that ran out of retries is allowed; it must leave things consistent
			}
		}()
	}
	wg.Wait()

	docs, repostPosts := e.repostState(t, pid, uid)
	if got := e.intField(t, "posts/"+pid, "repostCount"); got != docs {
		t.Fatalf("repostCount = %d with %d reposts docs", got, docs)
	}
	if repostPosts != docs {
		t.Fatalf("%d REPOST posts with %d reposts docs: an orphan REPOST stays in feeds", repostPosts, docs)
	}
	if got := e.intField(t, "users/"+uid, "postsCount"); got != docs {
		t.Fatalf("postsCount = %d with %d reposts docs", got, docs)
	}
}

// The undo batch deletes only the repost it read: a repost undone and made again since the read (a new REPOST post)
// fails the batch instead of deleting the new reposts doc and leaving the new REPOST post behind. UndoRepost then
// reads again and undoes the repost that exists now.
func TestRepo_UndoRepostGuardsTheRepostItRead(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, uid = "0000000000000000042", "u42"
	e.seedPost(t, pid, "author", 0, 0)
	if _, err := e.client.Doc("users/"+uid).Set(ctx, map[string]any{"postsCount": int64(0)}); err != nil {
		t.Fatal(err)
	}
	first := e.repostOnce(t, pid, uid, 0)
	snap, err := e.client.Doc("reposts/" + pid + "_" + uid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if u, err := e.repo.UndoRepost(ctx, uid, pid, 0, "author"); err != nil || !u.Removed || u.RepostPostID != first.ID {
		t.Fatalf("UndoRepost: %+v %v", u, err)
	}
	second := e.repostOnce(t, pid, uid, 0)

	// A batch built from the first read, as a slow undo would commit it now.
	ok, err := e.repo.commitUndo(ctx, uid, pid, snap.UpdateTime, first.ID, 0, "author", true)
	if err != nil || ok {
		t.Fatalf("stale undo batch: committed=%v err=%v; want it refused", ok, err)
	}
	if !e.exists(t, "posts/"+second.ID) || !e.exists(t, "reposts/"+pid+"_"+uid) {
		t.Fatal("a stale undo deleted the new repost")
	}
	if got := e.intField(t, "posts/"+pid, "repostCount"); got != 1 {
		t.Fatalf("repostCount = %d, want 1", got)
	}

	u, err := e.repo.UndoRepost(ctx, uid, pid, 1, "author")
	if err != nil || !u.Removed || u.RepostPostID != second.ID {
		t.Fatalf("UndoRepost of the new repost: %+v %v", u, err)
	}
	if docs, repostPosts := e.repostState(t, pid, uid); docs != 0 || repostPosts != 0 {
		t.Fatalf("after undo: %d reposts docs, %d REPOST posts; want 0 0", docs, repostPosts)
	}
	if got := e.intField(t, "posts/"+pid, "repostCount"); got != 0 {
		t.Fatalf("repostCount = %d, want 0", got)
	}
	// Nothing left to undo: the no-op.
	if u, err := e.repo.UndoRepost(ctx, uid, pid, 0, "author"); err != nil || u.Removed {
		t.Fatalf("UndoRepost of nothing: %+v %v", u, err)
	}
}

// On a hot original, an undo and a release take their -1 on the shards, like the repost's +1, and never write the
// post's own doc (every hot like transaction reads it, so a write there makes them retry).
func TestHotCounters_UndoRepostAndReleaseUseShards(t *testing.T) {
	e := newRepoEnv(t)
	e.posts.SetHotCounterThreshold(hotThreshold)
	ctx := context.Background()
	const pid = "0000000000000000043"
	e.seedPost(t, pid, "author", hotThreshold, hotThreshold)
	for _, uid := range []string{"r1", "r2"} {
		if _, err := e.client.Doc("users/"+uid).Set(ctx, map[string]any{"postsCount": int64(0)}); err != nil {
			t.Fatal(err)
		}
		e.repostOnce(t, pid, uid, hotThreshold)
	}
	before, err := e.client.Doc("posts/" + pid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}

	if u, err := e.repo.UndoRepost(ctx, "r1", pid, hotThreshold, "author"); err != nil || !u.Removed {
		t.Fatalf("hot UndoRepost: %+v %v", u, err)
	}
	if err := e.repo.release(ctx, pid, "r2"); err != nil {
		t.Fatalf("hot release: %v", err)
	}

	after, err := e.client.Doc("posts/" + pid).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if !after.UpdateTime.Equal(before.UpdateTime) {
		t.Error("a hot undo or release wrote the post's own doc")
	}
	if got := e.intField(t, "posts/"+pid, "repostCount"); got != hotThreshold {
		t.Errorf("plain repostCount = %d, want %d (unchanged until the rollup)", got, hotThreshold)
	}
	if got := e.shardSum(t, pid, "repostCount"); got != 0 {
		t.Errorf("shard repostCount = %d, want 0 (two +1 reposts, one undo, one release)", got)
	}
}
