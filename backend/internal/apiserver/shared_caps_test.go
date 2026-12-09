package apiserver

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

type nopCounter struct{}

func (nopCounter) Reserve(context.Context, string, int64, int64, time.Time) (bool, error) {
	return true, nil
}
func (nopCounter) Release(context.Context, string, int64) error { return nil }

// TestShareInterceptorCaps: on the shipped wiring, exactly the sharedInterceptorCaps names are backed by the shared
// counter (every procedure that carries one of them, so a cap two procedures share is shared for both), and every other
// daily cap stays in memory. Every listed name must exist, so a renamed cap cannot silently fall out of the set.
func TestShareInterceptorCaps(t *testing.T) {
	rl := RateLimitConfig(defaultRateLimitCfg())
	shareInterceptorCaps(rl, nopCounter{})
	seen := map[string]bool{}
	for proc, named := range rl.DailyCaps {
		want := sharedInterceptorCaps[named.Name]
		if named.Cap.Shared() != want {
			t.Errorf("%s (%s): shared = %v, want %v", proc, named.Name, named.Cap.Shared(), want)
		}
		seen[named.Name] = true
	}
	for name := range sharedInterceptorCaps {
		if !seen[name] {
			t.Errorf("sharedInterceptorCaps names %q, which no procedure carries", name)
		}
	}
}

// TestShareInterceptorCaps_Off: with the flag off there is no counter and no cap is shared.
func TestShareInterceptorCaps_Off(t *testing.T) {
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.SharedDailyCaps = false
	c := sharedCapsCounter(cfg, nil)
	if c != nil {
		t.Fatal("a counter with RATE_LIMIT_SHARED_DAILY_CAPS off")
	}
	rl := RateLimitConfig(cfg)
	shareInterceptorCaps(rl, c)
	for proc, named := range rl.DailyCaps {
		if named.Cap.Shared() {
			t.Errorf("%s is shared with the flag off", proc)
		}
	}
	on := config.Config{}
	on.RateLimit.SharedDailyCaps = true
	if sharedCapsCounter(on, nil) != nil {
		t.Fatal("a counter without a Firestore client")
	}
	var _ ratelimit.SharedCounter = nopCounter{}
}
