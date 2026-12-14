package keys

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"
)

// Audit P0 (PR 1.2): every removal, sign-out or REMOTE, takes the device out of the caller's encrypted groups through
// the GroupDevices seam before the device is deleted; a failure is a retryable UNAVAILABLE that leaves the device.

type fakeGroups struct {
	calls [][2]string
	err   error
}

func (g *fakeGroups) RemoveGroupDevice(_ context.Context, uid, deviceID string) (int, error) {
	g.calls = append(g.calls, [2]string{uid, deviceID})
	if g.err != nil {
		return 0, g.err
	}
	return 1, nil
}

func TestRemove_LeavesEncryptedGroupsFirst(t *testing.T) {
	ctx := context.Background()
	repo, clk := newFakeRepo(), &fakeClock{t: t0}
	groups := &fakeGroups{}
	s := New(Deps{Repo: repo, Now: clk.now, ReauthMaxAge: testReauthMaxAge, Groups: groups})
	mustRegister(t, s, devID, sigKey(1))
	if err := s.Remove(ctx, uidA, devID, RemoveSignOut); err != nil {
		t.Fatal(err)
	}
	if len(groups.calls) != 1 || groups.calls[0] != [2]string{uidA, devID} {
		t.Fatalf("group calls = %v, want one for (%s, %s)", groups.calls, uidA, devID)
	}
	if len(repo.devices[uidA]) != 0 {
		t.Fatal("device left behind")
	}
}

func TestRemove_GroupLeaveFailureKeepsTheDevice(t *testing.T) {
	ctx := context.Background()
	repo, clk := newFakeRepo(), &fakeClock{t: t0}
	groups := &fakeGroups{err: errors.New("firestore down")}
	s := New(Deps{Repo: repo, Now: clk.now, ReauthMaxAge: testReauthMaxAge, Groups: groups})
	mustRegister(t, s, devID, sigKey(1))
	err := s.Remove(ctx, uidA, devID, RemoveSignOut)
	if connect.CodeOf(err) != connect.CodeUnavailable {
		t.Fatalf("err = %v, want UNAVAILABLE", err)
	}
	if len(repo.devices[uidA]) != 1 {
		t.Fatal("the device was deleted although its groups still list it")
	}
	// The retry finishes both.
	groups.err = nil
	if err := s.Remove(ctx, uidA, devID, RemoveSignOut); err != nil {
		t.Fatal(err)
	}
	if len(repo.devices[uidA]) != 0 || len(groups.calls) != 2 {
		t.Fatalf("after retry: devices %d, group calls %d", len(repo.devices[uidA]), len(groups.calls))
	}
}

func TestRegister_StuckRemovalLeavesEncryptedGroupsFirst(t *testing.T) {
	ctx := context.Background()
	repo, clk := newFakeRepo(), &fakeClock{t: t0}
	groups := &fakeGroups{}
	s := New(Deps{Repo: repo, Now: clk.now, ReauthMaxAge: testReauthMaxAge, Groups: groups})

	fillToCap(t, s, repo, 0)
	stuckID := capID(0)

	// If leaveGroups fails during Register's stuck-removal cleanup, the stuck device must NOT be deleted.
	groups.err = errors.New("firestore down")
	newID := "device-new-slot-zzzz"
	if _, err := s.Register(ctx, uidA, newID, sigKey(99)); connect.CodeOf(err) != connect.CodeUnavailable {
		t.Fatalf("err = %v, want UNAVAILABLE", err)
	}
	if repo.find(uidA, stuckID) < 0 {
		t.Fatal("stuck device was deleted even though leaveGroups failed")
	}

	// Once leaveGroups succeeds, Register queues the MLS group removal and finishes cleaning up the stuck device.
	groups.err = nil
	if _, err := s.Register(ctx, uidA, newID, sigKey(99)); err != nil {
		t.Fatalf("Register retry failed: %v", err)
	}
	if repo.find(uidA, stuckID) >= 0 {
		t.Fatal("stuck device was not removed after leaveGroups succeeded")
	}
	if len(groups.calls) != 2 || groups.calls[1] != [2]string{uidA, stuckID} {
		t.Fatalf("group calls = %v, want (%s, %s)", groups.calls, uidA, stuckID)
	}
}
