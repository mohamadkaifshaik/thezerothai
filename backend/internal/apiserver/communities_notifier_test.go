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
	} {
		rec.events = nil
		n.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: action, At: at})
		want := []notifications.Event{{Type: ty, ActorID: "uid-m", RecipientIDs: []string{"uid-t"}, CommunityID: communityNotifID, At: at}}
		if !reflect.DeepEqual(rec.events, want) {
			t.Errorf("%s: events = %+v, want %+v", action, rec.events, want)
		}
	}
	rec.events = nil
	n.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: communities.RoleActionNone})
	if len(rec.events) != 0 {
		t.Errorf("unknown action emitted %+v", rec.events)
	}
	communityNotifier{slot: &emitterSlot{}}.RoleChanged(context.Background(), communities.RoleEvent{CommunityID: communityNotifID, ActorUID: "uid-m", TargetUID: "uid-t", Action: communities.RoleActionBan})
}
