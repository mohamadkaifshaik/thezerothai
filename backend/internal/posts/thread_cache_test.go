package posts

import (
	"context"
	"errors"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// clockThreadEnv is newThreadEnv with a clock the test moves.
func clockThreadEnv() (*createEnv, *time.Time) {
	e := newThreadEnv()
	now := time.Unix(1_700_000_000, 0)
	e.svc.now = func() time.Time { return now }
	return e, &now
}

func (e *createEnv) threadAs(t *testing.T, uid string, in ThreadInput) *Thread {
	t.Helper()
	th, err := e.svc.GetThread(googleCtx(context.Background(), uid), uid, in)
	if err != nil {
		t.Fatalf("GetThread as %s: %v", uid, err)
	}
	return th
}

func TestThreadCache_PollsShareOneQuery(t *testing.T) {
	t.Parallel()
	e, now := clockThreadEnv()
	in := ThreadInput{PostID: rRoot}
	e.threadAs(t, testUID, in)
	e.threadAs(t, uDave, in)
	*now = now.Add(threadPollTTL - time.Millisecond)
	e.threadAs(t, uCarol, in)
	if e.repo.conversationCalls != 1 {
		t.Errorf("three viewers inside %v ran %d queries, want 1", threadPollTTL, e.repo.conversationCalls)
	}
	*now = now.Add(time.Millisecond)
	e.threadAs(t, testUID, in)
	if e.repo.conversationCalls != 2 {
		t.Errorf("after %v: %d queries, want 2", threadPollTTL, e.repo.conversationCalls)
	}
}

// The shared rows must not carry one viewer's blocks to another, in either order.
func TestThreadCache_ViewerRulesRunAfterTheCache(t *testing.T) {
	t.Parallel()
	for _, order := range [][]string{{"blocker", "open"}, {"open", "blocker"}} {
		e, _ := clockThreadEnv()
		for _, viewer := range order {
			e.graph.snap = graph.Snapshot{}
			if viewer == "blocker" {
				e.graph.snap = graph.Snapshot{Blocked: map[string]bool{uBlocked: true}}
			}
			got := idsOf(e.threadAs(t, testUID, ThreadInput{PostID: rRoot}).Replies)
			if sees := slices.Contains(got, rReply2); sees == (viewer == "blocker") {
				t.Errorf("order %v: %s sees the blocked author's reply = %v", order, viewer, sees)
			}
		}
		if e.repo.conversationCalls != 1 {
			t.Errorf("order %v: %d queries, want the two viewers to share 1", order, e.repo.conversationCalls)
		}
	}
}

func TestThreadCache_OwnReplyAndDeleteShowAtOnce(t *testing.T) {
	t.Parallel()
	e, _ := clockThreadEnv()
	e.repo.nextID = 200 // after the seeded ids
	in := ThreadInput{PostID: rRoot, PageSize: 30}
	e.threadAs(t, testUID, in)

	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: "me too", ReplyToPostID: rRoot, RepliesEnabled: true})
	if err != nil {
		t.Fatal(err)
	}
	if got := idsOf(e.threadAs(t, testUID, in).Replies); !slices.Contains(got, p.ID) {
		t.Fatalf("own reply %s is missing right after posting: %v", p.ID, got)
	}
	if err := e.svc.Delete(googleCtx(context.Background(), testUID), testUID, "delete-key-0000000001", p.ID); err != nil {
		t.Fatal(err)
	}
	if got := idsOf(e.threadAs(t, testUID, in).Replies); slices.Contains(got, p.ID) {
		t.Errorf("deleted reply %s is still shown", p.ID)
	}
}

// A like on this instance updates the post cache in place; the shared page must not show the older count.
func TestThreadCache_OwnLikeIsNotUndone(t *testing.T) {
	t.Parallel()
	e, _ := clockThreadEnv()
	in := ThreadInput{PostID: rRoot}
	before := e.threadAs(t, testUID, in)
	e.svc.CountsChanged(rReply1, 1, 0)
	for _, p := range e.threadAs(t, testUID, in).Replies {
		if p.ID == rReply1 && p.LikeCount != 1 {
			t.Errorf("like count = %d after a like, want 1", p.LikeCount)
		}
	}
	for _, p := range before.Replies {
		if p.ID == rReply1 && p.LikeCount != 0 {
			t.Error("the earlier response was changed in place")
		}
	}
}

func TestThreadCache_ErrorsAreNotCached(t *testing.T) {
	t.Parallel()
	e, _ := clockThreadEnv()
	e.repo.conversationErr = errors.New("firestore down")
	if _, err := e.thread(ThreadInput{PostID: rRoot}); err == nil {
		t.Fatal("want the query error")
	}
	e.repo.conversationErr = nil
	if th, err := e.thread(ThreadInput{PostID: rRoot}); err != nil || len(th.Replies) == 0 {
		t.Fatalf("after recovery: %v, %d replies", err, len(th.Replies))
	}
}

