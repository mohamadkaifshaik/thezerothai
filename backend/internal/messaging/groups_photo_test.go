package messaging

import (
	"testing"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

const gPhoto, gOtherPhoto = "7000000000000000001", "7000000000000000002"

func photoReq(gid, id string) *messagingv1.UpdateGroupSettingsRequest {
	req := settingsReq(gid)
	req.AvatarMediaId = ptr(id)
	return req
}

// Any member sets the photo: every member reads its URLs, in the list too; one line and one nudge; the same photo again
// writes nothing; "" removes it.
func TestUpdateGroupSettings_Photo(t *testing.T) {
	r := newGroupRig(t)
	r.groups.uploads = map[string]string{gPhoto: bob}
	gid := r.create(t, bob).GetId()
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, photoReq(gid, gPhoto))
	if err != nil {
		t.Fatalf("UpdateGroupSettings: %v", err)
	}
	if g := resp.GetGroup(); g.GetAvatarUrl() != "full/"+gPhoto || g.GetAvatarThumbUrl() != "thumb/"+gPhoto || g.GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_PHOTO_CHANGED {
		t.Fatalf("group = %q %q %v", g.GetAvatarUrl(), g.GetAvatarThumbUrl(), g.GetLastEvent())
	}
	if len(r.events.synced) != 1 {
		t.Errorf("synced = %d, want 1", len(r.events.synced))
	}
	list, err := r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{})
	if err != nil || len(list.GetGroups()) != 1 || list.GetGroups()[0].GetAvatarThumbUrl() != "thumb/"+gPhoto {
		t.Errorf("alice's list = %v, %v", list.GetGroups(), err)
	}
	writes := r.groups.writes
	if _, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, photoReq(gid, gPhoto)); err != nil || r.groups.writes != writes {
		t.Errorf("same photo: err %v writes %d -> %d", err, writes, r.groups.writes)
	}
	if resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, photoReq(gid, "")); err != nil || resp.GetGroup().GetAvatarUrl() != "" || r.groups.groups[gid].AvatarMediaID != "" {
		t.Errorf("remove: %v %q", err, resp.GetGroup().GetAvatarUrl())
	}
}

// A media id that is not one, an image that is not the caller's, and someone who may not edit the group change nothing.
func TestUpdateGroupSettings_PhotoRefusals(t *testing.T) {
	r := newGroupRig(t)
	r.groups.uploads = map[string]string{gPhoto: bob, gOtherPhoto: alice}
	gid := r.create(t, bob).GetId()
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, photoReq(gid, "../m/1"))
	wantGroupCode(t, err, connect.CodeInvalidArgument)
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), bob, photoReq(gid, gOtherPhoto))
	wantGroupCode(t, err, connect.CodeFailedPrecondition)
	lock := settingsReq(gid)
	lock.InfoAdminsOnly = ptr(true)
	if _, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, lock); err != nil {
		t.Fatal(err)
	}
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), bob, photoReq(gid, gPhoto))
	wantGroupCode(t, err, connect.CodePermissionDenied)
	if got := r.groups.groups[gid].AvatarMediaID; got != "" {
		t.Errorf("stored photo = %q", got)
	}
}

// The photo stays when its uploader leaves, without naming them; an empty group keeps none.
func TestGroupPhoto_AfterItsUploader(t *testing.T) {
	g := GroupDoc{Members: []string{alice, bob}, Admins: []string{alice}, AvatarMediaID: gPhoto, AvatarBy: bob, AvatarURL: "full", AvatarThumbURL: "thumb"}
	g.removeMember(bob)
	if g.AvatarBy != "" || g.photo() != (GroupPhoto{MediaID: gPhoto, By: alice, URL: "full", ThumbURL: "thumb"}) {
		t.Errorf("photo = %+v by %q", g.photo(), g.AvatarBy)
	}
	g.removeMember(alice)
	if g.photo() != (GroupPhoto{}) {
		t.Errorf("an empty group's photo = %+v", g.photo())
	}
}
