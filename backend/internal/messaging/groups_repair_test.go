package messaging

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// resetSpecs: everything an admin's reset needs, "groups_reset" in mode for uids.
func resetSpecs(mode flags.Mode, uids ...string) []flags.Spec {
	allow := map[string]struct{}{}
	for _, u := range uids {
		allow[u] = struct{}{}
	}
	return []flags.Spec{{Name: FlagName, Mode: flags.On}, {Name: GroupsFlagName, Mode: flags.On}, {Name: keys.FlagName, Mode: flags.On},
		{Name: GroupsResetFlagName, Mode: mode, Allowlist: allow}}
}

// resetChange is the init commit of a new MLS group (epoch 0) that welcomes devices.
func resetChange(sender, group string, welcomed ...string) *messagingv1.GroupMlsChange {
	c := mlsChange(sender, 0, welcomed...)
	c.Commit = mlsWire(group, 0, mlsContentCommit, "reset-"+sender)
	return c
}

func encResetReq(gid string, expected uint64, c *messagingv1.GroupMlsChange) *messagingv1.ResetGroupEncryptionRequest {
	return &messagingv1.ResetGroupEncryptionRequest{IdempotencyKey: groupKey(), GroupId: gid, ExpectedGeneration: expected, Change: c}
}

// recordLogs sends the rig's log lines to the returned function, which answers those named msg.
func recordLogs(r *groupRig) func(t *testing.T, msg string) []map[string]any {
	var buf bytes.Buffer
	r.svc.d.Log = slog.New(slog.NewJSONHandler(&buf, nil))
	return func(t *testing.T, msg string) []map[string]any {
		t.Helper()
		var out []map[string]any
		for _, line := range strings.Split(strings.TrimSpace(buf.String()), "\n") {
			if line == "" {
				continue
			}
			var m map[string]any
			if err := json.Unmarshal([]byte(line), &m); err != nil {
				t.Fatal(err)
			}
			if m["msg"] == msg {
				out = append(out, m)
			}
		}
		for _, id := range []string{alice, bob, gCarol, "dev-"} {
			if strings.Contains(buf.String(), id) {
				t.Errorf("a log line holds a raw id (%s): %s", id, buf.String())
			}
		}
		return out
	}
}

func wantFields(t *testing.T, line map[string]any, want map[string]any) {
	t.Helper()
	for k, v := range want {
		if line[k] != v {
			t.Errorf("%s: %s = %v, want %v", line["msg"], k, line[k], v)
		}
	}
}

// Every way to put a commit in a group refuses one whose header is wrong, changes nothing, and logs who sent it.
func TestGroupCommit_HeaderIsChecked(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob, gCarol).GetId()
	logs := recordLogs(r)
	before := r.groups.writes
	bad := []struct {
		reason string
		commit []byte
	}{
		{"not_mls", []byte("junk")},
		{"wire_format", append([]byte{0, 1, 0, 1}, mlsWire(testGroupMLSID, 1, mlsContentCommit, "x")[4:]...)},
		{"content_type", mlsWire(testGroupMLSID, 1, 1, "x")},
		{"epoch_mismatch", mlsWire(testGroupMLSID, 2, mlsContentCommit, "x")},
		{"group_id_mismatch", mlsWire("another-group", 1, mlsContentCommit, "x")},
	}
	for _, tc := range bad {
		change := func(sender string, welcomed ...string) *messagingv1.GroupMlsChange {
			c := mlsChange(sender, 1, welcomed...)
			c.Commit = tc.commit
			return c
		}
		_, err := r.svc.CommitGroup(verifiedCtx(), bob, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: change(bob)})
		wantValidation(t, err, "commit")
		_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gDan}, Mls: change(alice, devOf(gDan, 1)), MlsGeneration: 1, MlsEpoch: 1})
		wantValidation(t, err, "commit")
		_, err = r.svc.RemoveGroupMember(verifiedCtx(), alice, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: gCarol, Mls: change(alice), MlsGeneration: 1, MlsEpoch: 1})
		wantValidation(t, err, "commit")
	}
	if r.groups.writes != before || r.groups.groups[gid].MlsEpoch != 1 {
		t.Fatalf("a refused commit changed the group: %d writes, epoch %d", r.groups.writes-before, r.groups.groups[gid].MlsEpoch)
	}
	lines := logs(t, logGroupCommitRefused)
	if len(lines) != 3*len(bad) {
		t.Fatalf("refusal lines = %d, want %d", len(lines), 3*len(bad))
	}
	for i, tc := range bad {
		wantFields(t, lines[3*i], map[string]any{"level": "WARN", "reason": tc.reason, "generation": 1.0, "epoch": 1.0,
			"group_hash": logger.HashConversation(gid), "uid_hash": logger.HashUID(bob), "device_hash": logger.HashDevice(devOf(bob, 1))})
	}
	// The create checks its init commit the same way: epoch 0.
	init := mlsChange(alice, 1, devOf(bob, 1))
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{bob}, MlsInit: init})
	wantValidation(t, err, "commit")
}

