package messaging

import (
	"context"
	"fmt"
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

const (
	gCarol = "uid-carol"
	gDan   = "uid-dan"
)

type groupRig struct {
	svc     *service
	devices *fakeDevices
	groups  *fakeGroups
	social  *fakeSocial
	profs   *fakeProfiles
	events  *recEvents
	now     time.Time
}

// newGroupRig: messaging and groups on for everyone (specs replace that), alice, bob, carol and dan ACTIVE, no blocks.
func newGroupRig(t *testing.T, specs ...flags.Spec) *groupRig {
	t.Helper()
	if len(specs) == 0 {
		specs = []flags.Spec{{Name: FlagName, Mode: flags.On}, {Name: GroupsFlagName, Mode: flags.On}}
	}
	r := &groupRig{
		groups: newFakeGroups(), social: &fakeSocial{snaps: map[string]graph.Snapshot{}},
		profs: &fakeProfiles{profiles: map[string]identity.Profile{}}, events: &recEvents{}, devices: &fakeDevices{active: map[string][]string{}},
		now: time.Date(2026, 12, 10, 12, 0, 0, 0, time.UTC),
	}
	for _, u := range []string{alice, bob, gCarol, gDan} {
		r.profs.profiles[u] = activeProfile(u, u, r.now.Add(-90*24*time.Hour))
		r.devices.active[u] = []string{devOf(u, 1), devOf(u, 2)}
	}
	r.svc = New(flags.NewRegistry(specs...), Deps{
		Repo: &fakeRepo{convs: map[string]ConvDoc{}}, Groups: r.groups, Social: r.social, Profiles: r.profs, Events: r.events, Devices: r.devices,
		CursorKey: testCursorKey, AllowAnonymous: true, Now: func() time.Time { return r.now },
		Suggestions: SuggestionDeps{Follows: &fakeFollows{back: map[string]bool{}}},
	}).(*service)
	return r
}

var groupKeyN int

func groupKey() string {
	groupKeyN++
	return fmt.Sprintf("group-key-%08d", groupKeyN)
}

// create makes a group of alice (admin) and members.
func (r *groupRig) create(t *testing.T, members ...string) *messagingv1.Group {
	t.Helper()
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Trip", MemberIds: members})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	return resp.GetGroup()
}

func (r *groupRig) send(t *testing.T, uid, gid, text string) *messagingv1.GroupMessage {
	t.Helper()
	resp, err := r.svc.SendGroupMessage(verifiedCtx(), uid, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: text})
	if err != nil {
		t.Fatalf("SendGroupMessage(%s): %v", uid, err)
	}
	return resp.GetMessage()
}

func (r *groupRig) texts(t *testing.T, uid, gid string) []string {
	t.Helper()
	resp, err := r.svc.ListGroupMessages(context.Background(), uid, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatalf("ListGroupMessages(%s): %v", uid, err)
	}
	var out []string
	for _, m := range resp.GetMessages() {
		if m.GetEvent() == messagingv1.GroupEventKind_GROUP_EVENT_KIND_TEXT {
			out = append(out, m.GetText())
		}
	}
	return out
}

func TestGroups_FlagsGateEveryRPC(t *testing.T) {
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.Off})
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "x", MemberIds: []string{bob}})
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
	if ae.Metadata["feature"] != GroupsFlagName {
		t.Errorf("feature = %q, want %q", ae.Metadata["feature"], GroupsFlagName)
	}
	_, err = r.svc.ListGroups(context.Background(), alice, &messagingv1.ListGroupsRequest{})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)

	r = newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.Off}, flags.Spec{Name: GroupsFlagName, Mode: flags.On})
	_, err = r.svc.ListGroups(context.Background(), alice, &messagingv1.ListGroupsRequest{})
	ae = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
	if ae.Metadata["feature"] != FlagName {
		t.Errorf("feature = %q, want messaging first", ae.Metadata["feature"])
	}
}

