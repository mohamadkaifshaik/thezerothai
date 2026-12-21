package identity

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// gatedRepo holds every GetProfile until release closes, so concurrent cache misses overlap.
type gatedRepo struct {
	*fakeRepo
	release chan struct{}
	reads   atomic.Int32
}

func (g *gatedRepo) GetProfile(ctx context.Context, uid string) (Profile, error) {
	g.reads.Add(1)
	<-g.release
	return g.fakeRepo.GetProfile(ctx, uid)
}

// Audit P5: concurrent per-request misses for one uid on a cold instance share one users/{uid} read.
func TestLoadProfile_ConcurrentMissesShareOneRead(t *testing.T) {
	base := newFakeRepo()
	base.profiles["uid-a"] = Profile{UserID: "uid-a", Handle: "alice"}
	repo := &gatedRepo{fakeRepo: base, release: make(chan struct{})}
	s := newTestService(repo)

	const callers = 8
	var wg sync.WaitGroup
	errs := make(chan error, callers)
	for range callers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := s.getProfileCached(context.Background(), "uid-a")
			errs <- err
		}()
	}
	// Let every caller reach the shared read before it answers.
	deadline := time.Now().Add(2 * time.Second)
	for repo.reads.Load() == 0 && time.Now().Before(deadline) {
		time.Sleep(time.Millisecond)
	}
	time.Sleep(50 * time.Millisecond)
	close(repo.release)
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.reads.Load(); n != 1 {
		t.Fatalf("users/{uid} reads = %d, want 1 shared by %d callers", n, callers)
	}
}
