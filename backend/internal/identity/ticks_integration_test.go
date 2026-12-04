//go:build integration

package identity_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// TestFirestoreTickGetter_Integration: brand, plusUntil and status are read from users/{uid}; a missing document yields
// no record; more than 100 uids are read across GetAll chunks.
func TestFirestoreTickGetter_Integration(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	sfx := fmt.Sprintf("%d", time.Now().UnixNano())
	until := time.Now().UTC().Add(time.Hour).Truncate(time.Millisecond)
	docs := map[string]map[string]any{
		"brand-" + sfx:     {"status": "ACTIVE", "verified": true},
		"plus-" + sfx:      {"status": "ACTIVE", "verified": false, "plusUntil": until, "plusVerifiedAt": until.Add(-time.Hour)},
		"suspended-" + sfx: {"status": "SUSPENDED", "verified": true, "plusUntil": until},
	}
	for uid, data := range docs {
		if _, err := client.Collection("users").Doc(uid).Set(ctx, data); err != nil {
			t.Fatal(err)
		}
	}
	uids := []string{"brand-" + sfx, "plus-" + sfx, "suspended-" + sfx, "missing-" + sfx}
	for i := range 150 { // pushes the request past one 100-ref chunk
		uids = append(uids, fmt.Sprintf("absent-%s-%d", sfx, i))
	}
	uids = append(uids, "late-brand-"+sfx) // lands in the second chunk
	if _, err := client.Collection("users").Doc("late-brand-"+sfx).Set(ctx, map[string]any{"status": "ACTIVE", "verified": true}); err != nil {
		t.Fatal(err)
	}

	got, err := identity.FirestoreTickGetter(client)(ctx, uids)
	if err != nil {
		t.Fatal(err)
	}
	want := map[string]identity.TickRecord{
		"brand-" + sfx:      {Active: true, Brand: true},
		"plus-" + sfx:       {Active: true, PlusUntil: until},
		"suspended-" + sfx:  {Active: false, Brand: true, PlusUntil: until},
		"late-brand-" + sfx: {Active: true, Brand: true},
	}
	if len(got) != len(want) {
		t.Fatalf("got %d records %v, want %d (missing docs yield none)", len(got), got, len(want))
	}
	for uid, w := range want {
		g, ok := got[uid]
		if !ok {
			t.Errorf("%s: no record", uid)
			continue
		}
		if g.Active != w.Active || g.Brand != w.Brand || !g.PlusUntil.Equal(w.PlusUntil) {
			t.Errorf("%s = %+v, want %+v", uid, g, w)
		}
	}
}

// TestPlusFields_SurviveWholeDocumentRewrite_Integration: billing's plusUntil and plusVerifiedAt are kept by the
// whole-document rewrites (UpdateProfile, ChangeHandle), and a new profile has neither field.
func TestPlusFields_SurviveWholeDocumentRewrite_Integration(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	repo := identity.NewFirestoreRepo(client, graph.NewFirestoreRepo(client))
	sfx := fmt.Sprintf("%d", time.Now().UnixNano())
	uid := "uid-plus-" + sfx
	handle := "plus" + sfx[len(sfx)-8:]
	now := time.Now().UTC().Truncate(time.Millisecond)
	if _, _, err := repo.CreateProfile(ctx, uid, handle, handle, "Plus", "", now, nil); err != nil {
		t.Fatal(err)
	}
	ref := client.Collection("users").Doc(uid)
	snap, err := ref.Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{"plusUntil", "plusVerifiedAt"} {
		if _, err := snap.DataAt(f); err == nil {
			t.Fatalf("CreateProfile wrote %s", f)
		}
	}

	until := now.Add(30 * 24 * time.Hour)
	verifiedAt := now.Add(-time.Minute)
	// Billing's write: field-level, as internal/billing does it.
	if _, err := ref.Update(ctx, []firestore.Update{{Path: "plusUntil", Value: until}, {Path: "plusVerifiedAt", Value: verifiedAt}}); err != nil {
		t.Fatal(err)
	}
	check := func(step string) {
		t.Helper()
		snap, err := ref.Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		for f, w := range map[string]time.Time{"plusUntil": until, "plusVerifiedAt": verifiedAt} {
			v, err := snap.DataAt(f)
			if err != nil {
				t.Fatalf("after %s: %s dropped", step, f)
			}
			if got, _ := v.(time.Time); !got.Equal(w) {
				t.Fatalf("after %s: %s = %v, want %v", step, f, got, w)
			}
		}
	}

	if _, err := repo.UpdateProfile(ctx, uid, func(p *identity.Profile) { p.Bio = "changed" }); err != nil {
		t.Fatal(err)
	}
	check("UpdateProfile")
	if _, _, err := repo.ChangeHandle(ctx, uid, "q"+handle, "q"+handle, now, 0); err != nil {
		t.Fatal(err)
	}
	check("ChangeHandle")
}
