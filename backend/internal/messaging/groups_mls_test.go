package messaging

import (
	"context"
	"encoding/binary"
	"fmt"
	"strings"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// devOf is a well-formed device id of uid (keys.ValidDeviceID: 16-64 of [A-Za-z0-9_-]).
func devOf(uid string, n int) string { return fmt.Sprintf("dev-%s-%08d", uid, n) }

func encGroupRig(t *testing.T) *groupRig {
	t.Helper()
	return newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On}, flags.Spec{Name: keys.FlagName, Mode: flags.On})
}

// testGroupMLSID is the MLS group id of the tests' groups at generation 1.
const testGroupMLSID = "mls-group-generation-1"

// mlsWire frames body as an RFC 9420 PrivateMessage: what a real commit looks like to the server.
func mlsWire(group string, epoch uint64, contentType byte, body string) []byte {
	vec := func(b, v []byte) []byte {
		if len(v) < 1<<6 {
			return append(append(b, byte(len(v))), v...)
		}
		return append(binary.BigEndian.AppendUint32(b, uint32(len(v))|2<<30), v...)
	}
	b := vec([]byte{0, 1, 0, 2}, []byte(group))
	b = append(binary.BigEndian.AppendUint64(b, epoch), contentType)
	b = vec(b, nil)
	b = vec(b, []byte("sender-data"))
	return vec(b, []byte(body))
}

func mlsChange(sender string, epoch uint64, welcomed ...string) *messagingv1.GroupMlsChange {
	c := &messagingv1.GroupMlsChange{Commit: mlsWire(testGroupMLSID, epoch, mlsContentCommit, "commit-"+sender), SenderDeviceId: devOf(sender, 1)}
	if len(welcomed) > 0 {
		c.Welcome = []byte("welcome")
		c.WelcomeDeviceIds = welcomed
	}
	return c
}

func (r *groupRig) createEnc(t *testing.T, members ...string) *messagingv1.Group {
	t.Helper()
	var devs []string
	for _, m := range members {
		devs = append(devs, devOf(m, 1))
	}
	devs = append(devs, devOf(alice, 2))
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Secret", MemberIds: members, MlsInit: mlsChange(alice, 0, devs...)})
	if err != nil {
		t.Fatalf("CreateGroup encrypted: %v", err)
	}
	return resp.GetGroup()
}

func encSendReq(gid string, epoch uint64) *messagingv1.SendGroupMessageRequest {
	return &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Ciphertext: []byte("ct"), ReportCommitment: make([]byte, CommitmentBytes), MlsGeneration: 1, MlsEpoch: epoch}
}

func TestEncryptedGroup_CreateStoresCommitWelcomesAndPair(t *testing.T) {
	r := encGroupRig(t)
	g := r.createEnc(t, bob, gCarol)
	if g.GetEncryption() != messagingv1.GroupEncryption_GROUP_ENCRYPTION_MLS || g.GetMlsGeneration() != 1 || g.GetMlsEpoch() != 1 {
		t.Fatalf("group = %+v, want MLS at (1, 1)", g)
	}
	for _, m := range g.GetMembers() {
		if want := map[string]int{alice: 2, bob: 1, gCarol: 1}[m.GetUser().GetUserId()]; len(m.GetDeviceIds()) != want {
			t.Errorf("member %s device_ids = %v, want %d", m.GetUser().GetUserId(), m.GetDeviceIds(), want)
		}
	}
	if c, ok := r.groups.commits[g.GetId()][commitPair{1, 0}]; !ok || !strings.Contains(string(c.Data), "commit-"+alice) || c.SenderDevice != devOf(alice, 1) {
		t.Errorf("commits = %+v, want the init commit built on epoch 0", r.groups.commits[g.GetId()])
	}
	for _, u := range []string{bob, gCarol} {
		resp, err := r.svc.ListGroupWelcomes(context.Background(), u, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(u, 1)})
		if err != nil || len(resp.GetWelcomes()) != 1 || resp.GetWelcomes()[0].GetGroupId() != g.GetId() || resp.GetWelcomes()[0].GetMlsEpoch() != 0 {
			t.Fatalf("%s welcomes = %+v, %v", u, resp, err)
		}
		if _, err := r.svc.AckGroupWelcomes(context.Background(), u, &messagingv1.AckGroupWelcomesRequest{IdempotencyKey: groupKey(), DeviceId: devOf(u, 1), Ids: []string{resp.GetWelcomes()[0].GetId()}}); err != nil {
			t.Fatalf("ack: %v", err)
		}
	}
	stored := r.groups.groups[g.GetId()]
	if len(stored.Devices[alice]) != 2 || len(stored.Devices[bob]) != 1 {
		t.Errorf("device record = %+v, want alice's 2 (sender + welcomed) and bob's 1", stored.Devices)
	}
	// A welcome to someone outside the group is refused, and so is a member left without a welcome.
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{bob}, MlsInit: mlsChange(alice, 0, devOf(gDan, 1))})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	_, err = r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{bob, gCarol}, MlsInit: mlsChange(alice, 0, devOf(bob, 1))})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