// A device's engine takes at most 64 KiB: a larger commit or welcome would be stored and then stop or strand members.
func TestGroupCommit_SizeIsWhatADeviceCanProcess(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	head := len(mlsWire(testGroupMLSID, 1, mlsContentCommit, strings.Repeat("x", 100))) - 100
	for size, ok := range map[int]bool{65536: true, 65537: false} {
		c := mlsChange(bob, 1)
		c.Commit = mlsWire(testGroupMLSID, 1, mlsContentCommit, strings.Repeat("x", size-head))
		if len(c.Commit) != size {
			t.Fatalf("test commit is %d bytes, want %d", len(c.Commit), size)
		}
		if _, err := validateGroupMLS(c, 1, 1, false, false, nil); (err == nil) != ok {
			t.Errorf("a commit of %d bytes = %v, want accepted %v", size, err, ok)
		}
	}
	c := mlsChange(alice, 1, devOf(gCarol, 1))
	c.Welcome = make([]byte, 65537)
	_, err := r.svc.CommitGroup(verifiedCtx(), alice, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: c})
	wantValidation(t, err, "welcome")
}

// A group from before the MLS group id was stored keeps working: its id is unknown, so it is not compared.
func TestGroupCommit_LegacyGroupWithoutItsMLSGroupID(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	g := r.groups.groups[gid]
	g.MlsGroupID = nil
	r.groups.groups[gid] = g
	c := mlsChange(bob, 1)
	c.Commit = mlsWire("whatever-it-is", 1, mlsContentCommit, "x")
	if _, err := r.svc.CommitGroup(verifiedCtx(), bob, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: c}); err != nil {
		t.Fatalf("commit to a legacy group: %v", err)
	}
	if got := r.groups.groups[gid].MlsGroupID; len(got) != 0 {
		t.Errorf("the group took %q from a commit: one bad commit would then lock everyone out", got)
	}
}

func TestListGroupCommits_NamesTheSenderDevice(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	resp, err := r.svc.ListGroupCommits(context.Background(), bob, &messagingv1.ListGroupCommitsRequest{GroupId: gid})
	if err != nil || len(resp.GetCommits()) != 1 || resp.GetCommits()[0].GetSenderDeviceId() != devOf(alice, 1) {
		t.Fatalf("commits = %+v, %v; want alice's device named", resp, err)
	}
	// A commit from before the field, and one of an erased account, name none.
	for name, c := range map[string]GroupCommitDoc{"legacy": {SenderID: alice, Gen: 1}, "erased": {SenderID: DeletedUID, SenderDevice: devOf(alice, 1), Gen: 1}} {
		r.groups.commits[gid] = map[commitPair]GroupCommitDoc{{1, 0}: c}
		resp, err := r.svc.ListGroupCommits(context.Background(), bob, &messagingv1.ListGroupCommitsRequest{GroupId: gid})
		if err != nil || len(resp.GetCommits()) != 1 || resp.GetCommits()[0].GetSenderDeviceId() != "" {
			t.Errorf("%s: commits = %+v, %v; want no device", name, resp, err)
		}
	}
}

