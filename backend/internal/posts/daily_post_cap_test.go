package posts

import (
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

func TestPostTextKey(t *testing.T) {
	const long = "Buy cheap followers now at my profile link"
	k := postTextKey(long)
	if len(k) != 16 {
		t.Fatalf("key %q: want 16 hex characters", k)
	}
	if k == long || strings.Contains(k, "follow") {
		t.Error("the key must be a hash, never the text")
	}
	for _, same := range []string{"buy cheap FOLLOWERS now at my profile link", "  Buy cheap\nfollowers  now at my\tprofile link "} {
		if got := postTextKey(same); got != k {
			t.Errorf("postTextKey(%q) = %q, want %q (case and spacing ignored)", same, got, k)
		}
	}
	if postTextKey(long+"!") == k {
		t.Error("a different text must give a different key")
	}
	for _, short := range []string{"", "gm", "Good morning!", strings.Repeat("a", postTextMinRunes-1), strings.Repeat("é", postTextMinRunes-1)} {
		if got := postTextKey(short); got != "" {
			t.Errorf("postTextKey(%q) = %q, want \"\" for a text under %d runes", short, got, postTextMinRunes)
		}
	}
	if postTextKey(strings.Repeat("é", postTextMinRunes)) == "" {
		t.Error("a text of exactly postTextMinRunes runes is checked")
	}
}

func TestDailyPostLimit(t *testing.T) {
	now := time.Unix(1_700_000_000, 0)
	svc := &service{now: func() time.Time { return now }, postsPerDay: 300, newAccountPostsPerDay: 50, newAccountWindow: 24 * time.Hour}
	tests := []struct {
		name    string
		created time.Time
		want    int64
	}{
		{"an hour-old account: the new-account tier", now.Add(-time.Hour), 50},
		{"a week-old account: the normal tier", now.Add(-7 * 24 * time.Hour), 300},
		{"no creation time: the normal tier", time.Time{}, 300},
	}
	for _, tt := range tests {
		if got := svc.dailyPostLimit(identity.Profile{CreatedAt: tt.created}); got != tt.want {
			t.Errorf("%s: dailyPostLimit = %d, want %d", tt.name, got, tt.want)
		}
	}
	noTier := *svc
	noTier.newAccountPostsPerDay = 0
	if got := noTier.dailyPostLimit(identity.Profile{CreatedAt: now}); got != 300 {
		t.Errorf("no new-account tier: dailyPostLimit = %d, want 300", got)
	}
	off := *svc
	off.postsPerDay = 0
	if got := off.dailyPostLimit(identity.Profile{CreatedAt: now}); got != 0 {
		t.Errorf("cap off: dailyPostLimit = %d, want 0", got)
	}
}
