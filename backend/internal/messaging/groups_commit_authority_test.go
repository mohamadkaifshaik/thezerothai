package messaging

import (
	"slices"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// Audit P0 (PR 1.3): a CommitGroup removal of a device another member still lists is an admin's call. Before, any
// member could evict anyone with a bare commit.
func TestCommitGroup_RemovalAuthority(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob, gCarol).GetId() // alice (admin) devices 1, 2; bob 1; carol 1

	commit := func(uid string, epoch uint64, removed ...string) error {
		_, err := r.svc.CommitGroup(verifiedCtx(), uid, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid,
			MlsGeneration: 1, MlsEpoch: epoch, Change: mlsChange(uid, epoch), RemovedDeviceIds: removed})
		return err
	}

	// Bob (not an admin) cannot take Carol's or Alice's device out.
	for _, d := range []string{devOf(gCarol, 1), devOf(alice, 2)} {
		err := commit(bob, 1, d)
		_ = wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
	}
	g := r.groups.groups[gid]
	if g.MlsEpoch != 1 || !slices.Contains(g.Devices[gCarol], devOf(gCarol, 1)) {
		t.Fatalf("a refused commit changed the group: epoch %d, devices %v", g.MlsEpoch, g.Devices)
	}

	// A plain key rotation (no removal) and a removal of a device no member lists are any member's.
	if err := commit(bob, 1); err != nil {
		t.Fatalf("self update: %v", err)
	}
	if err := commit(bob, 2, "orphan-device-000001"); err != nil {
		t.Fatalf("orphan removal: %v", err)
	}

	// A pending device (Carol left) is any member's to remove.
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), gCarol, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: gCarol}); err != nil {
		t.Fatalf("leave: %v", err)
	}
	if err := commit(bob, 3, devOf(gCarol, 1)); err != nil {
		t.Fatalf("pending removal: %v", err)
	}

	// The admin may remove another member's device.
	if err := commit(alice, 4, devOf(bob, 1)); err != nil {
		t.Fatalf("admin removal: %v", err)
	}
	if g := r.groups.groups[gid]; g.MlsEpoch != 5 || len(g.Devices[bob]) != 0 {
		t.Fatalf("after the admin removal: epoch %d, bob's devices %v", g.MlsEpoch, g.Devices[bob])
	}
}

func TestCommitRemovalsAllowed(t *testing.T) {
	g := GroupDoc{
		Members: []string{"a", "b", "c"}, Admins: []string{"a"},
		Devices:        map[string][]string{"a": {"a1"}, "b": {"b1", "b2"}, "c": {"c1"}},
		PendingDevices: []string{"x1"},
	}
	for _, tc := range []struct {
		uid     string
		removed []string
		want    bool
	}{
		{"b", nil, true},
		{"b", []string{"b2"}, true},        // own device
		{"b", []string{"x1"}, true},        // pending
		{"b", []string{"zz"}, true},        // listed by no member
		{"b", []string{"c1"}, false},       // another member's
		{"b", []string{"b2", "a1"}, false}, // one bad id refuses the whole commit
		{"a", []string{"b1", "c1"}, true},  // admin
	} {
		if got := commitRemovalsAllowed(&g, tc.uid, tc.removed); got != tc.want {
			t.Errorf("commitRemovalsAllowed(%s, %v) = %v, want %v", tc.uid, tc.removed, got, tc.want)
		}
	}
}