func TestResetGroupEncryption_StartsTheNextGeneration(t *testing.T) {
	r := newGroupRig(t, resetSpecs(flags.On)...)
	gid := r.createEnc(t, bob, gCarol).GetId() // alice 1, 2; bob 1; carol 1
	if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 1))); err != nil {
		t.Fatal(err)
	}
	// Carol's second device joined later; her first is no longer active.
	g := r.groups.groups[gid]
	g.Devices[gCarol] = []string{devOf(gCarol, 1), devOf(gCarol, 2)}
	r.groups.groups[gid] = g
	r.devices.active[gCarol] = []string{devOf(gCarol, 2)}
	logs := recordLogs(r)
	synced := len(r.events.synced)
	r.now = r.now.Add(time.Minute)

	req := encResetReq(gid, 1, resetChange(alice, "gen-2", devOf(bob, 1)))
	resp, err := r.svc.ResetGroupEncryption(verifiedCtx(), alice, req)
	if err != nil {
		t.Fatalf("ResetGroupEncryption: %v", err)
	}
	out := resp.GetGroup()
	if out.GetMlsGeneration() != 2 || out.GetMlsEpoch() != 1 || len(out.GetPendingRemovalDeviceIds()) != 0 || out.GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_ENCRYPTION_RESET {
		t.Errorf("group = %+v, want (2, 1), nothing pending, the reset as its last event", out)
	}
	for uid, want := range map[string]struct{ in, waiting []string }{
		alice:  {[]string{devOf(alice, 1)}, []string{devOf(alice, 2)}},
		bob:    {[]string{devOf(bob, 1)}, nil},
		gCarol: {nil, []string{devOf(gCarol, 2)}}, // not her inactive device
	} {
		m := memberOf(out, uid)
		if !slices.Equal(m.GetDeviceIds(), want.in) || !slices.Equal(m.GetRejoinDeviceIds(), want.waiting) {
			t.Errorf("%s: devices %v, rejoin %v; want %+v", uid, m.GetDeviceIds(), m.GetRejoinDeviceIds(), want)
		}
	}
	// The permanent line, for every member.
	for _, uid := range []string{alice, bob, gCarol} {
		page, err := r.svc.ListGroupMessages(context.Background(), uid, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
		if err != nil || page.GetMessages()[0].GetEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_ENCRYPTION_RESET || page.GetMessages()[0].GetSenderId() != alice {
			t.Errorf("%s: newest = %+v, %v; want alice's reset line", uid, page.GetMessages(), err)
		}
	}
	if len(r.events.synced) != synced+1 {
		t.Errorf("sync nudges = %d, want one", len(r.events.synced)-synced)
	}
	// Bob is welcomed to the new generation, and catch-up gives its first commit after the old generation's.
	w, err := r.svc.ListGroupWelcomes(context.Background(), bob, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(bob, 1)})
	if err != nil || len(w.GetWelcomes()) != 1 || w.GetWelcomes()[0].GetMlsGeneration() != 2 || w.GetWelcomes()[0].GetMlsEpoch() != 0 {
		t.Errorf("bob's welcomes = %+v, %v; want the reset's at (2, 0)", w, err)
	}
	cs, err := r.svc.ListGroupCommits(context.Background(), bob, &messagingv1.ListGroupCommitsRequest{GroupId: gid, AfterGeneration: 1, AfterEpoch: 0})
	if err != nil || len(cs.GetCommits()) != 1 || cs.GetCommits()[0].GetMlsGeneration() != 2 {
		t.Errorf("commits after (1, 0) = %+v, %v; want the reset's", cs, err)
	}
	// The old generation is over: a send and a commit there are stale and say where the group is.
	_, err = r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(gid, 1))
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	if ae != nil && (ae.Metadata["generation"] != "2" || ae.Metadata["epoch"] != "1") {
		t.Errorf("stale metadata = %v, want (2, 1)", ae.Metadata)
	}
	send := encSendReq(gid, 1)
	send.MlsGeneration = 2
	if _, err := r.svc.SendGroupMessage(verifiedCtx(), bob, send); err != nil {
		t.Errorf("a send in the new generation: %v", err)
	}
	next := mlsChange(bob, 1, devOf(gCarol, 2))
	next.Commit = mlsWire("gen-2", 1, mlsContentCommit, "bob brings carol back")
	if _, err := r.svc.CommitGroup(verifiedCtx(), bob, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 2, MlsEpoch: 1, Change: next}); err != nil {
		t.Fatalf("a commit in the new generation: %v", err)
	}
	if got := r.groups.groups[gid]; got.MlsEpoch != 2 || len(got.Rejoin[gCarol]) != 0 || !slices.Contains(got.Devices[gCarol], devOf(gCarol, 2)) {
		t.Errorf("after carol's return: %+v", got)
	}

	// A retry of the reset, now that the group has moved on, answers it and writes nothing.
	writes := r.groups.writes
	again, err := r.svc.ResetGroupEncryption(verifiedCtx(), alice, req)
	if err != nil || again.GetGroup().GetMlsGeneration() != 2 || again.GetGroup().GetMlsEpoch() != 2 || r.groups.writes != writes {
		t.Errorf("retry = %+v, %v, %d writes; want the group as it is", again, err, r.groups.writes-writes)
	}
	lines := logs(t, logGroupReset)
	if len(lines) != 1 {
		t.Fatalf("reset lines = %d, want 1 (a retry logs none)", len(lines))
	}
	wantFields(t, lines[0], map[string]any{"generation": 2.0, "epoch": 1.0, "group_hash": logger.HashConversation(gid), "uid_hash": logger.HashUID(alice),
		"device_hash": logger.HashDevice(devOf(alice, 1)), "members": 3.0, "devices_welcomed": 1.0, "devices_waiting": 2.0})
}

