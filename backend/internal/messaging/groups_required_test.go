package messaging

import (
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// requiredGroupSpecs: messaging, groups and e2ee_dm on for everyone, e2ee_required for uids only.
func requiredGroupSpecs(uids ...string) []flags.Spec {
	return []flags.Spec{
		{Name: FlagName, Mode: flags.On}, {Name: GroupsFlagName, Mode: flags.On}, {Name: keys.FlagName, Mode: flags.On},
		requiredSpec(flags.Allowlist, uids...),
	}
}

// wantPolicyRefusal checks the FEATURE_E2EE_REQUIRED answer: the encryption-required reason with the policy text, which
// names nobody.
func wantPolicyRefusal(t *testing.T, what string, err error) {
	t.Helper()
	ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ENCRYPTION_REQUIRED)
	if ae != nil && ae.Message != encryptionRequiredByPolicy("").Message {
		t.Errorf("%s: message = %q, want the policy text", what, ae.Message)
	}
}

func TestGroupRequired_PlaintextCreateRefusedForAnyRequiredParticipant(t *testing.T) {
	for _, tc := range []struct {
		name     string
		required []string
	}{
		{"the creator", []string{alice}},
		{"a member", []string{gCarol}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newGroupRig(t, requiredGroupSpecs(tc.required...)...)
			before := len(r.groups.groups)
			_, err := r.svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: groupKey(), Name: "Trip", MemberIds: []string{bob, gCarol}})
			wantPolicyRefusal(t, "plaintext create", err)
			if len(r.groups.groups) != before {
				t.Errorf("groups = %d, want nothing written", len(r.groups.groups))
			}
			// The encrypted create is never refused by the policy.
			if g := r.createEnc(t, bob, gCarol); g.GetEncryption() != messagingv1.GroupEncryption_GROUP_ENCRYPTION_MLS {
				t.Errorf("encrypted create = %+v", g)
			}
		})
	}
}

func TestGroupRequired_PlaintextCreateAllowedWhenNobodyRequired(t *testing.T) {
	r := newGroupRig(t, requiredGroupSpecs(gDan)...)
	if g := r.create(t, bob, gCarol); g.GetEncryption() == messagingv1.GroupEncryption_GROUP_ENCRYPTION_MLS {
		t.Fatalf("group = %+v, want plaintext", g)
	}
}

func TestGroupRequired_PlaintextAddOfRequiredUserRefused(t *testing.T) {
	r := newGroupRig(t, requiredGroupSpecs(gDan)...)
	gid := r.create(t, bob).GetId()
	_, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gDan}})
	wantPolicyRefusal(t, "plaintext add", err)
	if g := r.groups.groups[gid]; g.isMember(gDan) {
		t.Errorf("members = %v, want dan not added", g.Members)
	}
	if _, err := r.svc.AddGroupMembers(verifiedCtx(), alice, &messagingv1.AddGroupMembersRequest{IdempotencyKey: groupKey(), GroupId: gid, MemberIds: []string{gCarol}}); err != nil {
		t.Fatalf("plaintext add of carol (not required): %v", err)
	}
}

// A plaintext group made before the policy reached a member takes no new text (send or edit) once it does; reading,
// unsend and leaving still work, and an encrypted group is unaffected.
func TestGroupRequired_ExistingPlaintextGroupTakesNoNewText(t *testing.T) {
	r := newGroupRig(t, requiredGroupSpecs()...)
	gid := r.create(t, bob, gCarol).GetId()
	sent := r.send(t, bob, gid, "before")
	encGid := r.createEnc(t, bob, gCarol).GetId()

	r.svc.flags = flags.NewRegistry(requiredGroupSpecs(gCarol)...)
	writes := r.groups.writes
	_, err := r.svc.SendGroupMessage(verifiedCtx(), bob, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: "after"})
	wantPolicyRefusal(t, "plaintext send", err)
	_, err = r.svc.EditGroupMessage(verifiedCtx(), bob, &messagingv1.EditGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: sent.GetId(), Text: "edited"})
	wantPolicyRefusal(t, "plaintext edit", err)
	if r.groups.writes != writes {
		t.Errorf("writes = %d, want %d (refusals write nothing)", r.groups.writes, writes)
	}
	if _, err := r.svc.UnsendGroupMessage(verifiedCtx(), bob, &messagingv1.UnsendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: sent.GetId()}); err != nil {
		t.Errorf("unsend: %v", err)
	}
	if _, err := r.svc.SendGroupMessage(verifiedCtx(), bob, encSendReq(encGid, 1)); err != nil {
		t.Errorf("encrypted send: %v", err)
	}
}

// A non-member learns nothing about anyone's cohort: membership is refused first.
func TestGroupRequired_NonMemberGetsNotFoundFirst(t *testing.T) {
	r := newGroupRig(t, requiredGroupSpecs()...)
	gid := r.create(t, bob).GetId()
	r.svc.flags = flags.NewRegistry(requiredGroupSpecs(bob)...)
	_, err := r.svc.SendGroupMessage(verifiedCtx(), gDan, &messagingv1.SendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, Text: "hi"})
	if code, _, _ := reasonOf(t, err); code != connect.CodeNotFound {
		t.Fatalf("non-member send = %v, want NOT_FOUND", err)
	}
}