func TestEncryptedGroup_SendNeedsCiphertextAtThePair(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	_, err := r.svc.SendGroupMessage(verifiedCtx(), bob, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: "plain"})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ENCRYPTION_REQUIRED)
	_, err = r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(gid, 7))
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	if ae.Metadata["epoch"] != "1" {
		t.Errorf("stale metadata = %v, want epoch 1", ae.Metadata)
	}
	resp, err := r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(gid, 1))
	if err != nil || !resp.GetMessage().GetEncrypted() || string(resp.GetMessage().GetCiphertext()) != "ct" || resp.GetMessage().GetText() != "" {
		t.Fatalf("encrypted send = %+v, %v", resp, err)
	}
	if got := r.groups.groups[gid]; got.Unread[alice] != 1 || got.Last.Snippet != "" {
		t.Errorf("group = %+v, want alice unread 1 and no snippet", got)
	}
	if n := len(r.events.got); n == 0 || !r.events.got[n-1].Group || r.events.got[n-1].ConversationID != gid {
		t.Errorf("push events = %+v, want a group push for %s", r.events.got, gid)
	}
	for _, e := range r.events.synced {
		if !e.Group {
			t.Errorf("sync event %+v is not marked as a group", e)
		}
	}
	// Edits travel inside the encryption; unsend deletes the ciphertext.
	_, err = r.svc.EditGroupMessage(verifiedCtx(), bob, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: resp.GetMessage().GetId(), Text: "x"})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ENCRYPTION_REQUIRED)
	un, err := r.svc.UnsendGroupMessage(verifiedCtx(), bob, &messagingv1.UnsendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: resp.GetMessage().GetId()})
	if err != nil || len(un.GetMessage().GetCiphertext()) != 0 || len(r.groups.msgs[gid][resp.GetMessage().GetId()].Ciphertext) != 0 {
		t.Fatalf("unsend = %+v, %v; want the ciphertext gone", un, err)
	}
	// A control message is stored without preview, unread or push.
	pushes := len(r.events.got)
	ctl := encSendReq(gid, 1)
	ctl.ControlMessage = true
	if _, err := r.svc.SendGroupMessage(verifiedCtx(), bob, ctl); err != nil {
		t.Fatalf("control: %v", err)
	}
	if got := r.groups.groups[gid].Unread[alice]; got != 1 || len(r.events.got) != pushes {
		t.Errorf("control moved unread to %d / pushes +%d", got, len(r.events.got)-pushes)
	}
}

