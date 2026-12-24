package beacons

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

func (e *env) state(m Membership, uid, state string) {
	if e.repo.participants == nil {
		e.repo.participants = map[string]Participant{}
	}
	e.repo.participants[e.repo.pkey(m.BeaconID, uid)] = Participant{UID: uid, State: state}
}

func (e *env) plansWith(t *testing.T, peers ...string) (map[string]Beacon, map[string]bool) {
	t.Helper()
	plans, asked, err := e.svc.(*service).PlansWith(context.Background(), testViewer, peers)
	if err != nil {
		t.Fatal(err)
	}
	return plans, asked
}

func TestPlansWith(t *testing.T) {
	t.Parallel()
	e := newEnv()
	theirs := e.sharedBeacon(0, "host")
	mine := e.sharedBeacon(1, testViewer)
	e.repo.memberships = []Membership{theirs, mine}
	e.state(theirs, "going", PStateAccepted)
	e.state(mine, "going", PStateAccepted)
	e.state(mine, "asker", PStateRequested)
	e.state(theirs, "asker", PStateRequested) // not the caller's to know
	e.state(theirs, "left", "left")
	plans, asked := e.plansWith(t, "going", "asker", "host", "left", "stranger")
	if len(plans) != 3 || plans["going"].ID != theirs.BeaconID || plans["host"].ID != theirs.BeaconID || plans["asker"].ID != mine.BeaconID {
		t.Errorf("plans = %v", plans)
	}
	if len(asked) != 1 || !asked["asker"] {
		t.Errorf("asked = %v", asked)
	}
}

// TestPlansWith_CommunityPlanNeedsBothInIt: a member who left the community is not in the plan's audience any more.
func TestPlansWith_CommunityPlanNeedsBothInIt(t *testing.T) {
	t.Parallel()
	e := newEnv()
	m := e.sharedBeacon(0, "host")
	b := e.repo.docs[m.BeaconID]
	b.CommunityID = testCommunity
	e.repo.docs[m.BeaconID] = b
	e.repo.memberships = []Membership{m}
	for _, uid := range []string{"member", "left"} {
		e.state(m, uid, PStateAccepted)
	}
	for _, uid := range []string{testViewer, "member"} {
		e.comm.roles[testCommunity+"|"+uid] = communities.RoleMember
	}
	if plans, _ := e.plansWith(t, "member", "left"); len(plans) != 1 || plans["member"].ID != b.ID {
		t.Errorf("plans = %v", plans)
	}
	delete(e.comm.roles, testCommunity+"|"+testViewer)
	if plans, _ := e.plansWith(t, "member"); len(plans) != 0 {
		t.Errorf("the viewer left the community: %v", plans)
	}
}

func TestPlansWith_AskedOnlyOnesOwn(t *testing.T) {
	t.Parallel()
	e := newEnv()
	theirs := e.sharedBeacon(0, "host")
	e.repo.memberships = []Membership{theirs}
	e.state(theirs, "asker", PStateRequested)
	if plans, _ := e.plansWith(t, "asker"); len(plans) != 0 {
		t.Errorf("told of a request to someone else's plan: %v", plans)
	}
}

func TestPlansWith_LeavesOut(t *testing.T) {
	t.Parallel()
	for name, change := range map[string]func(e *env, b *Beacon){
		"hidden":    func(_ *env, b *Beacon) { b.Hidden = true },
		"cancelled": func(_ *env, b *Beacon) { b.Status = StatusCancelled },
		"blocked organiser": func(e *env, _ *Beacon) {
			e.graph.snaps[testViewer] = graph.Snapshot{Blocked: map[string]bool{"host": true}}
		},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e := newEnv()
			m := e.sharedBeacon(0, "host")
			e.repo.memberships = []Membership{m}
			e.state(m, "going", PStateAccepted)
			b := e.repo.docs[m.BeaconID]
			change(e, &b)
			e.repo.docs[m.BeaconID] = b
			if plans, _ := e.plansWith(t, "going"); len(plans) != 0 {
				t.Errorf("plans = %v", plans)
			}
		})
	}
}

func TestPlansWith_ReadsAtMostFivePlans(t *testing.T) {
	t.Parallel()
	e := newEnv()
	for i := range 8 {
		e.repo.memberships = append(e.repo.memberships, e.sharedBeacon(i, "host"))
	}
	e.plansWith(t, "going")
	if n := len(e.repo.stateReads); n != commonPlans {
		t.Errorf("participant queries = %d, want %d", n, commonPlans)
	}
}

func TestHostingSoon(t *testing.T) {
	t.Parallel()
	e := newEnv()
	row := func(id, host string, in time.Duration) Beacon {
		b := e.hostedRow(id, e.now.Add(in))
		b.OrganiserID = host
		return b
	}
	private, hidden := row("3", "a", time.Hour), row("4", "a", time.Hour)
	private.CommunityID, hidden.Hidden = testCommunity, true
	running := row("5", "a", -time.Minute)
	e.repo.hosted = []Beacon{running, private, hidden, row("2", "a", 5*time.Hour), row("1", "a", 3*time.Hour), row("6", "b", 8*24*time.Hour)}
	hosts := []string{"a", "b"}
	for i := range 20 {
		hosts = append(hosts, fmt.Sprintf("h%d", i))
	}
	got, err := e.svc.(*service).HostingSoon(context.Background(), hosts)
	if err != nil || len(got) != 1 || got["a"].ID != "1" {
		t.Errorf("hosting = %v, %v", got, err)
	}
	if len(e.repo.among) != 2 || len(e.repo.among[0]) != hostsPerQuery || len(e.repo.among[1]) != 7 {
		t.Errorf("queries = %v", e.repo.among)
	}
}
