//go:build integration

package messaging

// Group chats on the emulator: the transactions, the list queries, the since order, the eraser's groups phase and the
// export section.

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

func groupIT(t *testing.T) (*itEnv, *service) {
	t.Helper()
	e := newIT(t, func(e *itEnv) {
		e.reg = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On}, flags.Spec{Name: keys.FlagName, Mode: flags.On})
		e.addUser(gCarol, "carol", false)
	})
	e.devices.mu.Lock()
	for _, u := range []string{alice, bob, gCarol} {
		e.devices.active[u] = []string{devOf(u, 1), devOf(u, 2)}
	}
	e.devices.mu.Unlock()
	svc := New(e.reg, Deps{
		Repo: e.repo, Groups: e.repo, Social: e.social, Profiles: e.profs, Events: e.events, AllowAnonymous: true, Devices: e.devices,
		CursorKey: testCursorKey, Now: e.now, Suggestions: SuggestionDeps{Follows: &fakeFollows{back: map[string]bool{}}},
	}).(*service)
	return e, svc
}

func TestGroupExportEqualTimestampsAndProjection(t *testing.T) {
	e, _ := groupIT(t)
	ctx := t.Context()
	const gid = "export-pages"
	now := e.now()
	for start := 0; start < lifecyclePage+2; start += 250 {
		batch := store.NewFirestoreBatch(e.fs)
		for i := start; i < min(start+250, lifecyclePage+2); i++ {
			uid := alice
			if i == lifecyclePage+1 {
				uid = bob
			}
			id := fmt.Sprintf("%05d", i)
			batch.Set(e.repo.groupMsgRef(gid, id), GroupMsgDoc{
				CreatedAt: now, SenderID: uid, Text: id, Event: groupEvText,
				Ciphertext: []byte("fixture"), Commitment: []byte("fixture"), Targets: []string{bob},
			})
		}
		if err := batch.Commit(ctx); err != nil {
			t.Fatal(err)
		}
	}
	first, err := e.repo.ExportGroupMessages(ctx, alice, gid, nil)
	if err != nil || len(first) != lifecyclePage {
		t.Fatalf("first page: %d, %v", len(first), err)
	}
	second, err := e.repo.ExportGroupMessages(ctx, alice, gid, &first[len(first)-1])
	if err != nil || len(second) != 1 {
		t.Fatalf("second page: %d, %v", len(second), err)
	}
	for i, msg := range append(first, second...) {
		if msg.ID != fmt.Sprintf("%05d", lifecyclePage-i) || msg.Text != msg.ID {
			t.Fatalf("wrong row at %d", i)
		}
		if msg.SenderID != "" || len(msg.Ciphertext)+len(msg.Commitment)+len(msg.Targets) != 0 {
			t.Fatal("export retrieved fields outside its projection")
		}
	}
}

