//go:build integration

package keys

import (
	"context"
	"errors"
	"testing"
	"time"
)

// The new-device hold on the real repository: Register holds a new id only when a live device exists, the readers skip
// a held device, and Approve releases it only through verify.
func TestRepo_HoldAndApprove(t *testing.T) {
	ctx := context.Background()
	e := newRepoEnv(t)
	uid := uniqueUID()
	until := it0.Add(DeviceHold)
	first, err := e.repo.Register(ctx, uid, Device{ID: dvc(1), SignatureKey: skey(1), HeldUntil: until}, it0)
	if err != nil {
		t.Fatal(err)
	}
	if !first.HeldUntil.IsZero() {
		t.Fatalf("first device held until %v", first.HeldUntil)
	}
	second, err := e.repo.Register(ctx, uid, Device{ID: dvc(2), SignatureKey: skey(2), HeldUntil: until}, it0)
	if err != nil {
		t.Fatal(err)
	}
	if !second.HeldUntil.Equal(until) {
		t.Fatalf("second device held until %v, want %v", second.HeldUntil, until)
	}
	// A refresh of the held id keeps the hold.
	again, err := e.repo.Register(ctx, uid, Device{ID: dvc(2), SignatureKey: skey(2)}, it0.Add(25*time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	if !again.HeldUntil.Equal(until) {
		t.Fatalf("refresh moved the hold: %v", again.HeldUntil)
	}
	if _, _, err := e.repo.Upload(ctx, uid, dvc(2), pkgRange(0, 1), nil, it0); err != nil {
		t.Fatalf("a held device cannot upload: %v", err)
	}
	active, err := e.repo.ActiveDevices(ctx, uid, it0)
	if err != nil {
		t.Fatal(err)
	}
	if len(active) != 1 || active[0].ID != dvc(1) {
		t.Fatalf("active %v", active)
	}
	claimed, err := e.repo.Claim(ctx, uid, dvc(1), it0)
	if err != nil {
		t.Fatal(err)
	}
	if len(claimed) != 0 {
		t.Fatalf("claimed a held device: %v", claimed)
	}

	no := func(_, _ []byte) bool { return false }
	if _, err := e.repo.Approve(ctx, uid, dvc(2), dvc(1), it0, no); !errors.Is(err, ErrBadApproval) {
		t.Fatalf("bad approval: %v", err)
	}
	if _, err := e.repo.Approve(ctx, uid, dvc(2), dvc(9), it0, no); !errors.Is(err, ErrApproverInvalid) {
		t.Fatalf("missing approver: %v", err)
	}
	if _, err := e.repo.Approve(ctx, uid, dvc(9), dvc(1), it0, no); !errors.Is(err, ErrNotFound) {
		t.Fatalf("missing device: %v", err)
	}
	var gotKeys [2][]byte
	yes := func(a, b []byte) bool { gotKeys = [2][]byte{a, b}; return true }
	d, err := e.repo.Approve(ctx, uid, dvc(2), dvc(1), it0, yes)
	if err != nil {
		t.Fatal(err)
	}
	if !d.HeldUntil.IsZero() || string(gotKeys[0]) != string(skey(1)) || string(gotKeys[1]) != string(skey(2)) {
		t.Fatalf("approve: %+v, keys %x / %x", d, gotKeys[0], gotKeys[1])
	}
	active, err = e.repo.ActiveDevices(ctx, uid, it0)
	if err != nil {
		t.Fatal(err)
	}
	if len(active) != 2 {
		t.Fatalf("after approval: %v", active)
	}
	// Not held any more: success without asking verify.
	if _, err := e.repo.Approve(ctx, uid, dvc(2), dvc(1), it0, no); err != nil {
		t.Fatalf("idempotent approve: %v", err)
	}
}
