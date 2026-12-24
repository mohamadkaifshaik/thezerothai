package messaging

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// fakeLivePlans answers InLivePlan from "uid|plan".
type fakeLivePlans struct {
	in  map[string]bool
	err error
}

func (f *fakeLivePlans) InLivePlan(_ context.Context, uid, beaconID string) (bool, error) {
	return f.in[uid+"|"+beaconID], f.err
}

const gPlan, gOtherPlan = "plan-tennis", "plan-walk"

func newGroupPlanRig(t *testing.T, plans *fakeLivePlans) *groupRig {
	t.Helper()
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On}, flags.Spec{Name: beaconsFlagName, Mode: flags.On})
	r.svc.d.Plans = plans
	return r
}

func planReq(gid, plan string) *messagingv1.UpdateGroupSettingsRequest {
	req := settingsReq(gid)
	req.BeaconId = ptr(plan)
	return req
}

// A new group takes the plan its creator is in, and every member reads it.
func TestCreateGroup_WithPlan(t *testing.T) {
	r := newGroupPlanRig(t, &fakeLivePlans{in: map[string]bool{alice + "|" + gPlan: true}})
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Doubles", MemberIds: []string{bob}, BeaconId: gPlan})
	if err != nil || resp.GetGroup().GetBeaconId() != gPlan {
		t.Fatalf("create = %q, %v", resp.GetGroup().GetBeaconId(), err)
	}
	got, err := r.svc.GetGroup(verifiedCtx(), bob, &messagingv1.GetGroupRequest{GroupId: resp.GetGroup().GetId()})
	if err != nil || got.GetGroup().GetBeaconId() != gPlan {
		t.Errorf("bob reads %q, %v", got.GetGroup().GetBeaconId(), err)
	}
	if _, err := r.svc.GetGroup(verifiedCtx(), gCarol, &messagingv1.GetGroupRequest{GroupId: resp.GetGroup().GetId()}); err == nil {
		t.Error("someone outside the group read it")
	}
}

// A plan the creator is not in creates nothing.
func TestCreateGroup_PlanNotTheirs(t *testing.T) {
	r := newGroupPlanRig(t, &fakeLivePlans{})
	_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Doubles", MemberIds: []string{bob}, BeaconId: gPlan})
	wantGroupCode(t, err, connect.CodeInvalidArgument)
	if len(r.groups.groups) != 0 {
		t.Errorf("groups = %d, want none", len(r.groups.groups))
	}
}

// Changing the plan writes one line and nudges; the same plan again writes nothing; "" takes it off without asking beacons.
func TestUpdateGroupSettings_Plan(t *testing.T) {
	plans := &fakeLivePlans{in: map[string]bool{bob + "|" + gPlan: true}}
	r := newGroupPlanRig(t, plans)
	gid := r.create(t, bob).GetId()
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, planReq(gid, gPlan))
	if err != nil {
		t.Fatalf("UpdateGroupSettings: %v", err)
	}
	if g := resp.GetGroup(); g.GetBeaconId() != gPlan || g.GetLastEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_PLAN_CHANGED {
		t.Fatalf("group = %q %v", g.GetBeaconId(), g.GetLastEvent())
	}
	if len(r.events.synced) != 1 {
		t.Errorf("synced = %d, want 1", len(r.events.synced))
	}
	writes := r.groups.writes
	if _, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, planReq(gid, gPlan)); err != nil || r.groups.writes != writes {
		t.Errorf("same plan: err %v writes %d -> %d", err, writes, r.groups.writes)
	}
	// alice hosts nothing here: she cannot put another plan on, but she can take this one off.
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), alice, planReq(gid, gOtherPlan))
	wantGroupCode(t, err, connect.CodeInvalidArgument)
	plans.err = errors.New("beacons is down")
	if resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, planReq(gid, "")); err != nil || resp.GetGroup().GetBeaconId() != "" {
		t.Errorf("take off: %v %q", err, resp.GetGroup().GetBeaconId())
	}
}

// Only admins change it while only admins may edit the group's info, and a failing beacons read is not "not yours".
func TestUpdateGroupSettings_PlanRefusals(t *testing.T) {
	plans := &fakeLivePlans{in: map[string]bool{alice + "|" + gPlan: true, bob + "|" + gPlan: true}}
	r := newGroupPlanRig(t, plans)
	gid := r.create(t, bob).GetId()
	lock := settingsReq(gid)
	lock.InfoAdminsOnly = ptr(true)
	if _, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, lock); err != nil {
		t.Fatal(err)
	}
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, planReq(gid, gPlan))
	wantGroupCode(t, err, connect.CodePermissionDenied)
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), gCarol, planReq(gid, gPlan))
	if err == nil {
		t.Error("someone outside the group changed its plan")
	}
	plans.err = errors.New("beacons is down")
	_, err = r.svc.UpdateGroupSettings(verifiedCtx(), alice, planReq(gid, gPlan))
	if err == nil || connect.CodeOf(err) == connect.CodeInvalidArgument {
		t.Errorf("a failed read answered %v", err)
	}
	if got := r.groups.groups[gid].BeaconID; got != "" {
		t.Errorf("stored plan = %q", got)
	}
}

// With plans off for the caller a plan is refused before anything is read.
func TestUpdateGroupSettings_PlanFlagOff(t *testing.T) {
	r := newGroupRig(t)
	r.svc.d.Plans = &fakeLivePlans{in: map[string]bool{alice + "|" + gPlan: true}}
	gid := r.create(t, bob).GetId()
	_, err := r.svc.UpdateGroupSettings(verifiedCtx(), alice, planReq(gid, gPlan))
	wantGroupCode(t, err, connect.CodeFailedPrecondition)
}

// A list row carries two other members for its picture; a deleted account is left out, and all rows share one read.
func TestListGroups_Faces(t *testing.T) {
	r := newGroupRig(t)
	r.create(t, bob, gCarol, gDan)
	r.create(t, bob)
	delete(r.profs.profiles, bob)
	r.profs.calls = 0
	resp, err := r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{})
	if err != nil {
		t.Fatal(err)
	}
	got := map[int32][]string{}
	for _, g := range resp.GetGroups() {
		for _, f := range g.GetFaces() {
			got[g.GetMemberCount()] = append(got[g.GetMemberCount()], f.GetUserId())
		}
		if len(g.GetMembers()) != 0 {
			t.Errorf("a list row carries %d members", len(g.GetMembers()))
		}
	}
	if len(got[4]) != 1 || got[4][0] != gCarol || len(got[2]) != 0 {
		t.Errorf("faces = %v", got)
	}
	if r.profs.calls != 1 {
		t.Errorf("profile reads = %d, want 1", r.profs.calls)
	}
}