func TestCreateGroup_ValidatesBeforeAnyRead(t *testing.T) {
	r := newGroupRig(t)
	many := make([]string, MaxGroupMembers)
	for i := range many {
		many[i] = fmt.Sprintf("uid-m%02d", i)
	}
	for _, tc := range []struct {
		name  string
		req   *messagingv1.CreateGroupRequest
		field string
	}{
		{"bad key", &messagingv1.CreateGroupRequest{IdempotencyKey: "x", Name: "n", MemberIds: []string{bob}}, "idempotency_key"},
		{"empty name", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "  ", MemberIds: []string{bob}}, "name"},
		{"long name", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: string(make([]rune, 0)) + fmt.Sprintf("%065d", 0), MemberIds: []string{bob}}, "name"},
		{"two lines", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "a\nb", MemberIds: []string{bob}}, "name"},
		{"only self", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: []string{alice}}, "member_ids"},
		{"bad uid", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: []string{"bad_uid"}}, "member_ids"},
		{"too many", &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: many}, "member_ids"},
	} {
		_, err := r.svc.CreateGroup(verifiedCtx(), alice, tc.req)
		ae := wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
		if ae.Metadata["field"] != tc.field {
			t.Errorf("%s: field = %q, want %q", tc.name, ae.Metadata["field"], tc.field)
		}
	}
	if r.groups.writes != 0 {
		t.Errorf("writes = %d, want none", r.groups.writes)
	}
}

func TestCreateGroup_CreatesWithCallerAsAdminAndReplays(t *testing.T) {
	r := newGroupRig(t)
	req := &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: " Trip ", MemberIds: []string{bob, gCarol, bob, alice}}
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, req)
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	g := resp.GetGroup()
	if g.GetId() != GroupID(alice, req.GetIdempotencyKey()) || g.GetName() != "Trip" || g.GetMemberCount() != 3 || !g.GetCallerIsAdmin() {
		t.Fatalf("group = %+v, want the derived id, the trimmed name, 3 members, caller admin", g)
	}
	if len(g.GetMembers()) != 3 || g.GetMembers()[0].GetUser().GetUserId() != alice || !g.GetMembers()[0].GetAdmin() || g.GetMembers()[1].GetAdmin() {
		t.Errorf("members = %+v, want alice (admin) first, then bob and carol", g.GetMembers())
	}
	if g.GetMembers()[1].GetUser().GetHandle() != bob {
		t.Errorf("member snapshot = %+v, want the live profile", g.GetMembers()[1].GetUser())
	}
	writes := r.groups.writes
	again, err := r.svc.CreateGroup(verifiedCtx(), alice, req)
	if err != nil || again.GetGroup().GetId() != g.GetId() || r.groups.writes != writes {
		t.Errorf("replay = %v, %v (writes +%d), want the same group and no write", again, err, r.groups.writes-writes)
	}
	lines := r.groups.msgs[g.GetId()]
	if len(lines) != 1 {
		t.Fatalf("lines = %+v, want the one created line", lines)
	}
	for _, l := range lines {
		if l.Event != groupEvCreated || l.SenderID != alice || l.EventText != "Trip" {
			t.Errorf("line = %+v, want created by alice", l)
		}
	}
}

func TestCreateGroup_RefusesPeopleTheCallerCannotMessage(t *testing.T) {
	r := newGroupRig(t)
	r.social.snaps[alice] = graph.Snapshot{BlockedBy: map[string]bool{gCarol: true}}
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: []string{bob, gCarol}})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE)

	r = newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{alice: {}}})
	_, err = r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: []string{bob}})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE)
	if r.groups.writes != 0 {
		t.Errorf("writes = %d, want none", r.groups.writes)
	}
}

// "Let people add you to groups" off: nobody can, whoever they follow, and the answer is the one any refusal gives.
func TestGroups_AddsTurnedOff(t *testing.T) {
	r := newGroupRig(t)
	g := r.create(t, bob)
	off := r.profs.profiles[gCarol]
	off.GroupAddsOff = true
	r.profs.profiles[gCarol] = off
	writes := r.groups.writes
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "n", MemberIds: []string{gCarol}})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE)
	_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: g.GetId(), MemberIds: []string{gCarol}})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE)
	if r.groups.writes != writes {
		t.Errorf("writes = %d, want none", r.groups.writes-writes)
	}
}

