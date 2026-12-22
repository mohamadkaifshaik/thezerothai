//go:build integration

package messaging

import (
	"context"
	"slices"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// Audit P0 (PR 1.2) on the emulator: a removed key device leaves every encrypted group of its user and blocks sends
// until a member commits its removal; plaintext groups are not written; a retry writes nothing.
func TestRemoveGroupDevice_Firestore(t *testing.T) {
	e, svc := groupIT(t)
	ctx := verifiedCtx()
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Secret", MemberIds: []string{bob},
		MlsInit: mlsChange(alice, 0, devOf(bob, 1), devOf(alice, 2))})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	gid := created.GetGroup().GetId()
	e.tick(time.Second)
	plain, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(2), Name: "Plain", MemberIds: []string{bob}})
	if err != nil {
		t.Fatalf("CreateGroup plain: %v", err)
	}
	plainBefore, _, err := e.repo.GetGroup(context.Background(), plain.GetGroup().GetId())
	if err != nil {
		t.Fatal(err)
	}

	n, err := e.repo.RemoveGroupDevice(context.Background(), bob, devOf(bob, 1))
	if err != nil || n != 1 {
		t.Fatalf("RemoveGroupDevice = %d, %v; want 1 group", n, err)
	}
	g, _, err := e.repo.GetGroup(context.Background(), gid)
	if err != nil {
		t.Fatal(err)
	}
	if slices.Contains(g.Devices[bob], devOf(bob, 1)) || !slices.Contains(g.PendingDevices, devOf(bob, 1)) || !g.isMember(bob) {
		t.Fatalf("group = devices %v, pending %v; want bob's device pending and bob still a member", g.Devices, g.PendingDevices)
	}
	plainAfter, _, err := e.repo.GetGroup(context.Background(), plain.GetGroup().GetId())
	if err != nil || !plainAfter.UpdatedAt.Equal(plainBefore.UpdatedAt) {
		t.Fatalf("the plaintext group was written: %v", err)
	}
	if again, err := e.repo.RemoveGroupDevice(context.Background(), bob, devOf(bob, 1)); err != nil || again != 0 {
		t.Fatalf("retry = %d, %v; want 0 groups", again, err)
	}

	// No one sends to a tree that still holds the removed device...
	if _, err := svc.SendGroupMessage(ctx, alice, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(3), GroupId: gid, Ciphertext: []byte("ct"), ReportCommitment: itCommitment, MlsGeneration: 1, MlsEpoch: 1}); err == nil {
		t.Fatal("a send with the removed device still in the tree went through")
	}
	// ...until a member commits its removal.
	if _, err := svc.CommitGroup(ctx, alice, &messagingv1.CommitGroupRequest{IdempotencyKey: skey(4), GroupId: gid, MlsGeneration: 1, MlsEpoch: 1, Change: mlsChange(alice, 1), RemovedDeviceIds: []string{devOf(bob, 1)}}); err != nil {
		t.Fatalf("commit: %v", err)
	}
	e.tick(time.Second)
	if _, err := svc.SendGroupMessage(ctx, alice, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(5), GroupId: gid, Ciphertext: []byte("ct"), ReportCommitment: itCommitment, MlsGeneration: 1, MlsEpoch: 2}); err != nil {
		t.Fatalf("send after the removal commit: %v", err)
	}
}
