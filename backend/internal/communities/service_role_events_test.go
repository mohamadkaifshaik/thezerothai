package communities

import (
	"context"
	"sync"
	"testing"
	"time"
)

// fakeEvents records every RoleChanged call.
type fakeEvents struct {
	mu   sync.Mutex
	seen []RoleEvent
}

func (e *fakeEvents) RoleChanged(_ context.Context, ev RoleEvent) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.seen = append(e.seen, ev)
}

// TestSetMemberRole_TellsEventsOnlyAfterAWrite: each action that commits tells Events once, naming the community, the
// caller as the actor, the target and the commit time (the written community's updatedAt). A replay, a no-op and a
// refused call tell nobody, so a retried request never notifies twice.
func TestSetMemberRole_TellsEventsOnlyAfterAWrite(t *testing.T) {
	at := testNow.Add(time.Minute)
	written := Community{ID: testCID, OwnerID: ownerUID, ModeratorIDs: []string{modUID}, MemberCount: 3, Status: StatusActive, UpdatedAt: at}
	for _, tt := range []struct {
		action RoleAction
		caller string
		state  MemberState
	}{
		{RoleActionBan, modUID, MemberBanned},
		{RoleActionUnban, modUID, MemberNone},
		{RoleActionMakeModerator, ownerUID, MemberJoined},
		{RoleActionRemoveModerator, ownerUID, MemberJoined},
		{RoleActionRemoveMember, modUID, MemberNone},
		{RoleActionTransferOwnership, ownerUID, MemberJoined},
	} {
		t.Run(tt.action.String(), func(t *testing.T) {
			f, m := modFixture()
			ev := &fakeEvents{}
			f.svc.d.Events = ev
			in := RoleInput{Key: goodKey, CommunityID: testCID, UserID: userKey, Action: tt.action}
			m.roleRes = SetRoleResult{Outcome: Written, Community: written, TargetState: tt.state}
			if _, err := f.svc.SetMemberRole(context.Background(), tt.caller, in); err != nil {
				t.Fatal(err)
			}
			want := RoleEvent{CommunityID: testCID, ActorUID: tt.caller, TargetUID: userKey, Action: tt.action, At: at}
			if len(ev.seen) != 1 || ev.seen[0] != want {
				t.Fatalf("events = %+v, want [%+v]", ev.seen, want)
			}
			for _, o := range []Outcome{Replayed, Unchanged} {
				m.roleRes = SetRoleResult{Outcome: o, Community: written, TargetState: tt.state}
				if _, err := f.svc.SetMemberRole(context.Background(), tt.caller, in); err != nil {
					t.Fatal(err)
				}
			}
			m.roleErr = ErrNotModerator
			if _, err := f.svc.SetMemberRole(context.Background(), tt.caller, in); err == nil {
				t.Fatal("want the repository's refusal")
			}
			if len(ev.seen) != 1 {
				t.Errorf("events after a replay, a no-op and a refusal = %+v, want still one", ev.seen)
			}
		})
	}
}

// TestSetMemberRole_RefusedBeforeTheRepoTellsNobody: a member (not a moderator) is refused on the fresh pre-check; the
// target hears nothing.
func TestSetMemberRole_RefusedBeforeTheRepoTellsNobody(t *testing.T) {
	f, m := modFixture()
	ev := &fakeEvents{}
	f.svc.d.Events = ev
	_, err := f.svc.SetMemberRole(context.Background(), "member1", RoleInput{Key: goodKey, CommunityID: testCID, UserID: userKey, Action: RoleActionBan})
	if err == nil || len(m.roles) != 0 || len(ev.seen) != 0 {
		t.Errorf("err=%v repo calls=%d events=%v, want a refusal, no write and no event", err, len(m.roles), ev.seen)
	}
}

// TestUpdateCommunity_OwnerOutsideCreatorsMayEdit (P1-6): an owner by hand-over is usually not in COMMUNITY_CREATORS.
// UpdateCommunity never checks the list, so that owner edits like the creator did.
func TestUpdateCommunity_OwnerOutsideCreatorsMayEdit(t *testing.T) {
	f := newFixture("someone-else")
	f.seed(Community{ID: testCID, Name: "Old", OwnerID: ownerUID})
	name := "New name"
	v, err := f.svc.UpdateCommunity(context.Background(), ownerUID, UpdateInput{Key: goodKey, CommunityID: testCID, Name: &name})
	if err != nil {
		t.Fatalf("err = %v, want the edit to go through", err)
	}
	if v.Community.Name != name || v.Role != RoleOwner {
		t.Errorf("view = %+v", v)
	}
}