func TestGroups_NonMemberGetsOneNotFound(t *testing.T) {
	r := newGroupRig(t)
	g := r.create(t, bob)
	unknown := "0123456789abcdef0123456789abcdef"
	for _, gid := range []string{g.GetId(), unknown} {
		_, err := r.svc.GetGroup(context.Background(), gCarol, &messagingv1.GetGroupRequest{GroupId: gid})
		_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
		_, err = r.svc.SendGroupMessage(verifiedCtx(), gCarol, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: "hi"})
		_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
		_, err = r.svc.ListGroupMessages(context.Background(), gCarol, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
		_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
	}
	_, err := r.svc.GetGroup(context.Background(), alice, &messagingv1.GetGroupRequest{GroupId: "nope"})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

func TestSendGroupMessage_UnreadPushesAndReplay(t *testing.T) {
	r := newGroupRig(t)
	g := r.create(t, bob, gCarol)
	req := &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: g.GetId(), Text: "  hello all "}
	resp, err := r.svc.SendGroupMessage(verifiedCtx(), alice, req)
	if err != nil {
		t.Fatalf("SendGroupMessage: %v", err)
	}
	m := resp.GetMessage()
	if m.GetText() != "hello all" || !m.GetFromSelf() || m.GetSenderId() != alice || m.GetId() != GroupMessageID(alice, g.GetId(), req.GetIdempotencyKey()) {
		t.Fatalf("message = %+v", m)
	}
	stored := r.groups.groups[g.GetId()]
	if stored.Unread[bob] != 1 || stored.Unread[gCarol] != 1 || stored.Unread[alice] != 0 || stored.Last.Snippet != "hello all" {
		t.Errorf("group = %+v, want unread 1 for bob and carol, 0 for alice, the preview", stored)
	}
	// One event for the whole group (audit P1), naming bob and carol.
	if len(r.events.got) != 1 || !slices.Equal(slices.Sorted(slices.Values(r.events.got[0].RecipientUIDs)), []string{bob, gCarol}) {
		t.Errorf("pushes = %+v, want one event for bob and carol", r.events.got)
	}
	writes := r.groups.writes
	if _, err := r.svc.SendGroupMessage(verifiedCtx(), alice, req); err != nil || r.groups.writes != writes || len(r.events.got) != 1 {
		t.Errorf("replay: err %v, writes +%d, pushes %d; want no write and no push", err, r.groups.writes-writes, len(r.events.got))
	}

	list, err := r.svc.ListGroups(context.Background(), bob, &messagingv1.ListGroupsRequest{})
	if err != nil || len(list.GetGroups()) != 1 || list.GetGroups()[0].GetUnreadCount() != 1 || list.GetGroups()[0].GetLastSenderId() != alice || len(list.GetGroups()[0].GetMembers()) != 0 {
		t.Fatalf("ListGroups = %+v, %v; want one row, unread 1, last sender alice, no members", list, err)
	}
	if _, err := r.svc.MarkGroupRead(context.Background(), bob, &messagingv1.MarkGroupReadRequest{GroupId: g.GetId()}); err != nil {
		t.Fatalf("MarkGroupRead: %v", err)
	}
	if got := r.groups.groups[g.GetId()].Unread[bob]; got != 0 {
		t.Errorf("unread after mark = %d, want 0", got)
	}
}

func TestAddGroupMembers_AdminsOnlyCapAndHistory(t *testing.T) {
	r := newGroupRig(t)
	g := r.create(t, bob)
	r.send(t, alice, g.GetId(), "before carol")

	_, err := r.svc.AddGroupMembers(verifiedCtx(), bob, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: g.GetId(), MemberIds: []string{gCarol}})
	_ = wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)

	r.now = r.now.Add(time.Minute)
	resp, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: g.GetId(), MemberIds: []string{gCarol, bob}})
	if err != nil || resp.GetGroup().GetMemberCount() != 3 {
		t.Fatalf("AddGroupMembers = %+v, %v; want 3 members", resp, err)
	}
	r.now = r.now.Add(time.Minute)
	r.send(t, bob, g.GetId(), "after carol")
	if got := r.texts(t, gCarol, g.GetId()); len(got) != 1 || got[0] != "after carol" {
		t.Errorf("carol sees %v, want only the message after she joined", got)
	}
	if got := r.texts(t, alice, g.GetId()); len(got) != 2 {
		t.Errorf("alice sees %v, want both", got)
	}

	// Full: fill the stored group up to the cap and add one more.
	full := r.groups.groups[g.GetId()]
	for i := len(full.Members); i < MaxGroupMembers; i++ {
		full.Members = append(full.Members, fmt.Sprintf("uid-f%02d", i))
	}
	r.groups.groups[g.GetId()] = full
	_, err = r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: g.GetId(), MemberIds: []string{gDan}})
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED)
	if ae.Metadata["limit"] != limitGroupMembers {
		t.Errorf("limit = %q, want %q", ae.Metadata["limit"], limitGroupMembers)
	}
}

