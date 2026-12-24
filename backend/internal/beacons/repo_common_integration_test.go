//go:build integration

package beacons

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// TestRepo_ParticipantStates: the rows of those asked about, in more than one query, and nobody else's.
func TestRepo_ParticipantStates(t *testing.T) {
	e := newRepoEnv(t)
	b := e.create(t, "host", "states-key-aaaaaaaa", e.beaconAt("host", "", e.now.Add(time.Hour))).Beacon
	e.seedParticipant(t, b.ID, "p01", PStateAccepted, b)
	e.seedParticipant(t, b.ID, "p35", PStateRequested, b)
	e.seedParticipant(t, b.ID, "other", PStateAccepted, b)
	uids := make([]string, 40)
	for i := range uids {
		uids[i] = fmt.Sprintf("p%02d", i)
	}
	got, err := e.repo.ParticipantStates(context.Background(), b.ID, uids)
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 2 || got["p01"] != PStateAccepted || got["p35"] != PStateRequested {
		t.Errorf("states = %v", got)
	}
}

// TestRepo_ListHostedAmong: live plans of those asked about, the first to end first, up to the limit.
func TestRepo_ListHostedAmong(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	var ids []string
	for i, host := range []string{"h2", "h1", "h2", "stranger"} {
		ids = append(ids, e.create(t, host, fmt.Sprintf("among-key-%08d", i), e.beaconAt(host, "", e.now.Add(time.Duration(4-i)*time.Hour))).Beacon.ID)
	}
	hosts := []string{"h1", "h2"}
	for i := len(hosts); i < hostsPerQuery; i++ {
		hosts = append(hosts, fmt.Sprintf("x%02d", i))
	}
	rows, err := e.repo.ListHostedAmong(ctx, hosts, e.now, 2)
	if err != nil {
		t.Fatal(err)
	}
	if len(rows) != 2 || rows[0].ID != ids[2] || rows[1].ID != ids[1] {
		t.Errorf("rows = %+v, want %s then %s", rows, ids[2], ids[1])
	}
	if rows, err := e.repo.ListHostedAmong(ctx, hosts, e.now.Add(48*time.Hour), 10); err != nil || len(rows) != 0 {
		t.Errorf("after they are over: %d, %v", len(rows), err)
	}
}
