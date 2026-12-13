package apiserver

import (
	"context"
	"reflect"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
)

const communityNotifID = "1987654321098765432"

// TestCommunityNotifier_RoleChanges: each committed role change becomes one event of its own type from the actor to the
// target, naming the community and no post or beacon; an unknown action and an empty slot emit nothing.
func TestCommunityNotifier_RoleChanges(t *testing.T) {
	at := time.Date(2026, 12, 12, 12, 0, 0, 0, time.UTC)
	rec := &recordingEmitter{}
	n := communityNotifier{slot: &emitterSlot{em: rec}}
	for action, ty := range map[communities.RoleAction]notifications.Type{
		communities.RoleActionBan:               notifications.TypeCommunityBanned,
		communities.RoleActionUnban:             notifications.TypeCommunityUnbanned,
		communities.RoleActionMakeModerator:     notifications.TypeCommunityModeratorAdded,
		communities.RoleActionRemoveModerator:   notifications.TypeCommunityModeratorRemoved,
		communities.RoleActionRemoveMember:      notifications.TypeCommunityRemoved,
		communities.RoleActionTransferOwnership: notifications.TypeCommunityOwner,
		communities.RoleActionApproveRequest:    notifications.TypeCommunityJoinApproved,
	} {
		rec.events = nil
		n.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: action, At: at})
		want := []notifications.Event{{Type: ty, ActorID: "uid-m", RecipientIDs: []string{"uid-t"}, CommunityID: communityNotifID, At: at}}
		if !reflect.DeepEqual(rec.events, want) {
			t.Errorf("%s: events = %+v, want %+v", action, rec.events, want)
		}
	}
	for _, a := range []communities.RoleAction{communities.RoleActionNone, communities.RoleActionDeclineRequest} {
		rec.events = nil
		n.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: a})
		if len(rec.events) != 0 {
			t.Errorf("%s emitted %+v (a decline is silent)", a, rec.events)
		}
	}
	communityNotifier{slot: &emitterSlot{}}.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: communities.RoleActionBan})
}

// TestCommunityNotifier_JoinRequested: one event from the requester to the owner and moderators (de-duplicated, never the
// requester), naming the community; nobody to tell emits nothing.
func TestCommunityNotifier_JoinRequested(t *testing.T) {
	at := time.Date(2026, 12, 12, 12, 0, 0, 0, time.UTC)
	rec := &recordingEmitter{}
	n := communityNotifier{slot: &emitterSlot{em: rec}}
	n.JoinRequested(context.Background(), communities.JoinRequestEvent{
		CommunityID: communityNotifID, Requester: "uid-r", Moderators: []string{"uid-o", "uid-m", "uid-o", "uid-r", ""}, At: at,
	})
	want := []notifications.Event{{
		Type: notifications.TypeCommunityJoinRequest, ActorID: "uid-r", RecipientIDs: []string{"uid-o", "uid-m"}, CommunityID: communityNotifID, At: at,
	}}
	if !reflect.DeepEqual(rec.events, want) {
		t.Errorf("events = %+v, want %+v", rec.events, want)
	}
	rec.events = nil
	n.JoinRequested(context.Background(), communities.JoinRequestEvent{CommunityID: communityNotifID, Requester: "uid-r", Moderators: []string{"uid-r"}, At: at})
	if len(rec.events) != 0 {
		t.Errorf("emitted %+v with nobody to tell", rec.events)
	}
}

// TestCommunityNotifier_PostDecided: an approval or a decline becomes one event to the post's author naming the community; a
// decision on one's own post notifies nobody.
func TestCommunityNotifier_PostDecided(t *testing.T) {
	at := time.Date(2026, 12, 12, 12, 0, 0, 0, time.UTC)
	rec := &recordingEmitter{}
	n := communityNotifier{slot: &emitterSlot{em: rec}}
	for _, approved := range []bool{true, false} {
		n.PostDecided(context.Background(), communities.PostDecisionEvent{
			CommunityID: communityNotifID, PostID: "1", ActorUID: "uid-m", AuthorUID: "uid-a", Approved: approved, At: at,
		})
	}
	want := []notifications.Event{
		{Type: notifications.TypeCommunityPostApproved, ActorID: "uid-m", RecipientIDs: []string{"uid-a"}, CommunityID: communityNotifID, At: at},
		{Type: notifications.TypeCommunityPostDeclined, ActorID: "uid-m", RecipientIDs: []string{"uid-a"}, CommunityID: communityNotifID, At: at},
	}
	if !reflect.DeepEqual(rec.events, want) {
		t.Errorf("events = %+v, want %+v", rec.events, want)
	}
	rec.events = nil
	n.PostDecided(context.Background(), communities.PostDecisionEvent{CommunityID: communityNotifID, ActorUID: "uid-m", AuthorUID: "uid-m", Approved: true, At: at})
	if len(rec.events) != 0 {
		t.Errorf("emitted %+v for a decision on one's own post", rec.events)
	}
}