func TestGroups_Firestore(t *testing.T) {
	e, svc := groupIT(t)
	ctx := verifiedCtx()
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Trip", MemberIds: []string{bob}})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	gid := created.GetGroup().GetId()
	if replay, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Trip", MemberIds: []string{bob}}); err != nil || replay.GetGroup().GetId() != gid {
		t.Fatalf("replay = %v, %v", replay, err)
	}

	var sent []string
	for i, who := range []string{alice, bob, alice} {
		e.tick(time.Second)
		resp, err := svc.SendGroupMessage(ctx, who, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(10 + i), GroupId: gid, Text: "m" + string(rune('0'+i))})
		if err != nil {
			t.Fatalf("send %d: %v", i, err)
		}
		sent = append(sent, resp.GetMessage().GetId())
	}
	g, _, err := e.repo.GetGroup(context.Background(), gid)
	if err != nil || g.Unread[bob] != 2 || g.Unread[alice] != 1 || g.Last.Snippet != "m2" {
		t.Fatalf("group = %+v, %v; want bob 2 unread, alice 1, preview m2", g, err)
	}

	// Pages newest first, two at a time, then the created line.
	page, err := svc.ListGroupMessages(context.Background(), bob, &messagingv1.ListGroupMessagesRequest{GroupId: gid, PageSize: 2})
	if err != nil || len(page.GetMessages()) != 2 || page.GetMessages()[0].GetText() != "m2" || page.GetNextPageToken() == "" || page.GetGroup() == nil {
		t.Fatalf("page 1 = %+v, %v", page, err)
	}
	next, err := svc.ListGroupMessages(context.Background(), bob, &messagingv1.ListGroupMessagesRequest{GroupId: gid, PageSize: 2, PageToken: page.GetNextPageToken()})
	if err != nil || len(next.GetMessages()) != 2 || next.GetMessages()[0].GetText() != "m0" || next.GetMessages()[1].GetEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_CREATED {
		t.Fatalf("page 2 = %+v, %v", next.GetMessages(), err)
	}

	// Carol joins later and sees only what follows; an edit shows up in a since poll.
	e.tick(time.Second)
	if _, err := svc.AddGroupMembers(ctx, alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: skey(20), GroupId: gid, MemberIds: []string{gCarol}}); err != nil {
		t.Fatalf("AddGroupMembers: %v", err)
	}
	e.tick(time.Second)
	carolFirst, err := svc.ListGroupMessages(context.Background(), gCarol, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatalf("carol's first page: %v", err)
	}
	for _, m := range carolFirst.GetMessages() {
		if m.GetEvent() == messagingv1.GroupEventKind_GROUP_EVENT_KIND_TEXT {
			t.Errorf("carol sees %q from before she joined", m.GetText())
		}
	}
	e.tick(time.Second)
	if _, err := svc.EditGroupMessage(ctx, alice, &messagingv1.EditGroupMessageRequest{IdempotencyKey: skey(21), GroupId: gid, MessageId: sent[2], Text: "m2 edited"}); err != nil {
		t.Fatalf("edit: %v", err)
	}
	e.tick(5 * time.Second)
	since, err := svc.ListGroupMessages(context.Background(), bob, &messagingv1.ListGroupMessagesRequest{GroupId: gid, SinceToken: page.GetSinceToken()})
	if err != nil {
		t.Fatalf("since: %v", err)
	}
	var sawEdit, sawAdd bool
	for _, m := range since.GetMessages() {
		sawEdit = sawEdit || m.GetText() == "m2 edited"
		sawAdd = sawAdd || m.GetEvent() == messagingv1.GroupEventKind_GROUP_EVENT_KIND_MEMBERS_ADDED
	}
	if !sawEdit || !sawAdd {
		t.Errorf("since = %+v, want the edit and the added line", since.GetMessages())
	}

	// ListGroups for each member, newest activity first.
	other, err := svc.CreateGroup(ctx, bob, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(30), Name: "Other", MemberIds: []string{alice}})
	if err != nil {
		t.Fatalf("second group: %v", err)
	}
	list, err := svc.ListGroups(context.Background(), alice, &messagingv1.ListGroupsRequest{PageSize: 1})
	if err != nil || len(list.GetGroups()) != 1 || list.GetGroups()[0].GetId() != other.GetGroup().GetId() || list.GetNextPageToken() == "" {
		t.Fatalf("ListGroups page 1 = %+v, %v", list, err)
	}
	more, err := svc.ListGroups(context.Background(), alice, &messagingv1.ListGroupsRequest{PageSize: 1, PageToken: list.GetNextPageToken()})
	if err != nil || len(more.GetGroups()) != 1 || more.GetGroups()[0].GetId() != gid {
		t.Fatalf("ListGroups page 2 = %+v, %v", more, err)
	}

	// Export: alice's own messages in both groups (she wrote none in the second).
	var buf bytes.Buffer
	if err := NewExporter(e.repo, e.profs, e.social).ExportUser(context.Background(), alice, &buf); err != nil {
		t.Fatalf("export: %v", err)
	}
	var out struct {
		Groups []struct {
			Name     string `json:"name"`
			Messages []struct {
				Text *string `json:"text"`
			} `json:"messages"`
		} `json:"groups"`
	}
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil {
		t.Fatalf("export JSON: %v\n%s", err, buf.String())
	}
	texts := map[string]int{}
	for _, g := range out.Groups {
		texts[g.Name] = len(g.Messages)
	}
	if texts["Trip"] != 2 || texts["Other"] != 0 || bytes.Contains(buf.Bytes(), []byte(bob)) {
		t.Errorf("export groups = %+v (raw %s), want Trip with alice's 2 messages, Other with none, no uid", texts, buf.String())
	}
}

