package apiserver

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// profileDir is identity.Directory with only GetProfiles (the one call storyAccounts makes).
type profileDir struct {
	identity.Directory
	profiles map[string]identity.Profile
}

func (d profileDir) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	out := map[string]identity.Profile{}
	for _, u := range uids {
		if p, ok := d.profiles[u]; ok {
			out[u] = p
		}
	}
	return out, nil
}

// A paid (subscription) checkmark does not lift the Full Story account-age gate; an identity-verified badge does.
func TestStoryAccountsIgnoresPaidCheckmark(t *testing.T) {
	now := time.Now()
	a := storyAccounts{dir: profileDir{profiles: map[string]identity.Profile{
		"paid":     {UserID: "paid", CreatedAt: now, SubscriptionVerified: true},
		"verified": {UserID: "verified", CreatedAt: now, Verified: true},
	}}}
	if _, v, err := a.Standing(context.Background(), "paid"); err != nil || v {
		t.Fatalf("paid checkmark counted as verified: %v %v", v, err)
	}
	if _, v, err := a.Standing(context.Background(), "verified"); err != nil || !v {
		t.Fatalf("identity badge: %v %v", v, err)
	}
}
