//go:build integration

package communities

import (
	"context"
	"slices"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// REMOVE_MEMBER takes a JOINED member out without a ban: the member doc is gone, memberCount drops, the community leaves the
// target's joined (never banned), one REMOVE_MEMBER entry names actor and target, and the target may join again at once. A target
// who is not JOINED (left, never joined, banned) changes nothing, and a late retry after the rejoin removes nobody.
func TestSetMemberRole_RemoveMemberWithoutBan(t *testing.T) {
	e := newModEnv(t)
	ctx := context.Background()
	r, err := e.role(ctx, "mod1", 1, "member", RoleActionRemoveMember)
	if err != nil || r.Role != RoleNone || r.View.Community.MemberCount != 3 || r.View.Role != RoleModerator {
		t.Fatalf("REMOVE = %+v, %v", r, err)
	}
	if _, ok := e.data(t, "communities/"+modCID+"/communityMembers/member"); ok {
		t.Error("the member doc survived the removal")
	}
	if got := e.count(t, modCID); got != 3 {
		t.Errorf("memberCount = %d, want 3", got)
	}
	tms, _ := e.memberships(t, "member")
	if len(tms.Joined) != 0 || len(tms.Banned) != 0 || !slices.Equal(tms.Modlogged, []string{modCID}) {
		t.Errorf("target memberships = %+v, want not joined, not banned, logged", tms)
	}
	c := e.community(t, modCID)
	if n := len(c.Modlog); n != 1 || c.Modlog[0].Action != ActionRemoveMember || c.Modlog[0].Actor != "mod1" || c.Modlog[0].Target != "member" {
		t.Fatalf("modlog = %+v, want one REMOVE_MEMBER by mod1 on member", c.Modlog)
	}
	// nothing to remove: the same member again, a banned user, a stranger
	for i, target := range []string{"member", "banned", "stranger"} {
		e.user("stranger")
		if _, err := e.role(ctx, "owner", 10+i, target, RoleActionRemoveMember); err != nil {
			t.Fatalf("REMOVE %s: %v", target, err)
		}
	}
	if st, _ := e.svc.MemberState(ctx, modCID, "banned"); st != MemberBanned {
		t.Errorf("a removal changed a ban to %v", st)
	}
	// the removed member joins again, and a late retry of the first removal (same key) does not remove them twice
	if _, err := e.svc.JoinCommunity(ctx, "member", MembershipInput{Key: key(20), CommunityID: modCID}); err != nil {
		t.Fatalf("rejoin after a removal: %v", err)
	}
	if _, err := e.role(ctx, "mod1", 1, "member", RoleActionRemoveMember); err != nil {
		t.Fatal(err)
	}
	if st, _ := e.svc.MemberState(ctx, modCID, "member"); st != MemberJoined {
		t.Errorf("after the late retry the member is %v, want still JOINED", st)
	}
	if c := e.community(t, modCID); len(c.Modlog) != 1 {
		t.Errorf("modlog = %+v, want only the first removal", c.Modlog)
	}
}

// TRANSFER_OWNERSHIP hands the community to a moderator: ownerId is the target, the target leaves moderator_ids and the former owner
// is the newest moderator (the count is unchanged), the community moves between the two users' owned, and one OWNER_HANDOVER entry
// names actor and target. The former owner may then leave; the new owner edits and appoints.
func TestSetMemberRole_TransferOwnership(t *testing.T) {
	e := newModEnv(t)
	ctx := context.Background()
	r, err := e.role(ctx, "owner", 1, "mod2", RoleActionTransferOwnership)
	if err != nil || r.Role != RoleOwner || r.View.Role != RoleModerator {
		t.Fatalf("TRANSFER = %+v, %v", r, err)
	}
	c := e.community(t, modCID)
	if c.OwnerID != "mod2" || !slices.Equal(c.ModeratorIDs, []string{"mod1", "owner"}) || c.MemberCount != 4 {
		t.Errorf("community = owner %q mods %v count %d, want mod2, [mod1 owner], 4", c.OwnerID, c.ModeratorIDs, c.MemberCount)
	}
	if n := len(c.Modlog); n != 1 || c.Modlog[0].Action != ActionOwnerHandover || c.Modlog[0].Actor != "owner" || c.Modlog[0].Target != "mod2" {
		t.Errorf("modlog = %+v", c.Modlog)
	}
	if ms, _ := e.memberships(t, "owner"); len(ms.Owned) != 0 || !slices.Equal(ms.Joined, []string{modCID}) {
		t.Errorf("former owner memberships = %+v, want owned empty, still joined", ms)
	}
	if ms, _ := e.memberships(t, "mod2"); !slices.Equal(ms.Owned, []string{modCID}) || !slices.Equal(ms.Modlogged, []string{modCID}) {
		t.Errorf("new owner memberships = %+v", ms)
	}
	// a replay changes nothing and still answers
	if r, err := e.role(ctx, "owner", 1, "mod2", RoleActionTransferOwnership); err != nil || r.View.Community.OwnerID != "mod2" {
		t.Fatalf("replay = %+v, %v", r, err)
	}
	// the new owner edits; the former owner can no longer transfer, and may now leave
	name := "Renamed"
	if _, err := e.svc.UpdateCommunity(ctx, "mod2", UpdateInput{Key: key(2), CommunityID: modCID, Name: &name}); err != nil {
		t.Fatalf("new owner edit: %v", err)
	}
	_, err = e.role(ctx, "owner", 3, "mod1", RoleActionTransferOwnership)
	wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "not_owner")
	if _, err := e.svc.LeaveCommunity(ctx, "owner", MembershipInput{Key: key(4), CommunityID: modCID}); err != nil {
		t.Fatalf("former owner leaves: %v", err)
	}
	if c := e.community(t, modCID); slices.Contains(c.ModeratorIDs, "owner") || c.MemberCount != 3 {
		t.Errorf("after the leave: mods %v count %d", c.ModeratorIDs, c.MemberCount)
	}
}