func TestRemoveGroupMember_LeaveRemovePromoteAndDelete(t *testing.T) {
	r := newGroupRig(t)
	g := r.create(t, bob, gCarol)
	gid := g.GetId()

	_, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: gCarol})
	_ = wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)

	resp, err := r.svc.RemoveGroupMember(verifiedCtx(), alice, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: gCarol})
	if err != nil || resp.GetGroup().GetMemberCount() != 2 {
		t.Fatalf("remove = %+v, %v", resp, err)
	}
	_, err = r.svc.GetGroup(context.Background(), gCarol, &messagingv1.GetGroupRequest{GroupId: gid})
	_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)

	// The only admin leaves: bob, the longest-standing member left, becomes admin.
	left, err := r.svc.RemoveGroupMember(verifiedCtx(), alice, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: alice})
	if err != nil || left.GetGroup() != nil {
		t.Fatalf("leave = %+v, %v; want no group", left, err)
	}
	stored := r.groups.groups[gid]
	if len(stored.Members) != 1 || len(stored.Admins) != 1 || stored.Admins[0] != bob || stored.Last.Event != groupEvAdminGranted {
		t.Errorf("after leave = %+v, want bob alone and admin, the promotion line last", stored)
	}
	// The last member leaves: the group and its messages are deleted.
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob}); err != nil {
		t.Fatalf("last leave: %v", err)
	}
	if _, ok := r.groups.groups[gid]; ok || len(r.groups.msgs[gid]) != 0 {
		t.Errorf("group still stored: %+v, %d messages", r.groups.groups[gid], len(r.groups.msgs[gid]))
	}
}

func TestSetGroupAdmin_LastAdminCannotStepDown(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	_, err := r.svc.SetGroupAdmin(verifiedCtx(), alice, &messagingv1.SetGroupAdminRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: alice, Admin: false})
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED)
	if ae.Metadata["limit"] != limitGroupAdmins {
		t.Errorf("limit = %q", ae.Metadata["limit"])
	}
	resp, err := r.svc.SetGroupAdmin(verifiedCtx(), alice, &messagingv1.SetGroupAdminRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob, Admin: true})
	if err != nil {
		t.Fatalf("SetGroupAdmin: %v", err)
	}
	for _, m := range resp.GetGroup().GetMembers() {
		if !m.GetAdmin() {
			t.Errorf("member %s not admin", m.GetUser().GetUserId())
		}
	}
	if _, err := r.svc.SetGroupAdmin(verifiedCtx(), alice, &messagingv1.SetGroupAdminRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: alice, Admin: false}); err != nil {
		t.Errorf("stepping down with another admin: %v", err)
	}
}

func TestGroupMessageControls_EditWindowUnsendAndOwnership(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	m := r.send(t, alice, gid, "helo")

	_, err := r.svc.EditGroupMessage(verifiedCtx(), bob, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: m.GetId(), Text: "x"})
	_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)

	r.now = r.now.Add(time.Minute)
	ed, err := r.svc.EditGroupMessage(verifiedCtx(), alice, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: m.GetId(), Text: "hello"})
	if err != nil || ed.GetMessage().GetText() != "hello" || ed.GetMessage().GetEditedAt() == nil {
		t.Fatalf("edit = %+v, %v", ed, err)
	}
	if got := r.groups.groups[gid].Last.Snippet; got != "hello" {
		t.Errorf("preview = %q, want the edited text", got)
	}

	r.now = r.now.Add(EditWindow)
	_, err = r.svc.EditGroupMessage(verifiedCtx(), alice, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: m.GetId(), Text: "late"})
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED)
	if ae.Metadata["limit"] != limitEditWindow {
		t.Errorf("limit = %q", ae.Metadata["limit"])
	}

	un, err := r.svc.UnsendGroupMessage(verifiedCtx(), alice, &messagingv1.UnsendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: m.GetId()})
	if err != nil || !un.GetMessage().GetUnsent() || un.GetMessage().GetText() != "" {
		t.Fatalf("unsend = %+v, %v", un, err)
	}
	if st := r.groups.msgs[gid][m.GetId()]; st.Text != "" || !st.Unsent {
		t.Errorf("stored = %+v, want the text deleted", st)
	}
	if last := r.groups.groups[gid].Last; last.Snippet != "" || !last.Unsent {
		t.Errorf("preview = %+v, want unsent with no snippet", last)
	}
}

