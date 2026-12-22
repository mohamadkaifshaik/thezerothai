package messaging

import (
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

func rejoinReq(gid, dev string) *messagingv1.RejoinGroupRequest {
	return &messagingv1.RejoinGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, DeviceId: dev}
}

func memberOf(g *messagingv1.Group, uid string) *messagingv1.GroupMember {
	for _, m := range g.GetMembers() {
		if m.GetUser().GetUserId() == uid {
			return m
		}
	}
	return nil
}

// A device still in the tree becomes a pending removal (its stale leaf goes first) and is listed for re-adding; the
// group's place in the inbox does not move; asking again writes nothing.
func TestRejoinGroup_StaleDeviceIsPendingAndListed(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob, gCarol).GetId()
	before := r.groups.groups[gid].UpdatedAt
	r.now = r.now.Add(time.Hour)
	resp, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 1)))
	if err != nil {
		t.Fatalf("RejoinGroup: %v", err)
	}
	stored := r.groups.groups[gid]
	if slices.Contains(stored.Devices[bob], devOf(bob, 1)) || !slices.Contains(stored.PendingDevices, devOf(bob, 1)) {
		t.Errorf("devices = %v pending = %v, want bob's device moved to pending", stored.Devices, stored.PendingDevices)
	}
	if got := memberOf(resp.GetGroup(), bob).GetRejoinDeviceIds(); !slices.Equal(got, []string{devOf(bob, 1)}) {
		t.Errorf("rejoin_device_ids = %v, want bob's device", got)
	}
	if !stored.UpdatedAt.Equal(before) {
		t.Errorf("updatedAt moved: %v -> %v", before, stored.UpdatedAt)
	}
	writes := r.groups.writes
	if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 1))); err != nil || r.groups.writes != writes {
		t.Errorf("again: err %v, writes %d -> %d; want a success that writes nothing", err, writes, r.groups.writes)
	}
	// Sends wait for the stale leaf's removal, as for a leaver.
	_, err = r.svc.SendGroupMessage(verifiedCtx(), alice, encSendReq(gid, 1))
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
}

// A device the group never had (a reinstall, a device added later) is only listed.
func TestRejoinGroup_DeviceNotInTreeIsOnlyListed(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 2))); err != nil {
		t.Fatalf("RejoinGroup: %v", err)
	}
	stored := r.groups.groups[gid]
	if len(stored.PendingDevices) != 0 || !slices.Equal(stored.Rejoin[bob], []string{devOf(bob, 2)}) {
		t.Errorf("pending = %v rejoin = %v, want only the rejoin entry", stored.PendingDevices, stored.Rejoin)
	}
}

// Removal, then a welcome: the device is back in the group's record and off the rejoin list.
func TestRejoinGroup_WelcomeClearsTheEntry(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 1))); err != nil {
		t.Fatalf("RejoinGroup: %v", err)
	}
	remove := &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: mlsChange(alice, 1), RemovedDeviceIds: []string{devOf(bob, 1)}}
	if _, err := r.svc.CommitGroup(verifiedCtx(), alice, remove); err != nil {
		t.Fatalf("removal commit: %v", err)
	}
	if g := r.groups.groups[gid]; len(g.PendingDevices) != 0 || len(g.Rejoin[bob]) != 1 {
		t.Fatalf("after removal: pending = %v rejoin = %v, want none pending and bob still listed", g.PendingDevices, g.Rejoin)
	}
	add := &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 2, Change: mlsChange(alice, 2, devOf(bob, 1))}
	if _, err := r.svc.CommitGroup(verifiedCtx(), alice, add); err != nil {
		t.Fatalf("re-add commit: %v", err)
	}
	g := r.groups.groups[gid]
	if !slices.Contains(g.Devices[bob], devOf(bob, 1)) || len(g.Rejoin) != 0 {
		t.Errorf("after re-add: devices = %v rejoin = %v, want bob's device back and no rejoin entry", g.Devices, g.Rejoin)
	}
	resp, err := r.svc.ListGroupWelcomes(verifiedCtx(), bob, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(bob, 1)})
	if err != nil || !slices.ContainsFunc(resp.GetWelcomes(), func(w *messagingv1.GroupWelcome) bool { return w.GetMlsEpoch() == 2 }) {
		t.Errorf("bob's welcomes = %v, %v; want the re-add's welcome (built on epoch 2)", resp, err)
	}
}

func TestRejoinGroup_Refusals(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	plain := r.create(t, bob).GetId()

	_, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(alice, 1)))
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	_, err = r.svc.RejoinGroup(verifiedCtx(), gDan, rejoinReq(gid, devOf(gDan, 1)))
	if code, _, _ := reasonOf(t, err); code != connect.CodeNotFound {
		t.Errorf("non-member = %v, want NOT_FOUND", err)
	}
	_, err = r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(plain, devOf(bob, 1)))
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

// A member who leaves takes their rejoin entries along.
func TestRejoinGroup_LeaveDropsTheEntry(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob, gCarol).GetId()
	if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 2))); err != nil {
		t.Fatalf("RejoinGroup: %v", err)
	}
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob}); err != nil {
		t.Fatalf("leave: %v", err)
	}
	if g := r.groups.groups[gid]; len(g.Rejoin) != 0 {
		t.Errorf("rejoin = %v, want none after bob left", g.Rejoin)
	}
}

func TestMarkRejoin_Bounded(t *testing.T) {
	g := GroupDoc{}
	for i := range maxRejoinPerMember + 3 {
		g.markRejoin(bob, devOf(bob, i))
	}
	if n := len(g.Rejoin[bob]); n != maxRejoinPerMember {
		t.Errorf("rejoin entries = %d, want %d", n, maxRejoinPerMember)
	}
}
