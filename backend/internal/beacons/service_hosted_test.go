package beacons

import (
	"context"
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// hostedRow is a public plan of testOrganiser starting at start, in their number.
func (e *env) hostedRow(id string, start time.Time) Beacon {
	b := e.openBeacon()
	b.ID, b.OrganiserID, b.CommunityID, b.Counted = id, testOrganiser, "", true
	b.StartAt, b.EndAt = start, start.Add(time.Hour)
	return b
}

func TestListHosted_Upcoming(t *testing.T) {
	t.Parallel()
	e := newEnv()
	// By end, as the index gives them: the second starts first.
	long := e.hostedRow("0000000000000000002", e.now.Add(2*time.Hour))
	long.EndAt = long.StartAt.Add(4 * time.Hour)
	soon := e.hostedRow("0000000000000000001", e.now.Add(3*time.Hour))
	old := e.hostedRow("0000000000000000003", e.now.Add(5*time.Hour))
	old.Counted = false // from before the number existed: not in it, so not taken off it
	community := e.hostedRow("0000000000000000004", e.now.Add(time.Hour))
	community.CommunityID, community.Counted = testCommunity, false
	hidden := e.hostedRow("0000000000000000005", e.now.Add(time.Hour))
	hidden.Hidden, hidden.Counted = true, false
	e.repo.hosted = []Beacon{community, hidden, soon, long, old}
	e.repo.hostedN = 11
	page, err := e.svc.ListHosted(context.Background(), testViewer, HostedInput{UserID: testOrganiser})
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(viewIDs(page.Views)); got != fmt.Sprint([]string{long.ID, soon.ID, old.ID}) {
		t.Errorf("views = %v", got)
	}
	if page.Hosted != 9 {
		t.Errorf("hosted = %d, want 11 less the two still to come", page.Hosted)
	}
	if q := e.repo.hqueries[0]; q.UID != testOrganiser || q.Past || !q.Now.Equal(e.now) {
		t.Errorf("query = %+v", q)
	}
}

func TestListHosted_Past(t *testing.T) {
	t.Parallel()
	e := newEnv()
	e.repo.hosted = []Beacon{e.hostedRow("0000000000000000002", e.now.Add(-26*time.Hour)), e.hostedRow("0000000000000000001", e.now.Add(-50*time.Hour))}
	page, err := e.svc.ListHosted(context.Background(), testViewer, HostedInput{UserID: testOrganiser, Past: true})
	if err != nil {
		t.Fatal(err)
	}
	if len(page.Views) != 2 || page.Views[0].Beacon.ID != "0000000000000000002" || page.Hosted != 0 || e.repo.hreads != 0 {
		t.Errorf("page = %v, hosted %d, number reads %d", viewIDs(page.Views), page.Hosted, e.repo.hreads)
	}
	if !e.repo.hqueries[0].Past {
		t.Error("the upcoming ones were asked for")
	}
}

func TestListHosted_NeverBelowZero(t *testing.T) {
	t.Parallel()
	e := newEnv()
	e.repo.hosted = []Beacon{e.hostedRow("0000000000000000001", e.now.Add(time.Hour))}
	page, err := e.svc.ListHosted(context.Background(), testOrganiser, HostedInput{UserID: testOrganiser})
	if err != nil || page.Hosted != 0 || len(page.Views) != 1 || !page.Views[0].Viewer.CanManage {
		t.Fatalf("own page = %+v, %v", page, err)
	}
}

func TestListHosted_Refusals(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	for _, tc := range []struct {
		name  string
		setup func(e *env)
	}{
		{"viewer blocked the host", func(e *env) {
			e.graph.snaps[testViewer] = graph.Snapshot{Blocked: map[string]bool{testOrganiser: true}}
		}},
		{"host blocked the viewer", func(e *env) {
			e.graph.snaps[testViewer] = graph.Snapshot{BlockedBy: map[string]bool{testOrganiser: true}}
		}},
		{"missing", func(e *env) { delete(e.dir.profiles, testOrganiser) }},
		{"suspended", func(e *env) {
			p := activeProfile(testOrganiser)
			p.Status = identity.AccountStatusSuspended
			e.dir.profiles[testOrganiser] = p
		}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			e := newEnv()
			tc.setup(e)
			_, err := e.svc.ListHosted(ctx, testViewer, HostedInput{UserID: testOrganiser})
			assertNotFound(t, err)
			if len(e.repo.hqueries)+e.repo.hreads != 0 {
				t.Error("a read ran")
			}
		})
	}
	t.Run("a bad id", func(t *testing.T) {
		t.Parallel()
		e := newEnv()
		_, err := e.svc.ListHosted(ctx, testViewer, HostedInput{UserID: "not a uid!"})
		assertValidation(t, err, "user_id")
	})
	t.Run("a muted host is still listed on their own page", func(t *testing.T) {
		t.Parallel()
		e := newEnv()
		e.graph.snaps[testViewer] = graph.Snapshot{Muted: map[string]bool{testOrganiser: true}}
		e.repo.hosted = []Beacon{e.hostedRow("0000000000000000001", e.now.Add(time.Hour))}
		page, err := e.svc.ListHosted(ctx, testViewer, HostedInput{UserID: testOrganiser})
		if err != nil || len(page.Views) != 1 {
			t.Fatalf("page = %+v, %v", page, err)
		}
	})
	t.Run("the handler: window and number", func(t *testing.T) {
		t.Parallel()
		e := newEnv()
		e.repo.hostedN = 4
		srv := NewServer(e.flags, e.svc)
		res, err := srv.ListHostedBeacons(authn.WithClaims(ctx, authn.Claims{UID: testViewer}), connect.NewRequest(&beaconsv1.ListHostedBeaconsRequest{UserId: testOrganiser}))
		if err != nil || res.Msg.GetHostedCount() != 4 {
			t.Fatalf("answer = %v, %v", res, err)
		}
		if _, err := srv.ListHostedBeacons(authn.WithClaims(ctx, authn.Claims{UID: testViewer}), connect.NewRequest(&beaconsv1.ListHostedBeaconsRequest{UserId: testOrganiser, Window: beaconsv1.MyBeaconsWindow_MY_BEACONS_WINDOW_PAST})); err != nil {
			t.Fatal(err)
		}
		if !e.repo.hqueries[1].Past {
			t.Error("PAST was not passed on")
		}
	})
}

func TestBeaconDocCounts(t *testing.T) {
	t.Parallel()
	for _, tc := range []struct {
		name string
		doc  beaconDoc
		want bool
	}{
		{"public and open", beaconDoc{Status: string(StatusOpen)}, true},
		{"public and full", beaconDoc{Status: string(StatusFull)}, true},
		{"cancelled", beaconDoc{Status: string(StatusCancelled)}, false},
		{"hidden", beaconDoc{Status: string(StatusOpen), Hidden: true}, false},
		{"community", beaconDoc{Status: string(StatusOpen), CommunityID: testCommunity}, false},
	} {
		if got := tc.doc.counts(); got != tc.want {
			t.Errorf("%s: counts = %t", tc.name, got)
		}
	}
}