func TestListGroupMessages_SinceReturnsChangesAndHidesBlocked(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob, gCarol).GetId()
	r.now = r.now.Add(time.Minute)
	m := r.send(t, bob, gid, "from bob")
	r.now = r.now.Add(time.Minute)
	r.send(t, gCarol, gid, "from carol")

	first, err := r.svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil || first.GetGroup() == nil || first.GetSinceToken() == "" || len(first.GetMessages()) != 3 {
		t.Fatalf("first page = %+v, %v; want the group, a since token, 2 messages and the created line", first, err)
	}
	if first.GetMessages()[0].GetText() != "from carol" {
		t.Errorf("first = %+v, want newest first", first.GetMessages()[0])
	}

	r.now = r.now.Add(time.Minute)
	if _, err := r.svc.EditGroupMessage(verifiedCtx(), bob, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: m.GetId(), Text: "from bob, edited"}); err != nil {
		t.Fatalf("edit: %v", err)
	}
	since, err := r.svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid, SinceToken: first.GetSinceToken()})
	if err != nil || since.GetGroup() != nil {
		t.Fatalf("since = %+v, %v", since, err)
	}
	var edited bool
	for _, x := range since.GetMessages() {
		edited = edited || x.GetText() == "from bob, edited"
	}
	if !edited {
		t.Errorf("since = %+v, want the edit", since.GetMessages())
	}

	r.social.snaps[alice] = graph.Snapshot{Blocked: map[string]bool{gCarol: true}}
	if got := r.texts(t, alice, gid); len(got) != 1 || got[0] != "from bob, edited" {
		t.Errorf("alice sees %v, want carol's message hidden", got)
	}

	_, err = r.svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid, SinceToken: "junk"})
	_ = wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

// Audit M2: more than a page of changes inside the 2 s overlap (one erasure stamp) still pages through, and each poll advances.
func TestListGroupMessages_SincePagesThroughABurst(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	first, err := r.svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	r.now = r.now.Add(time.Minute)
	const burst = groupSincePage + 50
	for i := range burst {
		r.groups.msgs[gid][fmt.Sprintf("%032x", i+1)] = GroupMsgDoc{
			Event: groupEvText, SenderID: bob, Text: "x", CreatedAt: r.now, UpdatedAt: r.now,
		}
	}
	r.now = r.now.Add(time.Minute)
	seen := map[string]bool{}
	tok := first.GetSinceToken()
	for poll := range 4 {
		resp, err := r.svc.ListGroupMessages(context.Background(), alice, &messagingv1.ListGroupMessagesRequest{GroupId: gid, SinceToken: tok})
		if err != nil {
			t.Fatalf("poll %d: %v", poll+1, err)
		}
		for _, m := range resp.GetMessages() {
			seen[m.GetId()] = true
		}
		tok = resp.GetSinceToken()
	}
	for i := range burst {
		if id := fmt.Sprintf("%032x", i+1); !seen[id] {
			t.Fatalf("message %s never returned: since polls did not advance past a full page", id)
		}
	}
}

func TestRenameGroup_AnyMember(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	resp, err := r.svc.RenameGroup(verifiedCtx(), bob, &messagingv1.RenameGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, Name: "Beach"})
	if err != nil || resp.GetGroup().GetName() != "Beach" || resp.GetGroup().GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_RENAMED {
		t.Fatalf("rename = %+v, %v", resp, err)
	}
	if len(r.events.synced) != 1 || len(r.events.synced[0].RecipientUIDs) != 2 {
		t.Errorf("synced = %+v, want one nudge to both members", r.events.synced)
	}
}
