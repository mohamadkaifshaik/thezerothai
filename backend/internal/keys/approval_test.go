package keys

import (
	"context"
	"crypto/ed25519"
	"encoding/hex"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	keysv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1"
)

// The new-device hold (audit P1-14, owner decision 2026-12-13): a device registered while the user already has a live
// one is held for DeviceHold, or until another of the user's devices signs an approval.

const (
	devA1 = "device-alice-0000001"
	devA2 = "device-alice-0000002"
	devA3 = "device-alice-0000003"
)

// TestDeviceApprovalMessage_MatchesTheEngine pins the bytes crypto/dzmls/tests/approval.rs pins: change both together.
func TestDeviceApprovalMessage_MatchesTheEngine(t *testing.T) {
	approver, approved := "device-approver-0001", "device-approved-0002"
	key := make([]byte, 32)
	for i := range key {
		key[i] = 0xab
	}
	got := hex.EncodeToString(DeviceApprovalMessage(approver, approved, key))
	want := hex.EncodeToString([]byte("dzeroth/device-approval/v1")) + "00" +
		"14" + hex.EncodeToString([]byte(approver)) + "14" + hex.EncodeToString([]byte(approved)) + strings.Repeat("ab", 32)
	if got != want {
		t.Fatalf("approval bytes\n got %s\nwant %s", got, want)
	}
}

type holdRig struct {
	svc  Service
	repo *fakeRepo
	clk  *fakeClock
	keys map[string]ed25519.PrivateKey
}

// newHoldRig: alice and bob have the e2ee flag on and alice the hold flag when aliceHold; nobody is refused, and
// alice and bob share an encrypted conversation.
func newHoldRig(t *testing.T, aliceHold bool) *holdRig {
	t.Helper()
	hold := map[string]bool{uidA: aliceHold}
	r := &holdRig{repo: newFakeRepo(), clk: &fakeClock{t: t0}, keys: map[string]ed25519.PrivateKey{}}
	perm := &fakePermission{refuse: map[string]error{}, shares: map[string]bool{uidA: true, uidBob: true}}
	r.svc = New(Deps{Repo: r.repo, Now: r.clk.now, Permission: perm, ConversationID: fakeConvID,
		Flags: fakeFlags{on: map[string]bool{uidA: true, uidBob: true}, hold: hold}})
	return r
}

func (r *holdRig) register(t *testing.T, uid, id string) Device {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	r.keys[id] = priv
	d, err := r.svc.Register(context.Background(), uid, id, pub)
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := r.svc.Upload(context.Background(), uid, id, [][]byte{[]byte("kp-" + id)}, nil); err != nil {
		t.Fatal(err)
	}
	return d
}

func (r *holdRig) approval(approver, approved string) []byte {
	pub := r.keys[approved].Public().(ed25519.PublicKey)
	return ed25519.Sign(r.keys[approver], DeviceApprovalMessage(approver, approved, pub))
}

func devIDs(ds []Device) []string {
	out := make([]string, 0, len(ds))
	for _, d := range ds {
		out = append(out, d.ID)
	}
	return out
}

func claimedIDs(cs []Claimed) []string {
	out := make([]string, 0, len(cs))
	for _, c := range cs {
		out = append(out, c.DeviceID)
	}
	return out
}

func equalIDs(a, b []string) bool { return strings.Join(a, ",") == strings.Join(b, ",") }

func TestHold_FirstDeviceIsNeverHeld_SecondIsFor24Hours(t *testing.T) {
	r := newHoldRig(t, true)
	if d := r.register(t, uidA, devA1); !d.HeldUntil.IsZero() {
		t.Fatalf("first device held until %v", d.HeldUntil)
	}
	d := r.register(t, uidA, devA2)
	if !d.HeldUntil.Equal(t0.Add(DeviceHold)) {
		t.Fatalf("second device held until %v, want %v", d.HeldUntil, t0.Add(DeviceHold))
	}
	mine, err := r.svc.ListMine(context.Background(), uidA)
	if err != nil {
		t.Fatal(err)
	}
	if len(mine) != 2 || !mine[0].HeldUntil.IsZero() || !mine[1].HeldUntil.Equal(t0.Add(DeviceHold)) {
		t.Fatalf("ListMine = %+v", mine)
	}
}

func TestHold_FlagOffHoldsNothing(t *testing.T) {
	r := newHoldRig(t, false)
	r.register(t, uidA, devA1)
	if d := r.register(t, uidA, devA2); !d.HeldUntil.IsZero() {
		t.Fatalf("held with the flag off: %v", d.HeldUntil)
	}
}

