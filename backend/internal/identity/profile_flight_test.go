package identity

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/grpc/status"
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

// firestoreLikeRepo is gatedRepo for a caller that may give up: the read then ends as Firestore's does, with a gRPC status
// that is not context.Canceled to errors.Is.
type firestoreLikeRepo struct{ gatedRepo }

func (r *firestoreLikeRepo) GetProfile(ctx context.Context, uid string) (Profile, error) {
	r.reads.Add(1)
	select {
	case <-ctx.Done():
		return Profile{}, status.FromContextError(ctx.Err()).Err()
	case <-r.release:
		return r.fakeRepo.GetProfile(ctx, uid)
	}
}

// The first of several concurrent misses decides nothing for the others: when it hangs up or runs out of time it leaves at
// once, and the read goes on for the rest.
func TestLoadProfile_TheFirstCallerLeavingDoesNotFailTheOthers(t *testing.T) {
	for name, leave := range map[string]func() (context.Context, context.CancelFunc){
		"hangs up": func() (context.Context, context.CancelFunc) {
			ctx, cancel := context.WithCancel(context.Background())
			time.AfterFunc(50*time.Millisecond, cancel)
			return ctx, cancel
		},
		"runs out of time": func() (context.Context, context.CancelFunc) {
			return context.WithTimeout(context.Background(), 50*time.Millisecond)
		},
	} {
		t.Run(name, func(t *testing.T) {
			base := newFakeRepo()
			base.profiles["uid-a"] = Profile{UserID: "uid-a", Status: AccountStatusActive}
			repo := &firestoreLikeRepo{gatedRepo{fakeRepo: base, release: make(chan struct{})}}
			s := newTestService(repo)

			first := make(chan error, 1)
			ctx, cancel := leave()
			defer cancel()
			go func() {
				_, err := s.getProfileCached(ctx, "uid-a")
				first <- err
			}()
			for repo.reads.Load() == 0 {
				time.Sleep(time.Millisecond)
			}
			second := make(chan error, 1)
			go func() {
				_, _, err := s.AccountStatus(context.Background(), "uid-a")
				second <- err
			}()

			select {
			case err := <-first:
				if err == nil {
					t.Error("the first caller got a profile that was never read")
				}
			case <-time.After(2 * time.Second):
				t.Error("the first caller waited on past its own context")
			}
			time.Sleep(20 * time.Millisecond)
			close(repo.release)
			if err := <-second; err != nil {
				t.Errorf("the second caller failed with the first one's end: %v", err)
			}
			if n := repo.reads.Load(); n != 1 {
				t.Errorf("reads = %d, want the one they share", n)
			}
		})
	}
}

type panickingRepo struct{ *fakeRepo }

func (panickingRepo) GetProfile(context.Context, string) (Profile, error) { panic("boom") }

// The shared read runs on a goroutine of its own, where a panic would end the process.
func TestLoadProfile_APanickingReadIsAnError(t *testing.T) {
	if _, err := newTestService(panickingRepo{newFakeRepo()}).getProfileCached(context.Background(), "uid-a"); err == nil {
		t.Fatal("a read that panicked reported no error")
	}
}
