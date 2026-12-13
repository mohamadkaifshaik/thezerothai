package apiserver

import (
	"testing"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1/notificationsv1connect"
)

// TestNotificationsListBucket_IsItsOwn: ListNotifications draws on its own per-user bucket
// (RATE_LIMIT_NOTIFICATIONS_LIST_PER_MIN), not the 60/min default it used to fall back to and not any other procedure's,
// and it has no daily call cap (a read).
func TestNotificationsListBucket_IsItsOwn(t *testing.T) {
	proc := notificationsv1connect.NotificationServiceListNotificationsProcedure
	rl := RateLimitConfig(defaultRateLimitCfg())
	lim := rl.PerProcedure[proc]
	if lim == nil {
		t.Fatalf("%s has no per-procedure limiter (falls back to the default bucket)", proc)
	}
	if lim == rl.Default {
		t.Fatalf("%s must not share the default bucket", proc)
	}
	for p, other := range rl.PerProcedure {
		if p != proc && other == lim {
			t.Errorf("%s shares its bucket with %s", proc, p)
		}
	}
	if _, ok := rl.DailyCaps[proc]; ok {
		t.Errorf("%s must not have a daily call cap", proc)
	}
}

// TestNotificationsListBucket_UsesTheConfiguredRate: the bucket holds the configured burst (n calls) and refuses the next.
func TestNotificationsListBucket_UsesTheConfiguredRate(t *testing.T) {
	proc := notificationsv1connect.NotificationServiceListNotificationsProcedure
	for _, n := range []int{30, 4} {
		cfg := defaultRateLimitCfg()
		cfg.RateLimit.NotificationsListPerUserPerMinute = n
		lim := RateLimitConfig(cfg).PerProcedure[proc]
		if lim == nil {
			t.Fatalf("%s has no per-procedure limiter", proc)
		}
		for i := 0; i < n; i++ {
			if ok, _ := lim.Allow("uid-1"); !ok {
				t.Fatalf("rate %d: call %d refused, want %d allowed", n, i+1, n)
			}
		}
		if ok, _ := lim.Allow("uid-1"); ok {
			t.Errorf("rate %d: call %d allowed, want the bucket empty", n, n+1)
		}
		if ok, _ := lim.Allow("uid-2"); !ok {
			t.Errorf("rate %d: another uid was refused: the bucket must be per user", n)
		}
	}
}

// TestUpdateNotificationPrefs_DailyCap: UpdateNotificationPrefs draws on its own per-uid daily call cap
// (NOTIFICATION_PREFS_UPDATES_PER_DAY, limit_name "notification_prefs_update_daily") that no other procedure shares, keeps
// the default per-minute bucket, and refuses the (cap+1)-th call of the day for one uid only. GetNotificationPrefs, a read,
// has no daily cap.
func TestUpdateNotificationPrefs_DailyCap(t *testing.T) {
	update := notificationsv1connect.NotificationServiceUpdateNotificationPrefsProcedure
	const dailyCap = 5
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.NotificationPrefsUpdatesPerDay = dailyCap
	rl := RateLimitConfig(cfg)

	named, ok := rl.DailyCaps[update]
	if !ok || named.Cap == nil {
		t.Fatalf("%s has no daily call cap", update)
	}
	if named.Name != "notification_prefs_update_daily" {
		t.Errorf("limit name = %q, want notification_prefs_update_daily", named.Name)
	}
	for p, other := range rl.DailyCaps {
		if p != update && other.Cap == named.Cap {
			t.Errorf("%s shares the notification_prefs_update_daily cap", p)
		}
	}
	if _, ok := rl.PerProcedure[update]; ok {
		t.Errorf("%s should keep the default per-minute bucket", update)
	}
	if _, ok := rl.DailyCaps[notificationsv1connect.NotificationServiceGetNotificationPrefsProcedure]; ok {
		t.Error("GetNotificationPrefs must not have a daily call cap")
	}
	for i := 0; i < dailyCap; i++ {
		if !named.Cap.Allow("uid-1") {
			t.Fatalf("call %d refused, want %d allowed", i+1, dailyCap)
		}
	}
	if named.Cap.Allow("uid-1") {
		t.Errorf("call %d allowed, want the daily cap reached", dailyCap+1)
	}
	if !named.Cap.Allow("uid-2") {
		t.Error("another uid was refused: the cap must be per user")
	}
}
