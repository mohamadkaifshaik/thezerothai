package beacons

import (
	"context"
	"testing"
	"time"
)

// TestInLivePlan: the organiser or an ACCEPTED participant of a plan that has not ended, been cancelled or hidden.
func TestInLivePlan(t *testing.T) {
	const id = "1234567890123456789"
	live := Beacon{ID: id, OrganiserID: "org", Status: StatusOpen, StartAt: testNow.Add(time.Hour), EndAt: testNow.Add(2 * time.Hour)}
	mine := Membership{BeaconID: id, Role: RoleParticipant, State: PStateAccepted, EndAt: live.EndAt}
	with := func(f func(*Beacon)) Beacon { b := live; f(&b); return b }
	for name, tc := range map[string]struct {
		m    Membership
		b    Beacon
		want bool
	}{
		"accepted":  {mine, live, true},
		"organiser": {Membership{BeaconID: id, Role: RoleOrganiser}, live, true},
		"full":      {mine, with(func(b *Beacon) { b.Status = StatusFull }), true},
		"asked":     {Membership{BeaconID: id, Role: RoleParticipant, State: PStateRequested}, live, false},
		"no row":    {Membership{BeaconID: "another"}, live, false},
		"cancelled": {mine, with(func(b *Beacon) { b.Status = StatusCancelled }), false},
		"hidden":    {mine, with(func(b *Beacon) { b.Hidden = true }), false},
		"over":      {mine, with(func(b *Beacon) { b.StartAt, b.EndAt = testNow.Add(-3*time.Hour), testNow.Add(-time.Hour) }), false},
		"deleted":   {mine, Beacon{ID: "another"}, false},
	} {
		t.Run(name, func(t *testing.T) {
			e := newEnv()
			e.repo.theirs = map[string]Membership{testViewer + "|" + tc.m.BeaconID: tc.m}
			e.repo.docs[tc.b.ID] = tc.b
			got, err := e.svc.(*service).InLivePlan(context.Background(), testViewer, id)
			if err != nil || got != tc.want {
				t.Errorf("got %v, %v, want %v", got, err, tc.want)
			}
		})
	}
	e := newEnv()
	if got, err := e.svc.(*service).InLivePlan(context.Background(), testViewer, "../x"); err != nil || got {
		t.Errorf("a malformed id = %v, %v", got, err)
	}
}
