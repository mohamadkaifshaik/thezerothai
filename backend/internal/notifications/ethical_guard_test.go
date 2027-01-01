package notifications

import (
	"context"
	"strings"
	"testing"
	"time"

	notificationsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1"
)

// TestNotificationType_EthicalAllowlist enforces the Phase 5 guardrail:
// notifications.proto must NEVER introduce trending, viral, outrage, or punitive
// re-engagement push types. Adding any new NotificationType requires explicitly
// reviewing and updating this allowlist.
func TestNotificationType_EthicalAllowlist(t *testing.T) {
	approved := map[notificationsv1.NotificationType]bool{
		notificationsv1.NotificationType_NOTIFICATION_TYPE_UNSPECIFIED:                 true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW:                      true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_MENTION:                     true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_REPLY:                       true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_LIKE:                        true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_REPOST:                      true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_QUOTE:                       true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW_REQUEST:              true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_FOLLOW_ACCEPTED:             true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_MESSAGE:                     true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_REQUEST:              true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_ACCEPTED:             true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_CANCELLED:            true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_BEACON_UPDATED:              true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_BANNED:            true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_UNBANNED:          true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_REMOVED:           true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED:   true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED: true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_OWNER:             true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST:      true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED:     true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED:     true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED:     true,
		// Reviewed 2026-12-28: tells people their notes helped others, at five fixed totals in an account's whole life. It
		// never nags, counts down or names a loss.
		notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE: true,
		// Reviewed 2027-01-01: each says once how something the person wrote turned out. They ask for nothing in return.
		notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST: true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED:  true,
		notificationsv1.NotificationType_NOTIFICATION_TYPE_STORY_NOTE_DECLINED:   true,
	}

	forbiddenKeywords := []string{"TRENDING", "VIRAL", "OUTRAGE", "STREAK_LOST", "COME_BACK", "MISS_YOU"}
	for num, name := range notificationsv1.NotificationType_name {
		nt := notificationsv1.NotificationType(num)
		for _, bad := range forbiddenKeywords {
			if strings.Contains(name, bad) {
				t.Errorf("forbidden manipulative notification type detected: %s", name)
			}
		}
		if !approved[nt] {
			t.Errorf("unreviewed NotificationType %s (%d): verify it is non-manipulative before adding to ethical allowlist", name, num)
		}
	}
}

type fakeDigestLister struct {
	calls []DigestMode
}

func (f *fakeDigestLister) ListDigestSubscribers(_ context.Context, mode DigestMode, _ int) ([]DigestSubscriber, error) {
	f.calls = append(f.calls, mode)
	return []DigestSubscriber{{UID: "u1", Mode: mode}}, nil
}

func TestDigestSweep_RespectsFlagAndWeekday(t *testing.T) {
	fl := &fakeDigestLister{}
	// Disabled flag => no-op.
	sOff := DigestSweep{Lister: fl, GloballyOff: func() bool { return true }}
	if err := sOff.Run(context.Background()); err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if len(fl.calls) != 0 {
		t.Fatalf("expected 0 calls when flag off, got %v", fl.calls)
	}

	// Monday IST => queries both daily and weekly.
	monday := time.Date(2026, 12, 21, 9, 0, 0, 0, time.UTC) // Monday
	sOn := DigestSweep{
		Lister:      fl,
		GloballyOff: func() bool { return false },
		Now:         func() time.Time { return monday },
	}
	if err := sOn.Run(context.Background()); err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if len(fl.calls) != 2 || fl.calls[0] != DigestDaily || fl.calls[1] != DigestWeekly {
		t.Fatalf("expected [daily weekly] on Monday, got %v", fl.calls)
	}
}