func TestGroups_EraserFirestore(t *testing.T) {
	e, svc := groupIT(t)
	ctx := verifiedCtx()
	g, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Trip", MemberIds: []string{bob}})
	if err != nil {
		t.Fatal(err)
	}
	gid := g.GetGroup().GetId()
	solo, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(2), Name: "Solo", MemberIds: []string{bob}})
	if err != nil {
		t.Fatal(err)
	}
	soloID := solo.GetGroup().GetId()
	if _, err := svc.RemoveGroupMember(ctx, alice, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: skey(3), GroupId: soloID, UserId: bob}); err != nil {
		t.Fatal(err)
	}
	e.tick(time.Second)
	secret, err := svc.SendGroupMessage(ctx, alice, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(4), GroupId: gid, Text: "secret"})
	if err != nil {
		t.Fatal(err)
	}
	// bob's device has synced up to here.
	synced, err := svc.ListGroupMessages(context.Background(), bob, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	e.tick(time.Minute)
	e.repo.now = e.now // the eraser stamps updatedAt with the repo's clock; the since token was cut with the test's

	er := NewEraser(e.repo, nil, nil)
	var cp []byte
	for i := 0; ; i++ {
		next, done, err := er.PurgeUser(context.Background(), alice, cp)
		if err != nil {
			t.Fatalf("PurgeUser: %v", err)
		}
		if done {
			break
		}
		if i > 50 {
			t.Fatal("the eraser did not finish")
		}
		cp = next
	}
	if _, found, _ := e.repo.GetGroup(context.Background(), soloID); found {
		t.Error("the group alice was alone in is still stored")
	}
	kept, found, err := e.repo.GetGroup(context.Background(), gid)
	if err != nil || !found || kept.isMember(alice) || kept.CreatedBy != DeletedUID || len(kept.Admins) != 1 || kept.Admins[0] != bob {
		t.Fatalf("group = %+v, %v, %v; want alice gone, bob admin, creator DeletedUID", kept, found, err)
	}
	// Audit M1: the tombstone reaches a device that syncs by since token.
	since, err := svc.ListGroupMessages(context.Background(), bob, &messagingv1.ListGroupMessagesRequest{GroupId: gid, SinceToken: synced.GetSinceToken()})
	if err != nil {
		t.Fatal(err)
	}
	var tombstoned bool
	for _, m := range since.GetMessages() {
		if m.GetId() == secret.GetMessage().GetId() {
			tombstoned = m.GetText() == "" && m.GetSenderId() == ""
		}
	}
	if !tombstoned {
		t.Fatalf("since = %+v, want alice's message with its text and sender gone", since.GetMessages())
	}
	rows, err := e.repo.ListGroupMessages(context.Background(), gid, GroupMsgQuery{Limit: 50})
	if err != nil {
		t.Fatal(err)
	}
	for _, r := range rows {
		if r.SenderID == alice || r.Text == "secret" {
			t.Errorf("message %+v still names alice or holds her text", r.GroupMsgDoc)
		}
		for _, tg := range r.Targets {
			if tg == alice {
				t.Errorf("line %+v still targets alice", r.GroupMsgDoc)
			}
		}
	}
}

