package engagement

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

var errFlightPanic = errors.New("engagement: like flight panicked")

// flight collapses concurrent calls with one key into a single execution, like singleflight.Group.DoChan, with
// two additions the like path needs. Callers wait on a channel, so a follower can honour its own context (the
// leader never abandons its flight: the post-commit effects must run). And onJoin (tests only) fires when a
// caller joins a flight already in progress, a deterministic seam for the concurrency tests instead of
// scheduler yields.
type flight struct {
	mu     sync.Mutex
	calls  map[string]*flightCall
	onJoin func(key string)
}

type flightCall struct {
	done chan struct{}
	val  any
	err  error
}

// flightResult is what a caller receives.
type flightResult struct {
	val any
	err error
}

// do returns a channel that yields exactly one result, and whether this caller is the leader (ran fn). fn runs in
// its own goroutine, once per concurrent key.
func (f *flight) do(key string, fn func() (any, error)) (<-chan flightResult, bool) {
	out := make(chan flightResult, 1)
	f.mu.Lock()
	if f.calls == nil {
		f.calls = map[string]*flightCall{}
	}
	if c, ok := f.calls[key]; ok {
		hook := f.onJoin
		f.mu.Unlock()
		if hook != nil {
			hook(key)
		}
		go func() {
			<-c.done
			out <- flightResult{val: c.val, err: c.err}
		}()
		return out, false
	}
	c := &flightCall{done: make(chan struct{})}
	f.calls[key] = c
	f.mu.Unlock()
	go func() {
		defer func() {
			// A panic in fn must not leave followers waiting forever (nor crash the instance from a goroutine
			// no HTTP recovery covers): every waiter gets an internal error.
			if r := recover(); r != nil {
				// No request ctx here (the flight goroutine outlives it), so this record carries no trace id.
				// The panic's type only: its value can carry a uid or an id.
				mw.ReportError(context.Background(), slog.Default(), "engagement/like_flight", fmt.Errorf("panic of type %T", r))
				c.err = fmt.Errorf("%w: %T", errFlightPanic, r)
			}
			f.mu.Lock()
			delete(f.calls, key)
			f.mu.Unlock()
			close(c.done)
			out <- flightResult{val: c.val, err: c.err}
		}()
		c.val, c.err = fn()
	}()
	return out, true
}