func TestSetMemberRole_RemoveAndTransferRoleMatrix(t *testing.T) {
	forbidden := func(reason string) func(*testing.T, error) {
		return func(t *testing.T, err error) {
			wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, reason)
		}
	}
	validation := func(t *testing.T, err error) {
		wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "user_id"})
	}
	ok := func(t *testing.T, err error) {
		if err != nil {
			t.Fatalf("want success, got %v", err)
		}
	}
	tests := []struct {
		name   string
		actor  string
		target string
		action RoleAction
		check  func(*testing.T, error)
	}{
		{"owner removes a member", "owner", "member", RoleActionRemoveMember, ok},
		{"moderator removes a member", "mod1", "member", RoleActionRemoveMember, ok},
		{"member removes", "member", "target", RoleActionRemoveMember, forbidden("not_moderator")},
		{"banned removes", "banned", "member", RoleActionRemoveMember, forbidden("not_moderator")},
		{"outsider removes", "stranger", "member", RoleActionRemoveMember, forbidden("not_moderator")},
		{"moderator removes a moderator", "mod1", "mod2", RoleActionRemoveMember, forbidden("not_owner")},
		{"moderator removes the owner", "mod1", "owner", RoleActionRemoveMember, forbidden("not_owner")},
		{"owner removes a moderator", "owner", "mod1", RoleActionRemoveMember, func(t *testing.T, err error) {
			wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "moderator")
		}},
		{"owner removes themselves", "owner", "owner", RoleActionRemoveMember, validation},
		{"owner transfers to a moderator", "owner", "mod1", RoleActionTransferOwnership, ok},
		{"owner transfers to a member", "owner", "member", RoleActionTransferOwnership, validation},
		{"owner transfers to a banned user", "owner", "banned", RoleActionTransferOwnership, validation},
		{"owner transfers to an outsider", "owner", "stranger", RoleActionTransferOwnership, validation},
		{"owner transfers to themselves", "owner", "owner", RoleActionTransferOwnership, validation},
		{"moderator transfers", "mod1", "mod2", RoleActionTransferOwnership, forbidden("not_owner")},
		// passed to the repository (a lost-answer replay would succeed there); with no record it is not_owner
		{"moderator transfers to the owner", "mod1", "owner", RoleActionTransferOwnership, forbidden("not_owner")},
		{"member transfers", "member", "mod1", RoleActionTransferOwnership, forbidden("not_owner")},
		{"outsider transfers", "stranger", "mod1", RoleActionTransferOwnership, forbidden("not_owner")},
	}
	for i, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			e := newModEnv(t)
			e.user("stranger")
			_, err := e.role(context.Background(), tc.actor, 500+i, tc.target, tc.action)
			tc.check(t, err)
			if err != nil {
				c := e.community(t, modCID)
				if len(c.Modlog) != 0 || c.OwnerID != "owner" || c.MemberCount != 4 {
					t.Errorf("a refused call wrote: log %+v owner %q count %d", c.Modlog, c.OwnerID, c.MemberCount)
				}
			}
		})
	}
}