func TestThreadCache_TopPagingReadsAheadOnce(t *testing.T) {
	t.Parallel()
	e, root, _ := newTopPagingEnv(t, 55)
	reads := 0
	counted := &countingTopRepo{fakeRepo: e.repo, rows: &reads}
	e.svc.repo = counted
	later := e.svc.now().Add(time.Second) // reads made at the instant of the last reply are not cached
	e.svc.now = func() time.Time { return later }
	page := topPage(t, e, root, 10, "")
	seen := map[string]bool{}
	for n := 1; ; n++ {
		for _, p := range page.Replies {
			if seen[p.ID] {
				t.Fatalf("page %d repeats %s", n, p.ID)
			}
			seen[p.ID] = true
		}
		if n == 5 || page.NextPageToken == "" {
			break
		}
		page = topPage(t, e, root, 10, page.NextPageToken)
	}
	if len(seen) != 50 {
		t.Fatalf("five pages showed %d replies, want 50", len(seen))
	}
	// 10, then 40 (read ahead), then all 55: re-reading from the start for every page took 150.
	if reads != 105 {
		t.Errorf("five pages read %d rows, want 105", reads)
	}
}

type countingTopRepo struct {
	*fakeRepo
	rows *int
}

func (r *countingTopRepo) TopLevelReplies(ctx context.Context, conv string, byLikes bool, after *TopReplyPosition, limit int) ([]*Post, error) {
	out, err := r.fakeRepo.TopLevelReplies(ctx, conv, byLikes, after, limit)
	*r.rows += len(out)
	return out, err
}

func TestThreadCache_ConcurrentOpensShareOneLoad(t *testing.T) {
	t.Parallel()
	c := newThreadCache(time.Now)
	var reads atomic.Int32
	release := make(chan struct{})
	var wg sync.WaitGroup
	for range 50 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			r, err := c.load(context.Background(), threadKey{"r", threadTop}, 10, 10, threadPollTTL, func(context.Context, int) ([]*Post, error) {
				reads.Add(1)
				<-release
				return []*Post{{ID: "1"}}, nil
			})
			if err != nil || len(r.rows) != 1 {
				t.Errorf("load = %v, %v", r.rows, err)
			}
		}()
	}
	for reads.Load() == 0 {
		time.Sleep(time.Millisecond)
	}
	close(release)
	wg.Wait()
	if n := reads.Load(); n != 1 {
		t.Errorf("50 concurrent opens ran %d reads, want 1", n)
	}
	if len(c.flights) != 0 {
		t.Errorf("flights left behind: %v", c.flights)
	}
}

// A read that began before this instance changed the thread is answered but never cached, and a caller after the change
// does not join it.
func TestThreadCache_ReadInFlightDuringAChange(t *testing.T) {
	t.Parallel()
	c := newThreadCache(time.Now)
	k := threadKey{"r", threadChronological}
	started, release, done := make(chan struct{}), make(chan struct{}), make(chan struct{})
	go func() {
		defer close(done)
		_, _ = c.load(context.Background(), k, 10, 10, threadPollTTL, func(context.Context, int) ([]*Post, error) {
			close(started)
			<-release
			return []*Post{{ID: "old"}}, nil
		})
	}()
	<-started
	c.forget("r")
	fresh := func(context.Context, int) ([]*Post, error) { return []*Post{{ID: "old"}, {ID: "new"}}, nil }
	if r, err := c.load(context.Background(), k, 10, 10, threadPollTTL, fresh); err != nil || len(r.rows) != 2 {
		t.Errorf("a caller after the change got %d rows, %v; want its own read of 2", len(r.rows), err)
	}
	close(release)
	<-done
	if r, ok := c.lru.Get(k); ok && len(r.rows) != 2 {
		t.Error("the read from before the change was cached")
	}
}

func TestThreadCache_SortsAreSeparate(t *testing.T) {
	t.Parallel()
	e, _ := clockThreadEnv()
	newest := idsOf(e.threadAs(t, uDave, ThreadInput{PostID: rRoot, Sort: postsv1.ReplySort_REPLY_SORT_NEWEST}).Replies)
	chrono := idsOf(e.threadAs(t, uDave, ThreadInput{PostID: rRoot}).Replies)
	if len(newest) < 2 || slices.Equal(newest, chrono) {
		t.Errorf("newest %v and chronological %v must differ", newest, chrono)
	}
}
