package identity

import (
	"context"
	"os"
	"path/filepath"
	"regexp"
	"testing"
	"time"
)

func TestHandleDocClaimBy(t *testing.T) {
	now := time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC)
	live := heldHandleDoc("uid-old", now.Add(-time.Hour))
	over := heldHandleDoc("uid-old", now.Add(-HandleReleaseHold-time.Second))
	tests := []struct {
		name string
		doc  handleDoc
		uid  string
		want handleClaim
	}{
		{"owned by caller", handleDoc{UID: "uid-a"}, "uid-a", claimOwn},
		{"owned by another", handleDoc{UID: "uid-b"}, "uid-a", claimTaken},
		{"live hold, another account", live, "uid-a", claimTaken},
		{"live hold, the account that released it", live, "uid-old", claimOwn},
		{"hold over, another account", over, "uid-a", claimFree},
		{"hold over, the account that released it", over, "uid-old", claimOwn},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := tt.doc.claimBy(tt.uid, now); got != tt.want {
				t.Fatalf("claimBy = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestHeldHandleDoc_StoresNoUID(t *testing.T) {
	now := time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC)
	d := heldHandleDoc("uid-old", now)
	if d.UID != "" {
		t.Fatalf("held doc uid = %q, want empty (only the hash is kept)", d.UID)
	}
	if d.HeldFor == "" || d.HeldFor == "uid-old" {
		t.Fatalf("heldFor = %q, want the uid's hash", d.HeldFor)
	}
	if d.ExpireAt == nil || !d.ExpireAt.Equal(now.Add(14*24*time.Hour)) {
		t.Fatalf("expireAt = %v, want now + 14 days", d.ExpireAt)
	}
	if !d.heldAt(now) || d.heldAt(*d.ExpireAt) {
		t.Fatal("hold must be in force until expireAt and over at expireAt")
	}
}

func TestDeletedHandleDoc_NobodyReclaims(t *testing.T) {
	now := time.Date(2026, 12, 14, 12, 0, 0, 0, time.UTC)
	d := deletedHandleDoc(now)
	if d.UID != "" || !d.held() {
		t.Fatalf("deleted hold = %+v, want a held document with no uid", d)
	}
	if d.ExpireAt == nil || !d.ExpireAt.Equal(now.Add(DeletedHandleHold)) || DeletedHandleHold != 14*24*time.Hour {
		t.Fatalf("expireAt = %v, want now + 14 days", d.ExpireAt)
	}
	for _, uid := range []string{"uid-a", "uid-deleted", deletedAccountHeldFor} {
		if got := d.claimBy(uid, now.Add(time.Hour)); got != claimTaken {
			t.Errorf("claimBy(%q) during the hold = %v, want claimTaken", uid, got)
		}
		if got := d.claimBy(uid, *d.ExpireAt); got != claimFree {
			t.Errorf("claimBy(%q) after the hold = %v, want claimFree", uid, got)
		}
	}
}

func TestHeldBy_LegacyHashStillReclaims(t *testing.T) {
	legacy := handleDoc{HeldFor: legacyHeldForKey("uid-old")}
	if !heldBy(legacy.HeldFor, "uid-old") {
		t.Error("a hold written with the unkeyed hash no longer names its owner")
	}
	if heldBy(legacy.HeldFor, "uid-other") || heldBy("", "uid-old") || heldBy(deletedAccountHeldFor, "uid-old") {
		t.Error("heldBy matched an account that does not own the hold")
	}
}

func TestCheckHandleAvailability_HeldHandleIsTaken(t *testing.T) {
	repo := newFakeRepo()
	repo.handles["oldname"] = HeldHandleOwner
	svc := newTestService(repo)
	available, reason, err := svc.CheckHandleAvailability(context.Background(), "OldName")
	if err != nil || available || reason != "" {
		t.Fatalf("got (%v, %q, %v), want taken", available, reason, err)
	}
	if svc.cache.GetHandleFree("oldname") {
		t.Fatal("a held handle must not be cached as free")
	}
}

func TestGetProfile_HeldHandleIsNotFound(t *testing.T) {
	repo := newFakeRepo()
	repo.handles["oldname"] = HeldHandleOwner
	svc := newTestService(repo)
	_, err := svc.GetProfile(context.Background(), "caller", ProfileTarget{Handle: "oldname"})
	assertNotFound(t, err)
	if svc.cache.GetHandleFree("oldname") {
		t.Fatal("a held handle must not be cached as free")
	}
}

func TestResolveHandles_HeldHandleResolvesToNobody(t *testing.T) {
	repo := newFakeRepo()
	repo.handles["oldname"] = HeldHandleOwner
	repo.handles["alice"] = "uid-1"
	svc := newTestService(repo)
	got, err := svc.ResolveHandles(context.Background(), []string{"oldname", "alice"})
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := got["oldname"]; ok || got["alice"] != "uid-1" {
		t.Fatalf("ResolveHandles = %v, want only alice", got)
	}
	if svc.cache.GetHandleFree("oldname") {
		t.Fatal("a held handle must not be cached as free")
	}
	if _, ok := svc.cache.GetHandleUID("oldname"); ok {
		t.Fatal("a held handle must not be cached with an owner")
	}
}

func TestSuggestHandles_SkipsHeldHandles(t *testing.T) {
	candidates := handleCandidates("alice", handleFormatIssue)
	if len(candidates) == 0 {
		t.Fatal("no candidates")
	}
	repo := newFakeRepo()
	repo.handles[candidates[0]] = HeldHandleOwner
	svc := newTestService(repo)
	got, err := svc.SuggestHandles(context.Background(), "alice")
	if err != nil {
		t.Fatal(err)
	}
	for _, h := range got {
		if h == candidates[0] {
			t.Fatalf("suggested held handle %q", h)
		}
	}
	if _, ok := svc.cache.GetHandleUID(candidates[0]); ok {
		t.Fatal("a held handle must not be cached with an owner")
	}
}

// The handles TTL policy is what removes holds once they are over; keep Terraform and the code's field in step.
func TestHandleHoldTTLPolicyIsInTerraform(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "firestore", "variables.tf"))
	if err != nil {
		t.Fatal(err)
	}
	m := regexp.MustCompile(`(?s)handles_expire_at\s*=\s*\{\s*collection\s*=\s*"([^"]+)"\s*field\s*=\s*"([^"]+)"\s*\}`).FindSubmatch(raw)
	if m == nil {
		t.Fatal("variables.tf has no handles_expire_at entry in ttl_fields")
	}
	if string(m[1]) != handlesCollection || string(m[2]) != "expireAt" {
		t.Fatalf("handles_expire_at = %s.%s, want %s.expireAt", m[1], m[2], handlesCollection)
	}
}

func TestCooldownText(t *testing.T) {
	for d, want := range map[time.Duration]string{
		7 * 24 * time.Hour: "7 days",
		24 * time.Hour:     "day",
		36 * time.Hour:     "day",
		3 * time.Hour:      "3 hours",
		time.Minute:        "hour",
	} {
		if got := cooldownText(d); got != want {
			t.Errorf("cooldownText(%v) = %q, want %q", d, got, want)
		}
	}
}