func TestHold_AHeldDeviceIsInNoLookupClaimOrWelcomeTarget(t *testing.T) {
	ctx := context.Background()
	r := newHoldRig(t, true)
	r.register(t, uidA, devA1)
	r.register(t, uidA, devA2)
	r.register(t, uidBob, devB1)

	// Bob (a shared encrypted conversation: every registered device) and alice herself.
	got, err := r.svc.GetDevices(ctx, uidBob, []string{uidA})
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(devIDs(got[uidA]), []string{devA1}) {
		t.Fatalf("bob sees %v", devIDs(got[uidA]))
	}
	got, err = r.svc.GetDevices(ctx, uidA, []string{uidA})
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(devIDs(got[uidA]), []string{devA1}) {
		t.Fatalf("alice sees %v", devIDs(got[uidA]))
	}
	claimed, _, err := r.svc.Claim(ctx, uidBob, uidA, "")
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(claimedIDs(claimed), []string{devA1}) {
		t.Fatalf("bob claims %v", claimedIDs(claimed))
	}
	self, _, err := r.svc.Claim(ctx, uidA, uidA, devA1)
	if err != nil {
		t.Fatal(err)
	}
	if len(self) != 0 {
		t.Fatalf("alice's own claim reaches %v", claimedIDs(self))
	}
	active, err := r.svc.(DeviceDirectory).ActiveDeviceIDs(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(active, []string{devA1}) {
		t.Fatalf("welcome targets %v", active)
	}
	// Still a registered device of alice's: it can upload and list its welcomes.
	all, err := r.svc.(DeviceDirectory).DeviceIDs(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(all, []string{devA1, devA2}) {
		t.Fatalf("registered %v", all)
	}

	// 24 hours on, the hold is over.
	r.clk.t = t0.Add(DeviceHold)
	active, err = r.svc.(DeviceDirectory).ActiveDeviceIDs(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(active, []string{devA1, devA2}) {
		t.Fatalf("after the hold: %v", active)
	}
	mine, err := r.svc.ListMine(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if !mine[1].HeldUntil.IsZero() {
		t.Fatalf("an ended hold is still on the wire: %v", mine[1].HeldUntil)
	}
}

func TestHold_ApproveReleasesAtOnce(t *testing.T) {
	ctx := context.Background()
	r := newHoldRig(t, true)
	r.register(t, uidA, devA1)
	r.register(t, uidA, devA2)
	d, err := r.svc.Approve(ctx, uidA, devA2, devA1, r.approval(devA1, devA2))
	if err != nil {
		t.Fatal(err)
	}
	if !d.HeldUntil.IsZero() {
		t.Fatalf("still held: %v", d.HeldUntil)
	}
	active, err := r.svc.(DeviceDirectory).ActiveDeviceIDs(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if !equalIDs(active, []string{devA1, devA2}) {
		t.Fatalf("after approval: %v", active)
	}
	// Idempotent: approving again (even with a garbage signature) changes nothing.
	if _, err := r.svc.Approve(ctx, uidA, devA2, devA1, make([]byte, 64)); err != nil {
		t.Fatalf("second approve: %v", err)
	}
}

func TestHold_ApproveRefusals(t *testing.T) {
	ctx := context.Background()
	r := newHoldRig(t, true)
	r.register(t, uidA, devA1)
	r.register(t, uidA, devA2)
	r.register(t, uidA, devA3)

	// A stolen sign-in has no existing device's private key: a signature by the held device itself, or by another held
	// device, does not release it.
	wantValidation(t, func() error {
		_, err := r.svc.Approve(ctx, uidA, devA2, devA1, r.approval(devA3, devA2))
		return err
	}(), "signature")
	wantValidation(t, func() error {
		_, err := r.svc.Approve(ctx, uidA, devA2, devA3, r.approval(devA3, devA2))
		return err
	}(), "approver_device_id")
	wantValidation(t, func() error {
		_, err := r.svc.Approve(ctx, uidA, devA2, devA2, r.approval(devA1, devA2))
		return err
	}(), "approver_device_id")
	// A signature over another device's key does not transfer.
	wantValidation(t, func() error {
		_, err := r.svc.Approve(ctx, uidA, devA3, devA1, r.approval(devA1, devA2))
		return err
	}(), "signature")
	wantValidation(t, func() error {
		_, err := r.svc.Approve(ctx, uidA, devA2, devA1, make([]byte, 63))
		return err
	}(), "signature")
	_, err := r.svc.Approve(ctx, uidA, "device-unknown-00000001", devA1, make([]byte, 64))
	wantErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
	// An approver unseen for 30 days cannot approve.
	const devA4 = "device-alice-0000004"
	r.clk.t = t0.Add(InactiveAfter - time.Hour)
	r.register(t, uidA, devA4)
	r.clk.t = t0.Add(InactiveAfter)
	_, err = r.svc.Approve(ctx, uidA, devA4, devA1, r.approval(devA1, devA4))
	wantValidation(t, err, "approver_device_id")
	mine, err := r.svc.ListMine(ctx, uidA)
	if err != nil {
		t.Fatal(err)
	}
	if mine[3].ID != devA4 || mine[3].HeldUntil.IsZero() {
		t.Fatalf("the device was released: %+v", mine[3])
	}
}

func TestServer_ApproveNeedsTheHoldFlag(t *testing.T) {
	svc := &fakeService{}
	s := NewServer(fakeFlags{on: map[string]bool{srvCaller: true}}, svc)
	_, err := s.ApproveKeyDevice(srvCtx(srvCaller), connect.NewRequest(&keysv1.ApproveKeyDeviceRequest{
		IdempotencyKey: srvKey, DeviceId: srvDevice, ApproverDeviceId: srvDevice + "x", Signature: make([]byte, 64)}))
	wantErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "feature", DeviceHoldFlag)
	if len(svc.calls) != 0 {
		t.Fatalf("reached the service: %v", svc.calls)
	}
}

func TestServer_HeldUntilOnTheWire(t *testing.T) {
	until := t0.Add(DeviceHold)
	if got := toKeyDevice(Device{ID: srvDevice, HeldUntil: until}).GetHeldUntil().AsTime(); !got.Equal(until) {
		t.Fatalf("held_until %v", got)
	}
	if toKeyDevice(Device{ID: srvDevice}).HeldUntil != nil {
		t.Fatal("held_until set for a device that is not held")
	}
}
