//go:build integration

package main

import (
	"bytes"
	"context"
	"errors"
	"reflect"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// End-to-end emulator test of `opsctl identity brand-verify|brand-unverify`: the real run() flag handling over the real
// identity repo (handle lookup, profile read and the one-field write). Only `verified` changes: billing's plusUntil and
// every other field of users/{uid} are left exactly as they were.
func TestBrandVerify_Integration_OnlyVerifiedChanges(t *testing.T) {
	client, project := backfillTestClient(t)
	ctx := context.Background()
	const uid = "uidBrandIntegrationAbCdEf"
	plusUntil := time.Date(2027, 1, 15, 0, 0, 0, 0, time.UTC)
	seed := map[string]any{
		"handle": "AcmeFoods", "handleLower": "acmefoods", "displayName": "Acme Foods", "status": "ACTIVE",
		"bio": "snacks", "verified": false, "plusUntil": plusUntil, "plusVerifiedAt": time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC),
		"followersCount": int64(12), "createdAt": time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC), "updatedAt": time.Date(2026, 10, 2, 0, 0, 0, 0, time.UTC),
	}
	if _, err := client.Collection("users").Doc(uid).Set(ctx, seed); err != nil {
		t.Fatal(err)
	}
	if _, err := client.Collection("handles").Doc("acmefoods").Set(ctx, map[string]any{"uid": uid, "createdAt": time.Now()}); err != nil {
		t.Fatal(err)
	}
	repo := identity.NewFirestoreRepo(client, graph.NewFirestoreRepo(client))
	runCLI := func(args ...string) (int, string, string) {
		open := func(context.Context, string) (*backends, error) {
			return &backends{profile: repo.GetProfile, brandVerifier: repo, handles: repo, close: func() {}}, nil
		}
		var out, errOut bytes.Buffer
		code := run(ctx, append([]string{"identity"}, args...), strings.NewReader(""), &out, &errOut, open, time.Now)
		return code, out.String(), errOut.String()
	}
	stored := func() map[string]any {
		s, err := client.Collection("users").Doc(uid).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return s.Data()
	}
	want := stored() // the seed as Firestore returns it (timestamps as time.Time in UTC)

	// Without --yes nothing is written.
	if code, out, errOut := runCLI("brand-verify", "--project", project, "--handle", "@AcmeFoods", "--reason", "checked"); code != 0 || !strings.Contains(out, "re-run with --yes") {
		t.Fatalf("preview: code %d, stdout %q, stderr %q", code, out, errOut)
	}
	if got := stored(); !reflect.DeepEqual(got, want) {
		t.Fatalf("preview wrote: %v, want %v", got, want)
	}

	code, out, errOut := runCLI("brand-verify", "--project", project, "--handle", "@AcmeFoods", "--reason", "checked", "--yes")
	if code != 0 || !strings.Contains(out, "wrote=true") {
		t.Fatalf("verify: code %d, stdout %q, stderr %q", code, out, errOut)
	}
	got := stored()
	if got["verified"] != true {
		t.Errorf("verified = %v, want true", got["verified"])
	}
	if pu, _ := got["plusUntil"].(time.Time); !pu.Equal(plusUntil) {
		t.Errorf("plusUntil = %v, want %v", got["plusUntil"], plusUntil)
	}
	want["verified"] = true
	if !reflect.DeepEqual(got, want) {
		t.Errorf("after verify: %v, want only verified changed: %v", got, want)
	}

	// A repeat writes nothing; unverify clears only the flag.
	if code, out, _ := runCLI("brand-verify", "--project", project, "--uid", uid, "--reason", "checked", "--yes"); code != 0 || !strings.Contains(out, "wrote=false") {
		t.Errorf("repeat: code %d, stdout %q", code, out)
	}
	if code, out, errOut := runCLI("brand-unverify", "--project", project, "--uid", uid, "--reason", "test over", "--yes"); code != 0 || !strings.Contains(out, "wrote=true") {
		t.Fatalf("unverify: code %d, stdout %q, stderr %q", code, out, errOut)
	}
	want["verified"] = false
	if got := stored(); !reflect.DeepEqual(got, want) {
		t.Errorf("after unverify: %v, want %v", got, want)
	}

	// A suspended account is refused inside the write's transaction too, and an absent one is never created.
	if _, err := client.Collection("users").Doc(uid).Update(ctx, []firestore.Update{{Path: "status", Value: "SUSPENDED"}}); err != nil {
		t.Fatal(err)
	}
	if changed, err := repo.SetBrandVerified(ctx, uid, true); changed || !errors.Is(err, identity.ErrStatusConflict) {
		t.Errorf("suspended: changed %v, err %v; want ErrStatusConflict", changed, err)
	}
	if changed, err := repo.SetBrandVerified(ctx, "uidNobodyAbCdEfGhIjKl", true); changed || !errors.Is(err, identity.ErrNotFound) {
		t.Errorf("absent: changed %v, err %v; want ErrNotFound", changed, err)
	}
	if _, err := client.Collection("users").Doc("uidNobodyAbCdEfGhIjKl").Get(ctx); err == nil {
		t.Error("an absent account's users doc was created")
	}
}
