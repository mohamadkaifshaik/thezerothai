package messaging

import (
	"errors"
	"fmt"
	"slices"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// The cap is one number on both sides of the wire, and groups_large does not go past it.
func TestGroupCaps(t *testing.T) {
	if MaxGroupMembers != 20 || MaxLargeGroupMembers != MaxGroupMembers || MaxGroupDevices != 20 || MaxGroupWelcomeDevices != MaxGroupDevices-1 {
		t.Fatalf("people %d (large %d), devices %d, welcomed at once %d; want 20 (20), 20, 19",
			MaxGroupMembers, MaxLargeGroupMembers, MaxGroupDevices, MaxGroupWelcomeDevices)
	}
}

// fullGroup is a group of alice and bob whose devices fill it: ten each.
func fullGroup() *GroupDoc {
	g := &GroupDoc{Members: []string{alice, bob, gCarol}, Admins: []string{alice}, Enc: groupEncMLS, MlsGen: 1, MlsEpoch: 4, Devices: map[string][]string{}}
	for i := range MaxGroupDevices / 2 {
		g.Devices[alice] = append(g.Devices[alice], devOf(alice, i+1))
		g.Devices[bob] = append(g.Devices[bob], devOf(bob, i+1))
	}
	return g
}

func TestApplyGroupCommit_DeviceCap(t *testing.T) {
	welcome := func(owner string, n int) welcomeTarget { return welcomeTarget{Owner: owner, DeviceID: devOf(owner, n)} }
	for _, tc := range []struct {
		name    string
		edit    func(g *GroupDoc)
		targets []welcomeTarget
		removed []string
		full    bool
	}{
		{name: "one more device", targets: []welcomeTarget{welcome(gCarol, 1)}, full: true},
		{name: "one leaves in the same commit", targets: []welcomeTarget{welcome(gCarol, 1)}, removed: []string{devOf(bob, 10)}},
		{name: "a listed device is welcomed again", targets: []welcomeTarget{welcome(bob, 3)}},
		{name: "a key update", targets: nil},
		{name: "a removal", removed: []string{devOf(bob, 10)}},
		{name: "a leaver's device is still in the tree", edit: func(g *GroupDoc) {
			g.Devices[bob], g.PendingDevices = g.Devices[bob][:9], []string{devOf(bob, 10)}
		}, targets: []welcomeTarget{welcome(gCarol, 1)}, full: true},
		{name: "a pending device that is still listed counts once", edit: func(g *GroupDoc) {
			g.Devices[bob], g.PendingDevices = g.Devices[bob][:9], []string{devOf(bob, 9)}
		}, targets: []welcomeTarget{welcome(gCarol, 1)}},
		// Nothing makes such a group any more; one that exists must still be able to shrink and renew its keys.
		{name: "over the cap already: a key update", edit: func(g *GroupDoc) { g.Devices[gCarol] = []string{devOf(gCarol, 1)} }},
		{name: "over the cap already: a removal", edit: func(g *GroupDoc) { g.Devices[gCarol] = []string{devOf(gCarol, 1), devOf(gCarol, 2)} }, removed: []string{devOf(gCarol, 2)}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			g := fullGroup()
			if tc.edit != nil {
				tc.edit(g)
			}
			err := applyGroupCommit(g, alice, &groupMLS{Gen: 1, Epoch: 4, SenderDevice: devOf(alice, 1), Targets: tc.targets, Removed: tc.removed}, nil)
			if got := errors.Is(err, errGroupDevicesFull); got != tc.full || (err != nil && !got) {
				t.Errorf("err = %v, want full = %t", err, tc.full)
			}
		})
	}
}

// Through the RPCs: a group filled with devices refuses the next one with LIMIT_REACHED "group_devices", for its own
// members and for a new one, and takes it once there is room.
func TestEncryptedGroup_FullOfDevices(t *testing.T) {
	r := encGroupRig(t)
	var people, devs []string
	for i := range 9 {
		u := fmt.Sprintf("uid-cap-%d", i)
		people = append(people, u)
		r.profs.profiles[u] = activeProfile(u, u, r.now.AddDate(0, -3, 0))
		r.devices.active[u] = []string{devOf(u, 1), devOf(u, 2)}
		devs = append(devs, devOf(u, 1), devOf(u, 2))
	}
	devs = append(devs, devOf(alice, 2))
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Full", MemberIds: people, MlsInit: mlsChange(alice, 0, devs...)})
	if err != nil {
		t.Fatalf("a group of exactly %d devices: %v", MaxGroupDevices, err)
	}
	gid := resp.GetGroup().GetId()

	wantFull := func(err error) {
		t.Helper()
		ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED)
		if ae.Metadata["limit"] != "group_devices" {
			t.Errorf("limit = %q, want group_devices", ae.Metadata["limit"])
		}
	}
	r.devices.active[people[0]] = append(slices.Clone(r.devices.active[people[0]]), devOf(people[0], 3))
	commit := func(c *messagingv1.GroupMlsChange, removed ...string) error {
		_, err := r.svc.CommitGroup(verifiedCtx(), people[0], &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: c, RemovedDeviceIds: removed})
		return err
	}
	wantFull(commit(mlsChange(people[0], 1, devOf(people[0], 3))))
	_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{
		IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{bob}, Mls: mlsChange(alice, 1, devOf(bob, 1)), MlsGeneration: 1, MlsEpoch: 1,
	})
	wantFull(err)
	if g := r.groups.groups[gid]; g.isMember(bob) || g.MlsEpoch != 1 {
		t.Errorf("a refused add changed the group: %d members, epoch %d", len(g.Members), g.MlsEpoch)
	}
	if err := commit(mlsChange(people[0], 1, devOf(people[0], 3)), devOf(people[0], 2)); err != nil {
		t.Errorf("one device for another: %v", err)
	}
}
