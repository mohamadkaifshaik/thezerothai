package messaging

import (
	"context"
	"errors"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

func (r *groupRig) unreadOf(t *testing.T, uid, gid string) int64 {
	t.Helper()
	list, err := r.svc.ListGroups(context.Background(), uid, &messagingv1.ListGroupsRequest{})
	if err != nil {
		t.Fatal(err)
	}
	one, err := r.svc.GetGroup(context.Background(), uid, &messagingv1.GetGroupRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	for _, g := range list.GetGroups() {
		if g.GetId() == gid {
			if g.GetUnreadCount() != one.GetGroup().GetUnreadCount() {
				t.Fatalf("list says %d unread, GetGroup %d", g.GetUnreadCount(), one.GetGroup().GetUnreadCount())
			}
			return g.GetUnreadCount()
		}
	}
	t.Fatalf("group %s is not listed", gid)
	return 0
}

func (r *groupRig) markRead(t *testing.T, uid, gid string) {
	t.Helper()
	if _, err := r.svc.MarkGroupRead(context.Background(), uid, &messagingv1.MarkGroupReadRequest{GroupId: gid}); err != nil {
		t.Fatalf("MarkGroupRead: %v", err)
	}
}

func TestGroupReadPositions(t *testing.T) {
	r := newGroupRig(t)
	r.svc.d.GroupReadPositions = true
	gid := r.create(t, bob, gCarol).GetId()
	r.markRead(t, bob, gid) // nothing to read yet
	if len(r.groups.marks) != 0 {
		t.Error("a read of an empty chat wrote a mark")
	}
	for range 3 {
		r.send(t, alice, gid, "hi")
	}
	writes := r.groups.writes
	r.markRead(t, bob, gid)
	if r.groups.writes != writes {
		t.Error("a read wrote the group document")
	}
	if b, c, a := r.unreadOf(t, bob, gid), r.unreadOf(t, gCarol, gid), r.unreadOf(t, alice, gid); b != 0 || c != 3 || a != 0 {
		t.Errorf("unread bob %d, carol %d, alice %d; want 0, 3, 0", b, c, a)
	}
	r.send(t, alice, gid, "one more")
	r.send(t, bob, gid, "mine") // never unread for its sender
	if b, c := r.unreadOf(t, bob, gid), r.unreadOf(t, gCarol, gid); b != 1 || c != 5 {
		t.Errorf("unread bob %d, carol %d; want 1 and 5", b, c)
	}
	if _, err := r.svc.MarkGroupRead(context.Background(), "stranger", &messagingv1.MarkGroupReadRequest{GroupId: gid}); err == nil {
		t.Error("a non-member marked the group read")
	}
}

// Someone who left and came back starts at 0; the mark of their first membership must not hide the new messages.
func TestGroupReadPositions_Rejoin(t *testing.T) {
	r := newGroupRig(t)
	r.svc.d.GroupReadPositions = true
	gid := r.create(t, bob, gCarol).GetId()
	r.send(t, alice, gid, "1")
	r.send(t, alice, gid, "2")
	r.markRead(t, bob, gid)
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob}); err != nil {
		t.Fatal(err)
	}
	r.now = r.now.Add(time.Minute)
	if _, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{bob}}); err != nil {
		t.Fatal(err)
	}
	for range 3 {
		r.send(t, alice, gid, "new")
	}
	if n := r.unreadOf(t, bob, gid); n != 3 {
		t.Errorf("unread after coming back = %d, want 3", n)
	}
	r.markRead(t, bob, gid)
	if n := r.unreadOf(t, bob, gid); n != 0 {
		t.Errorf("unread after reading = %d, want 0", n)
	}
}

// An instance without the setting resets the count; a mark above it is then from before and is replaced by the next read.
func TestGroupReadPositions_CountResetByAnOldInstance(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	r.svc.d.GroupReadPositions = true
	for range 5 {
		r.send(t, alice, gid, "x")
	}
	r.markRead(t, bob, gid)
	r.svc.d.GroupReadPositions = false
	r.markRead(t, bob, gid)
	r.svc.d.GroupReadPositions = true
	r.send(t, alice, gid, "after")
	if n := r.unreadOf(t, bob, gid); n != 1 {
		t.Errorf("unread = %d, want 1", n)
	}
	r.markRead(t, bob, gid)
	if n := r.unreadOf(t, bob, gid); n != 0 {
		t.Errorf("unread after reading = %d, want 0", n)
	}
}

func TestGroupReadPositions_ReadFailureIsAnError(t *testing.T) {
	r := newGroupRig(t)
	r.svc.d.GroupReadPositions = true
	gid := r.create(t, bob).GetId()
	r.groups.err = errors.New("firestore down")
	if _, err := r.svc.MarkGroupRead(context.Background(), bob, &messagingv1.MarkGroupReadRequest{GroupId: gid}); err == nil {
		t.Error("want an error, so the app keeps the chat unread")
	}
}

// The document holds only groups the person is in: leaving or being removed drops the mark.
func TestGroupReadPositions_LeavingForgetsTheMark(t *testing.T) {
	r := newGroupRig(t)
	r.svc.d.GroupReadPositions = true
	gid := r.create(t, bob, gCarol).GetId()
	r.send(t, alice, gid, "hi")
	r.markRead(t, bob, gid)
	r.markRead(t, gCarol, gid)
	for uid, by := range map[string]string{bob: bob, gCarol: alice} {
		if _, err := r.svc.RemoveGroupMember(verifiedCtx(), by, &messagingv1.RemoveGroupMemberRequest{
			IdempotencyKey: "remove-key-" + uid + "-0001", GroupId: gid, UserId: uid,
		}); err != nil {
			t.Fatalf("%s out: %v", uid, err)
		}
		if _, ok := r.groups.marks[uid][gid]; ok {
			t.Errorf("%s keeps a mark of a group they are not in", uid)
		}
	}
}
