//go:build integration

package engagement

import (
	"context"
	"fmt"
	"sync"
	"testing"
)

// likeDocs counts the like docs of postID.
func (e *repoEnv) likeDocs(t *testing.T, postID string) int64 {
	t.Helper()
	docs, err := e.client.Collection(likesCollection).Where("postId", "==", postID).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatalf("list likes: %v", err)
	}
	return int64(len(docs))
}

// Many people liking one post at the same moment: every like that reports success is counted once, and likeCount
// matches the like docs exactly, whatever the transactions had to retry.
func TestRepo_ConcurrentLikesKeepCountExact(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, users = "0000000000000000031", 25
	e.seedPost(t, pid, "author", 0, 0)

	var wg sync.WaitGroup
	var mu sync.Mutex
	var ok int64
	for i := 0; i < users; i++ {
		wg.Add(1)
		go func(uid string) {
			defer wg.Done()
			replay, err := e.repo.Like(ctx, LikeParams{UID: uid, PostID: pid, AuthorID: "author"})
			if err != nil {
				t.Logf("Like %s: %v", uid, err) // contention that ran out of retries is allowed; it must write nothing
				return
			}
			if replay {
				t.Errorf("Like %s: replay on a first like", uid)
				return
			}
			mu.Lock()
			ok++
			mu.Unlock()
		}(fmt.Sprintf("liker-%02d", i))
	}
	wg.Wait()

	if ok == 0 {
		t.Fatal("no like committed")
	}
	docs := e.likeDocs(t, pid)
	if got := e.intField(t, "posts/"+pid, "likeCount"); got != docs || got != ok {
		t.Fatalf("likeCount = %d, like docs = %d, successful likes = %d; all three must match", got, docs, ok)
	}
}

// One person tapping like and unlike in quick succession from several devices: whatever order the calls land in,
// likeCount ends at 1 when the like doc exists and 0 when it does not, never negative or doubled.
func TestRepo_RacingLikeUnlikeLeavesCountMatchingDoc(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const pid, uid, rounds = "0000000000000000032", "racer", 12
	e.seedPost(t, pid, "author", 0, 0)

	var wg sync.WaitGroup
	for i := 0; i < rounds; i++ {
		wg.Add(2)
		go func() {
			defer wg.Done()
			if _, err := e.repo.Like(ctx, LikeParams{UID: uid, PostID: pid, AuthorID: "author"}); err != nil {
				t.Logf("Like: %v", err)
			}
		}()
		go func() {
			defer wg.Done()
			if _, err := e.repo.Unlike(ctx, uid, pid, 0, "author"); err != nil {
				t.Logf("Unlike: %v", err)
			}
		}()
	}
	wg.Wait()

	docs := e.likeDocs(t, pid)
	if docs > 1 {
		t.Fatalf("%d like docs for one person", docs)
	}
	if got := e.intField(t, "posts/"+pid, "likeCount"); got != docs {
		t.Fatalf("likeCount = %d with %d like docs", got, docs)
	}
	s, err := e.client.Doc("userLikes/" + uid).Get(ctx)
	if err != nil {
		t.Fatalf("userLikes: %v", err)
	}
	recent, _ := s.DataAt("recent")
	listed := false
	if ids, ok := recent.([]any); ok {
		for _, id := range ids {
			if id == pid {
				listed = true
			}
		}
	}
	if listed != (docs == 1) {
		t.Errorf("userLikes.recent lists the post = %v, like doc exists = %v", listed, docs == 1)
	}
}