func TestResetGroupEncryption_Refusals(t *testing.T) {
	r := newGroupRig(t, resetSpecs(flags.On)...)
	gid := r.createEnc(t, bob, gCarol).GetId()
	plain := r.create(t, bob).GetId()
	before, writes := r.groups.groups[gid], r.groups.writes
	call := func(uid string, req *messagingv1.ResetGroupEncryptionRequest) error {
		_, err := r.svc.ResetGroupEncryption(verifiedCtx(), uid, req)
		return err
	}
	welcomeBob := func(sender string) *messagingv1.GroupMlsChange { return resetChange(sender, "gen-2", devOf(bob, 1)) }

	_ = wantReason(t, call(bob, encResetReq(gid, 1, resetChange(bob, "gen-2", devOf(alice, 1)))), connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
	if code, _, _ := reasonOf(t, call(gDan, encResetReq(gid, 1, resetChange(gDan, "gen-2", devOf(bob, 1))))); code != connect.CodeNotFound {
		t.Errorf("a non-member = %v, want NOT_FOUND", code)
	}
	wantValidation(t, call(alice, encResetReq(plain, 1, welcomeBob(alice))), "mls")
	wantValidation(t, call(alice, encResetReq(gid, 0, welcomeBob(alice))), "expected_generation")
	wantValidation(t, call(alice, encResetReq(gid, 1, nil)), "mls")
	// A generation already left behind, or not reached: where the group is.
	ae := wantReason(t, call(alice, encResetReq(gid, 2, welcomeBob(alice))), connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	if ae != nil && (ae.Metadata["generation"] != "1" || ae.Metadata["epoch"] != "1") {
		t.Errorf("stale metadata = %v, want (1, 1)", ae.Metadata)
	}
	// The commit: a fresh MLS group at epoch 0.
	wantValidation(t, call(alice, encResetReq(gid, 1, resetChange(alice, testGroupMLSID, devOf(bob, 1)))), "commit")
	late := welcomeBob(alice)
	late.Commit = mlsWire("gen-2", 1, mlsContentCommit, "x")
	wantValidation(t, call(alice, encResetReq(gid, 1, late)), "commit")
	// The welcome: someone else's device, members' only, and a device of the caller's own as the sender.
	wantValidation(t, call(alice, encResetReq(gid, 1, resetChange(alice, "gen-2"))), "welcome_device_ids")
	wantValidation(t, call(alice, encResetReq(gid, 1, resetChange(alice, "gen-2", devOf(alice, 2)))), "welcome_device_ids")
	wantValidation(t, call(alice, encResetReq(gid, 1, resetChange(alice, "gen-2", devOf(bob, 1), devOf(gDan, 1)))), "welcome_device_ids")
	foreign := welcomeBob(alice)
	foreign.SenderDeviceId = devOf(bob, 1)
	wantValidation(t, call(alice, encResetReq(gid, 1, foreign)), "sender_device_id")

	if g := r.groups.groups[gid]; r.groups.writes != writes || g.MlsGen != before.MlsGen || g.MlsEpoch != before.MlsEpoch {
		t.Errorf("a refused reset changed the group: %+v", g)
	}
}

// Who was an admin at the pre-read and is not one inside the transaction is refused.
func TestResetGroupEncryption_AdminIsCheckedInTheTransaction(t *testing.T) {
	g := GroupDoc{Enc: groupEncMLS, MlsGen: 1, MlsEpoch: 3, Members: []string{alice, bob}, Admins: []string{bob}}
	r := newGroupRig(t, resetSpecs(flags.On)...)
	gid := r.createEnc(t, bob).GetId()
	r.svc.d.Groups = &demotingGroups{fakeGroups: r.groups, gid: gid, admins: g.Admins}
	_, err := r.svc.ResetGroupEncryption(verifiedCtx(), alice, encResetReq(gid, 1, resetChange(alice, "gen-2", devOf(bob, 1))))
	_ = wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
	if r.groups.groups[gid].MlsGen != 1 {
		t.Error("the group was reset by someone who is no longer an admin")
	}
}

// demotingGroups replaces the admins between the pre-read and the transaction.
type demotingGroups struct {
	*fakeGroups
	gid    string
	admins []string
}

func (f *demotingGroups) UpdateGroupMLS(ctx context.Context, gid string, w *groupMlsWrite, fn GroupChange) (GroupDoc, bool, error) {
	g := f.groups[f.gid]
	g.Admins = f.admins
	f.groups[f.gid] = g
	return f.fakeGroups.UpdateGroupMLS(ctx, gid, w, fn)
}

// The flag: off (the default) and not for this caller refuse before any read or write; the rest of the group works.
func TestResetGroupEncryption_Flag(t *testing.T) {
	for name, specs := range map[string][]flags.Spec{"off": resetSpecs(flags.Off), "another user's": resetSpecs(flags.Allowlist, bob),
		"unknown to the server": {{Name: FlagName, Mode: flags.On}, {Name: GroupsFlagName, Mode: flags.On}, {Name: keys.FlagName, Mode: flags.On}}} {
		r := newGroupRig(t, specs...)
		gid := r.createEnc(t, bob).GetId()
		_, err := r.svc.ResetGroupEncryption(verifiedCtx(), alice, encResetReq(gid, 1, resetChange(alice, "gen-2", devOf(bob, 1))))
		ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
		if ae != nil && ae.Metadata["feature"] != GroupsResetFlagName {
			t.Errorf("%s: feature = %q, want %q", name, ae.Metadata["feature"], GroupsResetFlagName)
		}
		if _, err := r.svc.RejoinGroup(verifiedCtx(), bob, rejoinReq(gid, devOf(bob, 1))); err != nil {
			t.Errorf("%s: a rejoin must work without the flag: %v", name, err)
		}
	}
}

// A device that cannot apply a commit names it: the log says whose device sent it. Repeated and state-lost rejoins too.
func TestRejoinGroup_BadCommitReport(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob, gCarol).GetId()
	if _, err := r.svc.CommitGroup(verifiedCtx(), gCarol, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: mlsChange(gCarol, 1)}); err != nil {
		t.Fatal(err)
	}
	logs := recordLogs(r)
	report := func(gen, epoch uint64) error {
		req := rejoinReq(gid, devOf(bob, 1))
		req.BadCommitGeneration, req.BadCommitEpoch = gen, epoch
		_, err := r.svc.RejoinGroup(verifiedCtx(), bob, req)
		return err
	}
	for _, p := range [][2]uint64{{1, 2}, {2, 0}, {0, 1}, {1, 1 << 63}} {
		wantValidation(t, report(p[0], p[1]), "bad_commit_epoch")
	}
	if g := r.groups.groups[gid]; len(g.Rejoin) != 0 {
		t.Fatalf("a refused report listed the device: %v", g.Rejoin)
	}
	if err := report(1, 1); err != nil {
		t.Fatal(err)
	}
	lines := logs(t, logGroupBadCommit)
	if len(lines) != 1 {
		t.Fatalf("bad commit lines = %d, want 1", len(lines))
	}
	wantFields(t, lines[0], map[string]any{"level": "WARN", "generation": 1.0, "epoch": 1.0, "commit_found": true,
		"group_hash": logger.HashConversation(gid), "uid_hash": logger.HashUID(bob), "device_hash": logger.HashDevice(devOf(bob, 1)),
		"sender_uid_hash": logger.HashUID(gCarol), "sender_device_hash": logger.HashDevice(devOf(gCarol, 1))})
	rejoins := logs(t, logGroupRejoin)
	if len(rejoins) != 1 {
		t.Fatalf("rejoin lines = %d, want 1", len(rejoins))
	}
	wantFields(t, rejoins[0], map[string]any{"reason": "bad_commit", "generation": 1.0, "epoch": 2.0, "device_hash": logger.HashDevice(devOf(bob, 1))})

	// A device that lost its state names no commit; asking again without news logs nothing.
	for range 2 {
		if _, err := r.svc.RejoinGroup(verifiedCtx(), alice, rejoinReq(gid, devOf(alice, 2))); err != nil {
			t.Fatal(err)
		}
	}
	if rejoins = logs(t, logGroupRejoin); len(rejoins) != 2 || rejoins[1]["reason"] != "state_lost" {
		t.Errorf("rejoin lines = %v, want one more, state_lost", rejoins)
	}
}

func TestGroupCommitRefusal_LostRaceIsInfo(t *testing.T) {
	r := encGroupRig(t)
	gid := r.createEnc(t, bob).GetId()
	logs := recordLogs(r)
	_, err := r.svc.CommitGroup(verifiedCtx(), bob, &messagingv1.CommitGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, MlsGeneration: 1, MlsEpoch: 7, Change: mlsChange(bob, 7)})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH)
	if lines := logs(t, logGroupCommitRefused); len(lines) != 1 || lines[0]["level"] != "INFO" || lines[0]["reason"] != "stale_epoch" {
		t.Errorf("lines = %v, want one INFO stale_epoch", lines)
	}
	if groupCommitRefusal(errors.New("firestore is down")) != "" {
		t.Error("a storage failure was logged as a refused commit")
	}
}
