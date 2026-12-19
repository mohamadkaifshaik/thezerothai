package posts

import (
	"testing"
	"time"
)

func TestPost_IsLockedDownAndClampDuration(t *testing.T) {
	now := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	p := &Post{Lockdown: true, LockdownExpiresAt: now.Add(time.Hour)}
	if !p.IsLockedDown(now) {
		t.Fatal("expected active lockdown")
	}
	if p.IsLockedDown(now.Add(2 * time.Hour)) {
		t.Fatal("expected expired lockdown to be inactive")
	}
	if got := ClampLockdownDuration(0); got != DefaultLockdownDuration {
		t.Fatalf("default duration = %v, want %v", got, DefaultLockdownDuration)
	}
	if got := ClampLockdownDuration(200); got != MaxLockdownDuration {
		t.Fatalf("clamped duration = %v, want %v", got, MaxLockdownDuration)
	}
}