// TestEncryptedGroups_Firestore runs the encrypted group lifecycle on the emulator: create with an MLS init (commit and
// welcomes stored), welcome list and ack, add with a commit, a leave that blocks sends until a member's commit removes
// the leaver's device, a replayed commit, catch-up, the 30-day ciphertext sweep, and the eraser (pending devices and the
// user's own welcome pointers).
func TestEncryptedGroups_Firestore(t *testing.T) {
	e, svc := groupIT(t)
	ctx := verifiedCtx()
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Secret", MemberIds: []string{bob},
		MlsInit: mlsChange(alice, 0, devOf(bob, 1), devOf(alice, 2))})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	gid := created.GetGroup().GetId()
	if created.GetGroup().GetMlsEpoch() != 1 {
		t.Fatalf("group = %+v, want epoch 1", created.GetGroup())
	}
	if got := e.docsIn("groups/" + gid + "/groupCommits"); len(got) != 1 {
		t.Fatalf("commits = %d, want the init commit", len(got))
	}
	wel, err := svc.ListGroupWelcomes(context.Background(), bob, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(bob, 1)})
	if err != nil || len(wel.GetWelcomes()) != 1 || string(wel.GetWelcomes()[0].GetWelcome()) != "welcome" {
		t.Fatalf("bob's welcomes = %+v, %v", wel, err)
	}
	if _, err := svc.AckGroupWelcomes(ctx, bob, &messagingv1.AckGroupWelcomesRequest{IdempotencyKey: skey(2), DeviceId: devOf(bob, 1), Ids: []string{wel.GetWelcomes()[0].GetId()}}); err != nil {
		t.Fatalf("ack: %v", err)
	}
	if again, _ := svc.ListGroupWelcomes(context.Background(), bob, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(bob, 1)}); len(again.GetWelcomes()) != 0 {
		t.Fatalf("welcomes after ack = %d", len(again.GetWelcomes()))
	}

	e.tick(time.Second)
	if _, err := svc.AddGroupMembers(ctx, alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: skey(3), GroupId: gid, MemberIds: []string{gCarol},
		Mls: mlsChange(alice, 1, devOf(gCarol, 1)), MlsGeneration: 1, MlsEpoch: 1}); err != nil {
		t.Fatalf("add: %v", err)
	}
	e.tick(time.Second)
	if _, err := svc.RemoveGroupMember(ctx, gCarol, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: skey(4), GroupId: gid, UserId: gCarol}); err != nil {
		t.Fatalf("leave: %v", err)
	}
	if _, err := svc.SendGroupMessage(ctx, bob, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(5), GroupId: gid, Ciphertext: []byte("ct"), ReportCommitment: itCommitment, MlsGeneration: 1, MlsEpoch: 2}); err == nil {
		t.Fatal("a send with carol's device still in the tree went through")
	}
	commit := &messagingv1.CommitGroupRequest{IdempotencyKey: skey(6), GroupId: gid, MlsGeneration: 1, MlsEpoch: 2, Change: mlsChange(bob, 2), RemovedDeviceIds: []string{devOf(gCarol, 1)}}
	if _, err := svc.CommitGroup(ctx, bob, commit); err != nil {
		t.Fatalf("commit: %v", err)
	}
	if replay, err := svc.CommitGroup(ctx, bob, commit); err != nil || replay.GetMlsEpoch() != 3 {
		t.Fatalf("replay = %+v, %v", replay, err)
	}
	e.tick(time.Second)
	sent, err := svc.SendGroupMessage(ctx, bob, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(7), GroupId: gid, Ciphertext: []byte("ct"), ReportCommitment: itCommitment, MlsGeneration: 1, MlsEpoch: 3})
	if err != nil {
		t.Fatalf("send: %v", err)
	}
	cs, err := svc.ListGroupCommits(context.Background(), alice, &messagingv1.ListGroupCommitsRequest{GroupId: gid, AfterGeneration: 1, AfterEpoch: 0})
	if err != nil || len(cs.GetCommits()) != 2 || cs.GetHasMore() || cs.GetCommits()[0].GetMlsEpoch() != 1 {
		t.Fatalf("commits after (1,0) = %+v, %v; want the add and the removal", cs, err)
	}

	// 31 days on, the retention sweep deletes the ciphertext; the record stays.
	res, err := e.repo.SweepGroupCiphertext(context.Background(), e.now().Add(31*24*time.Hour), 50)
	if err != nil || res.Swept != 1 {
		t.Fatalf("sweep = %+v, %v; want 1 swept", res, err)
	}
	page, err := svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	for _, m := range page.GetMessages() {
		if m.GetId() == sent.GetMessage().GetId() && (!m.GetCiphertextRemoved() || len(m.GetCiphertext()) != 0) {
			t.Errorf("swept message = %+v, want ciphertext_removed and no ciphertext", m)
		}
	}

	// Bob's account is erased: his devices wait for a removal commit, and his own welcome pointers go.
	e.tick(time.Second)
	if _, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(8), Name: "Two", MemberIds: []string{bob}, MlsInit: mlsChange(alice, 0, devOf(bob, 1))}); err != nil {
		t.Fatal(err)
	}
	// Bob's backup and an offer between his devices go too, their files first.
	for n, d := range []ArchiveDoc{{Sender: devOf(bob, 1), Files: 2, Backup: true}, {Sender: devOf(bob, 1), Target: devOf(bob, 2), Files: 1}} {
		d.CreatedAt, d.ExpireAt = time.Now(), time.Now().Add(time.Hour)
		if err := e.repo.PutArchive(ctx, bob, archiveID(n), d); err != nil {
			t.Fatal(err)
		}
	}
	if err := e.repo.SetGroupMark(context.Background(), bob, gid, GroupMark{Read: 1, JoinedAt: e.now()}); err != nil {
		t.Fatal(err)
	}
	files := &fakeChatMedia{}
	er := NewEraser(e.repo, files, nil)
	var cp []byte
	for i := 0; ; i++ {
		next, done, err := er.PurgeUser(context.Background(), bob, cp)
		if err != nil {
			t.Fatalf("PurgeUser: %v", err)
		}
		if done {
			break
		}
		if i > 50 {
			t.Fatal("the eraser did not finish")
		}
		cp = next
	}
	g, _, err := e.repo.GetGroup(context.Background(), gid)
	if err != nil || g.isMember(bob) || len(g.PendingDevices) != 1 || g.PendingDevices[0] != devOf(bob, 1) || len(g.Devices[bob]) != 0 {
		t.Fatalf("group after bob's erasure = %+v, %v; want bob's device pending", g, err)
	}
	if left := e.docsIn("users/" + bob + "/messageArchives"); len(left) != 0 || len(files.deleted) != 3 {
		t.Fatalf("message archives left: %v, files deleted: %v", left, files.deleted)
	}
	if left := e.docsIn("users/" + bob + "/groupWelcomes"); len(left) != 0 {
		t.Errorf("bob's group welcomes left: %d", len(left))
	}
	if left := e.docsIn("users/" + bob + "/groupReads"); len(left) != 0 {
		t.Errorf("bob's group read marks left: %d", len(left))
	}
}