func TestEncryptedGroup_AddRemoveLeaveAndCommit(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()

	// An add needs the commit at the pair and a welcome for the new member.
	_, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gCarol}})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gCarol},
		Mls: mlsChange(alice, 5, devOf(gCarol, 1)), MlsGeneration: 1, MlsEpoch: 5})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	add, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gCarol},
		Mls: mlsChange(alice, 1, devOf(gCarol, 1)), MlsGeneration: 1, MlsEpoch: 1})
	if err != nil || add.GetGroup().GetMlsEpoch() != 2 || add.GetGroup().GetMemberCount() != 3 {
		t.Fatalf("add = %+v, %v; want epoch 2 and 3 members", add, err)
	}

	// Carol leaves: her devices become pending and sends wait for a commit removing them.
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), gCarol, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: gCarol}); err != nil {
		t.Fatalf("leave: %v", err)
	}
	pending := r.groups.groups[gid].PendingDevices
	if len(pending) != 1 || pending[0] != devOf(gCarol, 1) {
		t.Fatalf("pending = %v, want carol's device", pending)
	}
	_, err = r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(gid, 2))
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	if ae.Metadata["membership"] != "pending" {
		t.Errorf("metadata = %v, want membership pending", ae.Metadata)
	}
	commit := &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 2, Change: mlsChange(bob, 2), RemovedDeviceIds: pending}
	cr, err := r.svc.CommitGroup(verifiedCtx(), bob, commit)
	if err != nil || cr.GetMlsEpoch() != 3 || len(r.groups.groups[gid].PendingDevices) != 0 {
		t.Fatalf("commit = %+v, %v; pending %v", cr, err, r.groups.groups[gid].PendingDevices)
	}
	if again, err := r.svc.CommitGroup(verifiedCtx(), bob, commit); err != nil || again.GetMlsEpoch() != 3 {
		t.Errorf("replay = %+v, %v; want the current pair", again, err)
	}
	if _, err := r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(gid, 3)); err != nil {
		t.Fatalf("send after the removal commit: %v", err)
	}
	// Catch-up lists every commit after a pair.
	list, err := r.svc.ListGroupCommits(context.Background(), bob, &messagingv1.ListGroupCommitsRequest{GroupId: gid, AfterGeneration: 1, AfterEpoch: 0})
	if err != nil || len(list.GetCommits()) != 2 || list.GetCommits()[0].GetMlsEpoch() != 1 {
		t.Fatalf("commits after (1,0) = %+v, %v; want the add and the removal", list, err)
	}

	// An admin removal carries its commit; a plaintext group refuses one.
	rm, err := r.svc.RemoveGroupMember(verifiedCtx(), alice, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob,
		Mls: mlsChange(alice, 3), MlsGeneration: 1, MlsEpoch: 3})
	if err != nil || rm.GetGroup().GetMlsEpoch() != 4 || len(r.groups.groups[gid].Devices[bob]) != 0 {
		t.Fatalf("admin removal = %+v, %v", rm, err)
	}
	plain := r.create(t, bob).GetId()
	_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: plain, MemberIds: []string{gCarol}, Mls: mlsChange(alice, 1, devOf(gCarol, 1)), MlsGeneration: 1, MlsEpoch: 1})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

func TestEncryptedGroup_NeedsE2EEForEveryone(t *testing.T) {
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{alice: {}}})
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{bob}, MlsInit: mlsChange(alice, 0, devOf(bob, 1))})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE)
	_, err = r.svc.CreateGroup(verifiedCtx(), bob, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{alice}, MlsInit: mlsChange(bob, 0, devOf(alice, 1))})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
}

func TestSharesEncryptedGroup(t *testing.T) {
	r := encGroupRig(t)
	enc := r.createEnc(t, bob).GetId()
	plain := r.create(t, bob).GetId()
	for _, tc := range []struct {
		caller, target, gid string
		want                bool
	}{{alice, bob, enc, true}, {bob, alice, enc, true}, {alice, gCarol, enc, false}, {alice, bob, plain, false}, {alice, alice, enc, false}, {alice, bob, "nope", false}} {
		got, err := r.svc.SharesEncryptedGroup(context.Background(), tc.caller, tc.target, tc.gid)
		if err != nil || got != tc.want {
			t.Errorf("SharesEncryptedGroup(%s, %s, %s) = %v, %v; want %v", tc.caller, tc.target, tc.gid, got, err, tc.want)
		}
	}
}

// The group twin of TestValidateEncrypted_RefusesAPlaintextControlMessage.
func TestValidateGroupCiphertext_RefusesAPlaintextControlMessage(t *testing.T) {
	got, err := validateGroupCiphertext(&messagingv1.SendGroupMessageRequest{ControlMessage: true, Text: "hello"})
	if err == nil {
		t.Fatalf("validateGroupCiphertext = %v, nil; want a VALIDATION error", got)
	}
	if f := fieldOf(t, err); f != "control_message" {
		t.Errorf("field = %q, want control_message", f)
	}
	if got, err := validateGroupCiphertext(&messagingv1.SendGroupMessageRequest{Text: "hello"}); got != nil || err != nil {
		t.Errorf("a plaintext message = %v, %v; want nil, nil", got, err)
	}
}
