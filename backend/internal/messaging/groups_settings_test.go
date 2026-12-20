package messaging

import (
	"errors"
	"slices"
	"strings"
	"testing"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func settingsReq(gid string) *messagingv1.UpdateGroupSettingsRequest {
	return &messagingv1.UpdateGroupSettingsRequest{IdempotencyKey: groupKey(), GroupId: gid}
}

func ptr[T any](v T) *T { return &v }

func wantGroupCode(t *testing.T, err error, code connect.Code) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != code {
		t.Fatalf("err = %v, want %v", err, code)
	}
}

// Any member sets the description: one system line, a nudge to everyone; the same text again writes nothing.
func TestUpdateGroupSettings_DescriptionAnyMember(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	req := settingsReq(gid)
	req.Description = ptr("  Weekend plans\nBring snacks  ")
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, req)
	if err != nil {
		t.Fatalf("UpdateGroupSettings: %v", err)
	}
	g := resp.GetGroup()
	if g.GetDescription() != "Weekend plans\nBring snacks" || g.GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_DESCRIPTION_CHANGED {
		t.Fatalf("group = %q %v", g.GetDescription(), g.GetLastEvent())
	}
	if len(r.events.synced) != 1 {
		t.Errorf("synced = %d, want 1", len(r.events.synced))
	}
	writes := r.groups.writes
	again := settingsReq(gid)
	again.Description = ptr("Weekend plans\nBring snacks")
	if _, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, again); err != nil || r.groups.writes != writes {
		t.Errorf("same text: err %v writes %d -> %d", err, writes, r.groups.writes)
	}
	cleared := settingsReq(gid)
	cleared.Description = ptr("")
	if resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, cleared); err != nil || resp.GetGroup().GetDescription() != "" {
		t.Errorf("clear: %v %q", err, resp.GetGroup().GetDescription())
	}
}

func TestUpdateGroupSettings_DescriptionTooLong(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	req := settingsReq(gid)
	req.Description = ptr(strings.Repeat("a", maxGroupDescriptionRunes+1))
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, req)
	wantGroupCode(t, err, connect.CodeInvalidArgument)
}

// Only admins flip the switch; while it is on, members can neither rename nor change the description, and a refused
// request writes none of its fields.
func TestUpdateGroupSettings_InfoAdminsOnly(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	lock := settingsReq(gid)
	lock.InfoAdminsOnly = ptr(true)
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, lock)
	wantGroupCode(t, err, connect.CodePermissionDenied)

	lock = settingsReq(gid)
	lock.InfoAdminsOnly = ptr(true)
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, lock)
	if err != nil || !resp.GetGroup().GetInfoAdminsOnly() || resp.GetGroup().GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_INFO_LOCKED {
		t.Fatalf("lock = %+v, %v", resp.GetGroup(), err)
	}
	writes := r.groups.writes
	mixed := settingsReq(gid)
	mixed.Description = ptr("Hijack")
	mixed.Muted = ptr(true)
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), bob, mixed)
	wantGroupCode(t, err, connect.CodePermissionDenied)
	if r.groups.writes != writes || len(r.groups.groups[gid].Muted) != 0 {
		t.Errorf("a refused request wrote: writes %d -> %d, muted %v", writes, r.groups.writes, r.groups.groups[gid].Muted)
	}
	_, err = r.svc.RenameGroup(verifiedCtx(), bob, &messagingv1.RenameGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, Name: "Hijack"})
	wantGroupCode(t, err, connect.CodePermissionDenied)
	if _, err := r.svc.RenameGroup(verifiedCtx(), alice, &messagingv1.RenameGroupRequest{IdempotencyKey: groupKey(), GroupId: gid, Name: "Beach"}); err != nil {
		t.Errorf("admin rename: %v", err)
	}
}

// A mute is the caller's own: no line, no nudge, no reorder; muted members get no push but still count unread.
func TestUpdateGroupSettings_MuteSilencesPushOnly(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob, gCarol).GetId()
	before := r.groups.groups[gid].UpdatedAt
	synced := len(r.events.synced)
	req := settingsReq(gid)
	req.Muted = ptr(true)
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, req)
	if err != nil || !resp.GetGroup().GetCallerMuted() {
		t.Fatalf("mute = %v, %v", resp.GetGroup().GetCallerMuted(), err)
	}
	stored := r.groups.groups[gid]
	if !stored.UpdatedAt.Equal(before) || len(r.events.synced) != synced || stored.Last.Event != groupEvCreated {
		t.Errorf("a mute touched the group: updatedAt %v -> %v, synced %d -> %d, last %q", before, stored.UpdatedAt, synced, len(r.events.synced), stored.Last.Event)
	}
	r.events.got = nil
	r.send(t, alice, gid, "hello")
	var pushed []string
	for _, e := range r.events.got {
		pushed = append(pushed, e.RecipientUIDs...)
	}
	if !slices.Equal(pushed, []string{gCarol}) {
		t.Errorf("pushed = %v, want carol only", pushed)
	}
	if r.groups.groups[gid].Unread[bob] != 1 {
		t.Errorf("bob unread = %d, want 1", r.groups.groups[gid].Unread[bob])
	}
	other, err := r.svc.GetGroup(verifiedCtx(), alice, &messagingv1.GetGroupRequest{GroupId: gid})
	if err != nil || other.GetGroup().GetCallerMuted() {
		t.Errorf("alice sees caller_muted = %v (%v), want false", other.GetGroup().GetCallerMuted(), err)
	}
	// Leaving drops the entry.
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob}); err != nil {
		t.Fatalf("leave: %v", err)
	}
	if m := r.groups.groups[gid].Muted; len(m) != 0 {
		t.Errorf("muted after leave = %v", m)
	}
}

func TestUpdateGroupSettings_NonMemberNotFound(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	req := settingsReq(gid)
	req.Muted = ptr(true)
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), gDan, req)
	wantGroupCode(t, err, connect.CodeNotFound)
}