// GROUP_READ_POSITIONS on Firestore: marks of two groups live in one document, survive each other, and match the stored
// join time; a read leaves the group document untouched.
func TestGroupReadPositions_Integration(t *testing.T) {
	e, svc := groupIT(t)
	svc.d.GroupReadPositions = true
	ctx := verifiedCtx()
	var gids []string
	for range 2 {
		g, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "G", MemberIds: []string{bob}})
		if err != nil {
			t.Fatal(err)
		}
		gids = append(gids, g.GetGroup().GetId())
	}
	unread := func(gid string) int64 {
		t.Helper()
		g, err := svc.GetGroup(ctx, bob, &messagingv1.GetGroupRequest{GroupId: gid})
		if err != nil {
			t.Fatal(err)
		}
		return g.GetGroup().GetUnreadCount()
	}
	for _, gid := range gids {
		for range 2 {
			if _, err := svc.SendGroupMessage(ctx, alice, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: "hi"}); err != nil {
				t.Fatal(err)
			}
		}
		before, err := e.repo.groupRef(gid).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if n := unread(gid); n != 2 {
			t.Fatalf("unread = %d, want 2", n)
		}
		if _, err := svc.MarkGroupRead(ctx, bob, &messagingv1.MarkGroupReadRequest{GroupId: gid}); err != nil {
			t.Fatal(err)
		}
		if after, err := e.repo.groupRef(gid).Get(ctx); err != nil || !after.UpdateTime.Equal(before.UpdateTime) {
			t.Fatalf("a read wrote the group document (%v)", err)
		}
	}
	if a, b := unread(gids[0]), unread(gids[1]); a != 0 || b != 0 {
		t.Fatalf("unread = %d and %d after reading both, want 0", a, b)
	}
	if docs := e.docsIn("users/" + bob + "/groupReads"); len(docs) != 1 {
		t.Fatalf("%d read documents, want 1", len(docs))
	}
	if _, err := svc.RemoveGroupMember(ctx, bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gids[0], UserId: bob}); err != nil {
		t.Fatal(err)
	}
	if marks, err := e.repo.GroupMarks(ctx, bob); err != nil || len(marks) != 1 || marks[gids[1]].Read != 2 {
		t.Fatalf("marks after leaving the first = %v, %v; want only the second", marks, err)
	}
	if err := e.repo.ForgetGroupMark(ctx, "nobody", gids[0]); err != nil {
		t.Fatalf("forgetting without a document: %v", err)
	}
	if docs := e.docsIn("users/nobody/groupReads"); len(docs) != 0 {
		t.Fatal("forgetting created a document")
	}
}

