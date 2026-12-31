package beacons

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// TestGetPublicBeacon_WhoIsShownToTheWeb: the unauthenticated page shows a public plan of an active, open account only. It
// names the host, the venue and the time, so a protected account's plan stays inside the app like its posts and profile.
func TestGetPublicBeacon_WhoIsShownToTheWeb(t *testing.T) {
	host := func(mod func(*identity.Profile)) func(*env, *Beacon) {
		return func(e *env, _ *Beacon) {
			p := e.dir.profiles[testOrganiser]
			mod(&p)
			e.dir.profiles[testOrganiser] = p
		}
	}
	tests := []struct {
		name  string
		setup func(*env, *Beacon)
		shown bool
	}{
		{"public plan", func(*env, *Beacon) {}, true},
		{"protected host", host(func(p *identity.Profile) { p.IsPrivate = true }), false},
		{"suspended host", host(func(p *identity.Profile) { p.Status = identity.AccountStatusSuspended }), false},
		{"community plan", func(_ *env, b *Beacon) { b.CommunityID = testCommunity }, false},
		{"hidden plan", func(_ *env, b *Beacon) { b.Hidden = true }, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv()
			b := e.openBeacon()
			tt.setup(e, &b)
			e.repo.docs[testBeaconID] = b
			got, err := e.svc.(PublicReader).GetPublicBeacon(context.Background(), testBeaconID)
			if tt.shown {
				if err != nil || got.Venue != b.Venue {
					t.Fatalf("got %+v, %v, want the plan", got, err)
				}
				return
			}
			if !errors.Is(err, ErrNotFound) || got != (PublicBeaconView{}) {
				t.Fatalf("got %+v, %v, want ErrNotFound and nothing else", got, err)
			}
		})
	}
}
