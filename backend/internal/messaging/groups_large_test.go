package messaging

import (
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// largeRig: groups_large on for alice only, and n more people with two devices each.
func largeRig(t *testing.T, n int) (*groupRig, []string) {
	t.Helper()
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On},
		flags.Spec{Name: LargeGroupsFlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{alice: {}}})
	people := make([]string, n)
	for i := range people {
		u := fmt.Sprintf("uid-large-%03d", i)
		people[i] = u
		r.profs.profiles[u] = activeProfile(u, u, r.now.Add(-90*24*time.Hour))
		r.devices.active[u] = []string{devOf(u, 1), devOf(u, 2)}
	}
	return r, people
}

func TestLargeGroups_AFullGroup(t *testing.T) {
	r, people := largeRig(t, MaxLargeGroupMembers)
	g := r.create(t, people[:MaxLargeGroupMembers-1]...)
	if g.GetMemberCount() != MaxLargeGroupMembers || len(g.GetMembers()) != MaxLargeGroupMembers {
		t.Fatalf("a group of %d, %d listed; want %d", g.GetMemberCount(), len(g.GetMembers()), MaxLargeGroupMembers)
	}
	for _, m := range g.GetMembers() {
		if m.GetUser().GetHandle() == "" {
			t.Fatalf("%s has no profile: the second batch is missing", m.GetUser().GetUserId())
		}
	}
	// A member without the flag writes, and everyone else is told.
	r.events.got = nil
	r.send(t, people[0], g.GetId(), "hello")
	if len(r.events.got) != 1 || len(r.events.got[0].RecipientUIDs) != MaxLargeGroupMembers-1 {
		t.Fatalf("pushes: %+v", r.events.got)
	}
	_, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{
		IdempotencyKey: groupKey(), GroupId: g.GetId(), MemberIds: people[MaxLargeGroupMembers-1:],
	})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED)
}

// The flag adds nothing while MaxLargeGroupMembers is MaxGroupMembers: with it or without, a group takes the same people.
func TestLargeGroups_TheFlagDoesNotGoPastTheCap(t *testing.T) {
	r, people := largeRig(t, MaxGroupMembers)
	for _, uid := range []string{alice, bob} {
		create := func(members []string) error {
			_, err := r.svc.CreateGroup(verifiedCtx(), uid, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Big", MemberIds: members})
			return err
		}
		if err := create(people[:MaxGroupMembers-1]); err != nil {
			t.Fatalf("%s, %d people: %v", uid, MaxGroupMembers, err)
		}
		wantValidation(t, create(people), "member_ids")
	}
}

// Everyone of a new group is welcomed by its first commit, so one commit takes a whole group and not a device more.
func TestLargeGroups_OneCommitWelcomesAWholeGroup(t *testing.T) {
	r, people := largeRig(t, MaxLargeGroupMembers-1)
	var devs []string
	for i, u := range people {
		devs = append(devs, devOf(u, 1))
		if i < MaxGroupWelcomeDevices-len(people) {
			devs = append(devs, devOf(u, 2))
		}
	}
	req := func(devs []string) *messagingv1.CreateGroupRequest {
		return &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Big", MemberIds: people, MlsInit: mlsChange(alice, 0, devs...)}
	}
	resp, err := r.svc.CreateGroup(verifiedCtx(), alice, req(devs))
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	if n := len(resp.GetGroup().GetMembers()); n != MaxLargeGroupMembers {
		t.Fatalf("members = %d", n)
	}
	_, err = r.svc.CreateGroup(verifiedCtx(), alice, req(append(devs, devOf(people[len(people)-1], 2))))
	wantValidation(t, err, "welcome_device_ids")
}