// The plan of a group is stored with it, read by its members and taken off again.
func TestGroupPlan_Firestore(t *testing.T) {
	e, svc := groupIT(t)
	svc.flags = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On}, flags.Spec{Name: beaconsFlagName, Mode: flags.On})
	svc.d.Plans = &fakeLivePlans{in: map[string]bool{alice + "|" + gPlan: true}}
	ctx := verifiedCtx()
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Doubles", MemberIds: []string{bob}, BeaconId: gPlan})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	gid := created.GetGroup().GetId()
	list, err := svc.ListGroups(context.Background(), bob, &messagingv1.ListGroupsRequest{})
	if err != nil || len(list.GetGroups()) != 1 || list.GetGroups()[0].GetBeaconId() != gPlan || len(list.GetGroups()[0].GetFaces()) != 1 {
		t.Fatalf("bob's list = %+v, %v", list.GetGroups(), err)
	}
	e.tick(time.Second)
	if _, err := svc.UpdateGroupSettings(ctx, bob, planReq(gid, "")); err != nil {
		t.Fatalf("take off: %v", err)
	}
	g, _, err := e.repo.GetGroup(context.Background(), gid)
	if err != nil || g.BeaconID != "" || g.Last.Event != groupEvPlan {
		t.Errorf("stored = %q %q, %v", g.BeaconID, g.Last.Event, err)
	}
}

// eraseAccount runs the messaging step of uid's account deletion to its end.
func eraseAccount(t *testing.T, e *itEnv, uid string) {
	t.Helper()
	er := NewEraser(e.repo, nil, nil)
	var cp []byte
	for range 60 {
		next, done, err := er.PurgeUser(context.Background(), uid, cp)
		if err != nil {
			t.Fatalf("PurgeUser: %v", err)
		}
		if done {
			return
		}
		cp = next
	}
	t.Fatal("the eraser did not finish")
}

