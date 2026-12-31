package authn

import (
	"context"
	"errors"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"firebase.google.com/go/v4/appcheck"
)

// heldBuild is a key download that finishes only when release is called.
func heldBuild(t *testing.T, out *appcheck.Client, err error) (build func(context.Context) (*appcheck.Client, error), builds *atomic.Int32, release func()) {
	t.Helper()
	gate := make(chan struct{})
	release = sync.OnceFunc(func() { close(gate) })
	t.Cleanup(release)
	builds = new(atomic.Int32)
	return func(context.Context) (*appcheck.Client, error) {
		builds.Add(1)
		<-gate
		return out, err
	}, builds, release
}

// Requests that arrive while Google's keys are being downloaded keep their own deadlines. They used to queue on a lock
// for the whole download, in monitor mode too.
func TestAppCheckKeys_ACallerKeepsItsOwnDeadline(t *testing.T) {
	build, builds, release := heldBuild(t, &appcheck.Client{}, nil)
	time.AfterFunc(2*time.Second, release) // so a broken wait fails instead of hanging
	v := &firebaseAppCheckVerifier{build: build, wait: time.Minute}
	start := time.Now()
	var wg sync.WaitGroup
	for range 4 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
			defer cancel()
			if err := v.VerifyToken(ctx, "token"); !errors.Is(err, context.DeadlineExceeded) {
				t.Errorf("err = %v, want the caller's own deadline", err)
			}
		}()
	}
	wg.Wait()
	if took := time.Since(start); took > time.Second {
		t.Errorf("four callers with 50ms deadlines waited %s for the key download", took.Round(time.Millisecond))
	}
	if builds.Load() != 1 {
		t.Errorf("%d downloads for concurrent callers, want 1", builds.Load())
	}
}

// Once a download has run for the verifier's wait, requests stop waiting for it. The download goes on, and the client it
// builds serves the requests after it.
func TestAppCheckKeys_AHangingDownloadDelaysOnlyTheFirstCallers(t *testing.T) {
	want := &appcheck.Client{}
	build, builds, release := heldBuild(t, want, nil)
	v := &firebaseAppCheckVerifier{build: build, wait: 50 * time.Millisecond}
	if _, err := v.get(context.Background()); !errors.Is(err, errAppCheckKeysPending) {
		t.Fatalf("first caller: err = %v, want errAppCheckKeysPending", err)
	}
	start := time.Now()
	for range 100 {
		if _, err := v.get(context.Background()); !errors.Is(err, errAppCheckKeysPending) {
			t.Fatalf("later caller: err = %v, want errAppCheckKeysPending", err)
		}
	}
	if took := time.Since(start); took > time.Second {
		t.Errorf("100 later callers took %s, want no wait each", took.Round(time.Millisecond))
	}
	release()
	if err := WarmAppCheck(context.Background(), v); err != nil {
		t.Fatalf("WarmAppCheck: %v", err)
	}
	if got, err := v.get(context.Background()); err != nil || got != want {
		t.Fatalf("after the download: client %p err %v, want the client it built", got, err)
	}
	if builds.Load() != 1 {
		t.Errorf("%d downloads, want 1", builds.Load())
	}
}

// Warm-up waits for the whole download, past the requests' wait, but not past its own context.
func TestWarmAppCheck_WaitsForTheDownload(t *testing.T) {
	failed := errors.New("keys unreachable")
	build, _, release := heldBuild(t, nil, failed)
	v := &firebaseAppCheckVerifier{build: build, wait: time.Millisecond}
	ctx, cancel := context.WithTimeout(context.Background(), 50*time.Millisecond)
	defer cancel()
	if err := WarmAppCheck(ctx, v); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("err = %v, want the warm-up's own deadline", err)
	}
	time.AfterFunc(50*time.Millisecond, release)
	if err := WarmAppCheck(context.Background(), v); !errors.Is(err, failed) {
		t.Fatalf("err = %v, want the download's error", err)
	}
}

// A panic in the SDK's build is a failed build, not the end of the process, and the next caller starts over.
func TestAppCheckKeys_APanicIsAFailedBuild(t *testing.T) {
	var builds atomic.Int32
	want := &appcheck.Client{}
	v := &firebaseAppCheckVerifier{wait: time.Minute, build: func(context.Context) (*appcheck.Client, error) {
		if builds.Add(1) == 1 {
			panic("boom")
		}
		return want, nil
	}}
	if _, err := v.get(context.Background()); err == nil {
		t.Fatal("a panicking build reported no error")
	}
	if got, err := v.get(context.Background()); err != nil || got != want {
		t.Fatalf("second build: client %p err %v", got, err)
	}
}
