package notifications

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"
)

// batchRepo is a fakeRepo that also folds several actors in one call (ActorsFolder), recording each batch.
type batchRepo struct {
	*fakeRepo
	bmu     sync.Mutex
	batches [][]string
	err     error
}

func (b *batchRepo) AddActors(ctx context.Context, uid, id string, as []Actor, at time.Time) error {
	b.bmu.Lock()
	ids := make([]string, 0, len(as))
	for _, a := range as {
		ids = append(ids, a.UserID)
	}
	b.batches = append(b.batches, ids)
	err := b.err
	b.bmu.Unlock()
	if err != nil {
		return err
	}
	for _, a := range as {
		if err := b.fakeRepo.AddActor(ctx, uid, id, a, at); err != nil {
			return err
		}
	}
	return nil
}

func seedFoldRow(t *testing.T, repo *fakeRepo) {
	t.Helper()
	if _, err := repo.Create(context.Background(), "bob", Notification{ID: "like_x", Type: TypeLike, ActorIDs: []string{"a0"}, ActorCount: 1}); err != nil {
		t.Fatal(err)
	}
}

// addAll folds n actors (a1..an) concurrently and returns each call's error.
func addAll(c *foldCoalescer, n int) []error {
	errs := make([]error, n)
	var wg sync.WaitGroup
	for i := range n {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			errs[i] = c.add(context.Background(), "bob", "like_x", Actor{UserID: fmt.Sprintf("a%d", i+1)}, t0)
		}(i)
	}
	wg.Wait()
	return errs
}

func TestFoldCoalescer_NoWindowFoldsAtOnce(t *testing.T) {
	repo := &batchRepo{fakeRepo: newFakeRepo()}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, 0)
	for _, err := range addAll(c, 3) {
		if err != nil {
			t.Fatal(err)
		}
	}
	if len(repo.batches) != 0 || repo.addActors != 3 {
		t.Fatalf("batches = %v, AddActor calls = %d; want 0 batches and 3 single folds", repo.batches, repo.addActors)
	}
}

func TestFoldCoalescer_JoinsTheLikesOfOneRow(t *testing.T) {
	repo := &batchRepo{fakeRepo: newFakeRepo()}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, 100*time.Millisecond)
	for _, err := range addAll(c, 5) {
		if err != nil {
			t.Fatal(err)
		}
	}
	if len(repo.batches) != 1 || len(repo.batches[0]) != 5 {
		t.Fatalf("batches = %v, want one batch of 5", repo.batches)
	}
	if n := repo.rows["bob"]["like_x"]; n.ActorCount != 6 {
		t.Errorf("actorCount = %d, want 6", n.ActorCount)
	}
	if len(c.pending) != 0 {
		t.Errorf("pending = %d after the flush, want 0", len(c.pending))
	}
}

func TestFoldCoalescer_EveryWaiterGetsTheFoldError(t *testing.T) {
	boom := errors.New("contention")
	repo := &batchRepo{fakeRepo: newFakeRepo(), err: boom}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, 50*time.Millisecond)
	for i, err := range addAll(c, 4) {
		if !errors.Is(err, boom) {
			t.Errorf("call %d err = %v, want the fold error (so the delivery is retried)", i, err)
		}
	}
}

func TestFoldCoalescer_RepoWithoutBatchFoldsOneByOne(t *testing.T) {
	repo := newFakeRepo()
	seedFoldRow(t, repo)
	c := newFoldCoalescer(repo, 50*time.Millisecond)
	for _, err := range addAll(c, 3) {
		if err != nil {
			t.Fatal(err)
		}
	}
	if repo.addActors != 3 || repo.foldWrite != 3 {
		t.Fatalf("AddActor calls = %d, writes = %d; want 3 and 3", repo.addActors, repo.foldWrite)
	}
}

func TestFoldCoalescer_FullBatchFlushesBeforeTheWindow(t *testing.T) {
	repo := &batchRepo{fakeRepo: newFakeRepo()}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, time.Hour)
	done := make(chan []error, 1)
	go func() { done <- addAll(c, foldBatchMax) }()
	select {
	case errs := <-done:
		for _, err := range errs {
			if err != nil {
				t.Fatal(err)
			}
		}
	case <-time.After(5 * time.Second):
		t.Fatal("a full batch waited for the window")
	}
	if len(repo.batches) != 1 || len(repo.batches[0]) != foldBatchMax {
		t.Fatalf("batches = %d, want one of %d", len(repo.batches), foldBatchMax)
	}
}

func TestFoldCoalescer_CallerThatGivesUpGetsItsContextError(t *testing.T) {
	repo := &batchRepo{fakeRepo: newFakeRepo()}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, 200*time.Millisecond)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := c.add(ctx, "bob", "like_x", Actor{UserID: "a1"}, t0); !errors.Is(err, context.Canceled) {
		t.Fatalf("err = %v, want context.Canceled", err)
	}
	// The fold still runs for the row.
	deadline := time.Now().Add(5 * time.Second)
	for {
		repo.bmu.Lock()
		n := len(repo.batches)
		repo.bmu.Unlock()
		if n == 1 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("the fold never ran")
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestFoldCoalescer_KnownActorWritesNothing(t *testing.T) {
	repo := &batchRepo{fakeRepo: newFakeRepo()}
	seedFoldRow(t, repo.fakeRepo)
	c := newFoldCoalescer(repo, 20*time.Millisecond)
	if err := c.add(context.Background(), "bob", "like_x", Actor{UserID: "a0"}, t0); err != nil {
		t.Fatal(err)
	}
	if repo.foldWrite != 0 {
		t.Errorf("a known actor wrote the row")
	}
}

// TestDeliver_DuplicateLikeFoldsThroughTheCoalescer: with a fold window, a like on an existing row folds through the
// batch path and still evicts the recipient's unread count.
func TestDeliver_DuplicateLikeFoldsThroughTheCoalescer(t *testing.T) {
	r := newRig(t, nil)
	br := &batchRepo{fakeRepo: r.repo}
	r.f.folds = newFoldCoalescer(br, 10*time.Millisecond)
	for _, actor := range []string{"alice", "carol"} {
		if _, err := r.f.Deliver(context.Background(), Event{Type: TypeLike, ActorID: actor, RecipientIDs: []string{"bob"}, PostID: postA, At: t0}); err != nil {
			t.Fatal(err)
		}
	}
	if len(br.batches) != 1 || len(br.batches[0]) != 1 || br.batches[0][0] != "carol" {
		t.Fatalf("batches = %v, want one batch [carol]", br.batches)
	}
	row := r.repo.rows["bob"]["like_"+postA+"_2026101012"]
	if row.ActorCount != 2 || r.repo.foldWrite != 1 {
		t.Errorf("actorCount = %d, fold writes = %d; want 2 and 1", row.ActorCount, r.repo.foldWrite)
	}
}