// Someone who left a group, or was removed from it, is no longer one of its members, but their messages stay. Deleting their
// account must reach those too: the text, their id as sender, creator and target, and the group's preview.
func TestGroups_EraserReachesGroupsTheyLeft(t *testing.T) {
	for _, removed := range []bool{false, true} {
		t.Run(fmt.Sprintf("removed=%v", removed), func(t *testing.T) {
			e, svc := groupIT(t)
			ctx := verifiedCtx()
			g, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Trip", MemberIds: []string{bob, gCarol}})
			if err != nil {
				t.Fatal(err)
			}
			gid := g.GetGroup().GetId()
			if _, err := svc.SetGroupAdmin(ctx, alice, &messagingv1.SetGroupAdminRequest{IdempotencyKey: skey(2), GroupId: gid, UserId: bob, Admin: true}); err != nil {
				t.Fatal(err)
			}
			e.tick(time.Second)
			if _, err := svc.SendGroupMessage(ctx, alice, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(3), GroupId: gid, Text: "secret"}); err != nil {
				t.Fatal(err)
			}
			e.tick(time.Second)
			by := alice
			if removed {
				by = bob
			}
			if _, err := svc.RemoveGroupMember(ctx, by, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: skey(4), GroupId: gid, UserId: alice}); err != nil {
				t.Fatal(err)
			}

			eraseAccount(t, e, alice)

			lines, groups := e.docsIn("groups/"+gid+"/groupMessages"), e.docsIn("groups")
			if len(lines) < 4 || len(groups) != 1 {
				t.Fatalf("%d lines in %d groups left; the others keep their group", len(lines), len(groups))
			}
			for _, docs := range []map[string]map[string]any{lines, groups} {
				for id, d := range docs {
					if raw := fmt.Sprint(d); strings.Contains(raw, alice) || strings.Contains(raw, "secret") {
						t.Errorf("%s still holds the deleted account: %s", id, raw)
					}
				}
			}
			if left := e.docsIn("users/" + alice + "/groupReads"); len(left) != 0 {
				t.Errorf("%d group marks left under the deleted account", len(left))
			}
		})
	}
}

// The server never had the words of an encrypted group message: the export says so instead of showing an empty text.
func TestGroupExport_EncryptedMessagesSaySo(t *testing.T) {
	e, _ := groupIT(t)
	ctx := t.Context()
	const gid = "export-encrypted"
	if _, err := e.fs.Collection("groups").Doc(gid).Set(ctx, GroupDoc{Name: "Secret", Members: []string{alice, bob}, Enc: groupEncMLS,
		JoinedAt: map[string]time.Time{alice: e.now()}}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.repo.groupMsgRef(gid, "m1").Set(ctx, GroupMsgDoc{SenderID: alice, Event: groupEvText, CreatedAt: e.now(), UpdatedAt: e.now(),
		Ciphertext: []byte("x"), MlsGen: 1, MlsEpoch: 1}); err != nil {
		t.Fatal(err)
	}
	var buf bytes.Buffer
	if err := NewExporter(e.repo, e.profs, e.social).ExportUser(ctx, alice, &buf); err != nil {
		t.Fatal(err)
	}
	var out struct {
		Note   string `json:"note"`
		Groups []struct {
			Messages []map[string]any `json:"messages"`
		} `json:"groups"`
	}
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil {
		t.Fatalf("%v in %s", err, buf.String())
	}
	if len(out.Groups) != 1 || len(out.Groups[0].Messages) != 1 {
		t.Fatalf("export = %s", buf.String())
	}
	m := out.Groups[0].Messages[0]
	if _, hasText := m["text"]; hasText || m["encrypted"] != true || out.Note != exportNote {
		t.Fatalf("message = %v note = %q, want encrypted, no text, and the note", m, out.Note)
	}
}
