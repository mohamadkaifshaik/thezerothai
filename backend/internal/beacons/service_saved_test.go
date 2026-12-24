package beacons

import (
	"context"
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

const savedKey = "saved-key-aaaaaaaa"

// savedRow puts a public plan of testOrganiser on the list of testViewer.
func (e *env) savedRow(n int, start time.Time, mod func(*Beacon)) string {
	b := e.hostedRow(fmt.Sprintf("%019d", n), start)
	if mod != nil {
		mod(&b)
	}
	e.repo.docs[b.ID] = b
	e.repo.saved[b.ID] = b.EndAt
	return b.ID
}

func TestSetSaved(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	e := newEnv()
	b := e.hostedRow("0000000000000000001", e.now.Add(time.Hour))
	e.repo.docs[b.ID] = b
	if err := e.svc.SetSaved(ctx, testViewer, savedKey, b.ID, true); err != nil {
		t.Fatal(err)
	}
	if got := e.repo.saves[0]; got.UID != testViewer || got.BeaconID != b.ID || !got.Saved || !got.EndAt.Equal(b.EndAt) {
		t.Errorf("write = %+v", got)
	}
	v, err := e.svc.GetBeacon(ctx, testViewer, b.ID)
	if err != nil || !v.Viewer.Saved {
		t.Fatalf("the plan does not read saved: %+v, %v", v.Viewer, err)
	}
	if err := e.svc.SetSaved(ctx, testViewer, "saved-key-bbbbbbbb", b.ID, false); err != nil {
		t.Fatal(err)
	}
	if e.repo.saves[0].RequestHash == e.repo.saves[1].RequestHash {
		t.Error("saving and taking off are the same request")
	}
}

// Whoever may not see a plan may not save it, but may always take it off their list.
func TestSetSaved_APlanOutOfReach(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	for name, setup := range map[string]func(e *env, b *Beacon){
		"gone":   func(e *env, b *Beacon) { delete(e.repo.docs, b.ID) },
		"hidden": func(e *env, b *Beacon) { b.Hidden = true; e.repo.docs[b.ID] = *b },
		"blocked": func(e *env, _ *Beacon) {
			e.graph.snaps[testViewer] = graph.Snapshot{BlockedBy: map[string]bool{testOrganiser: true}}
		},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e := newEnv()
			b := e.hostedRow("0000000000000000001", e.now.Add(time.Hour))
			e.repo.docs[b.ID] = b
			setup(e, &b)
			assertNotFound(t, e.svc.SetSaved(ctx, testViewer, savedKey, b.ID, true))
			if len(e.repo.saves) != 0 {
				t.Error("it was saved")
			}
			if err := e.svc.SetSaved(ctx, testViewer, savedKey, b.ID, false); err != nil || len(e.repo.saves) != 1 {
				t.Errorf("taking it off: %v, %d writes", err, len(e.repo.saves))
			}
		})
	}
	e := newEnv()
	assertValidation(t, e.svc.SetSaved(ctx, testViewer, savedKey, "nope", false), "beacon_id")
}

func TestListSaved(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	e := newEnv()
	later := e.savedRow(1, e.now.Add(5*time.Hour), nil)
	soon := e.savedRow(2, e.now.Add(time.Hour), func(b *Beacon) { b.Status = StatusFull })
	e.savedRow(3, e.now.Add(-5*time.Hour), nil)
	e.savedRow(4, e.now.Add(time.Hour), func(b *Beacon) { b.Status = StatusCancelled })
	e.savedRow(5, e.now.Add(time.Hour), func(b *Beacon) { b.Hidden = true })
	e.savedRow(6, e.now.Add(time.Hour), func(b *Beacon) { b.CommunityID = "0000000000000000777" }) // not a member
	delete(e.repo.docs, e.savedRow(7, e.now.Add(time.Hour), nil))
	views, err := e.svc.ListSaved(ctx, testViewer)
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(viewIDs(views)); got != fmt.Sprint([]string{soon, later}) {
		t.Errorf("views = %v", got)
	}
	for _, v := range views {
		if !v.Viewer.Saved {
			t.Errorf("%s does not read saved", v.Beacon.ID)
		}
	}
	e.graph.snaps[testViewer] = graph.Snapshot{Blocked: map[string]bool{testOrganiser: true}}
	if views, err = e.svc.ListSaved(ctx, testViewer); err != nil || len(views) != 0 {
		t.Errorf("across a block: %v, %v", viewIDs(views), err)
	}
}

func TestSaved_Handlers(t *testing.T) {
	t.Parallel()
	e := newEnv()
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: testViewer})
	b := e.hostedRow("0000000000000000001", e.now.Add(time.Hour))
	e.repo.docs[b.ID] = b
	srv := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), e.svc)
	res, err := srv.SetBeaconSaved(ctx, connect.NewRequest(&beaconsv1.SetBeaconSavedRequest{BeaconId: b.ID, Saved: true, IdempotencyKey: savedKey}))
	if err != nil || !res.Msg.GetSaved() {
		t.Fatalf("save = %v, %v", res, err)
	}
	list, err := srv.ListSavedBeacons(ctx, connect.NewRequest(&beaconsv1.ListSavedBeaconsRequest{}))
	if err != nil || len(list.Msg.GetViews()) != 1 || !list.Msg.GetViews()[0].GetViewer().GetSaved() {
		t.Fatalf("list = %v, %v", list, err)
	}
}
