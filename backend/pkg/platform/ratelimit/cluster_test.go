package ratelimit

import (
	"testing"
	"time"
)

func TestClusterLimiter_NormalPassesAndClusterThrottles(t *testing.T) {
	cl := NewClusterLimiter(2, 1, time.Minute)
	// Normal low-risk user with no device hash is never throttled by cluster limiter.
	for i := 0; i < 5; i++ {
		if ok, _, _ := cl.Allow("", "uid-normal", 10, 70); !ok {
			t.Fatalf("normal user should not be throttled on call %d", i)
		}
	}
	// Shared device cluster hits cap after 2 calls.
	if ok, _, _ := cl.Allow("devhash1", "u1", 10, 70); !ok {
		t.Fatal("1st device call should pass")
	}
	if ok, _, _ := cl.Allow("devhash1", "u2", 10, 70); !ok {
		t.Fatal("2nd device call should pass")
	}
	if ok, _, reason := cl.Allow("devhash1", "u3", 10, 70); ok || reason != "device_cluster" {
		t.Fatalf("3rd device call = (%v, %q), want (false, device_cluster)", ok, reason)
	}
	// High-risk account hits tighter high_risk_cluster bucket after 1 call.
	if ok, _, _ := cl.Allow("", "uid-risky", 85, 70); !ok {
		t.Fatal("1st high-risk call should pass")
	}
	if ok, _, reason := cl.Allow("", "uid-risky", 85, 70); ok || reason != "high_risk_cluster" {
		t.Fatalf("2nd high-risk call = (%v, %q), want (false, high_risk_cluster)", ok, reason)
	}
}
