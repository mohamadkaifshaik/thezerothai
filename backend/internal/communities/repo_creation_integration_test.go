//go:build integration

package communities

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
)

// TestCreate_GapIsExactAndRecordsLastCreatedAt: every create records lastCreatedAt on the memberships doc (new and existing), a
// second create inside MinGap is CreatedRecentlyError and writes nothing, and MinGap 0 (allowlist, or a creator) ignores it.
func TestCreate_GapIsExactAndRecordsLastCreatedAt(t *testing.T) {
	e := newEnv(t, 100)
	ctx := context.Background()
	params := func(n int, id string, gap time.Duration) CreateParams {
		return CreateParams{
			UID: "owner", ID: id, IdemKey: idempotency.Key("owner", rpcCreateCommunity, key(n)), RequestHash: "h" + key(n),
			Name: "Club " + id, MaxOwned: 5, MaxJoined: 50, MinGap: gap,
		}
	}
	first := e.node.Generate()
	if _, err := e.repo.Create(ctx, params(1, first, CreateGap)); err != nil {
		t.Fatal(err)
	}
	ms, err := e.repo.Memberships(ctx, "owner")
	if err != nil || ms.LastCreatedAt.IsZero() || time.Since(ms.LastCreatedAt) > time.Minute {
		t.Fatalf("after the first create: lastCreatedAt = %v, %v", ms.LastCreatedAt, err)
	}
	firstAt := ms.LastCreatedAt

	_, err = e.repo.Create(ctx, params(2, e.node.Generate(), CreateGap))
	var cr *CreatedRecentlyError
	if !errors.As(err, &cr) || !cr.Until.Equal(firstAt.Add(CreateGap)) {
		t.Fatalf("second create inside the gap = %v, want CreatedRecentlyError until %v", err, firstAt.Add(CreateGap))
	}
	if docs, _ := e.client.Collection("communities").Documents(ctx).GetAll(); len(docs) != 1 {
		t.Errorf("communities after a refused create = %d, want 1", len(docs))
	}

	if _, err := e.repo.Create(ctx, params(3, e.node.Generate(), 0)); err != nil {
		t.Fatalf("MinGap 0 inside the gap: %v", err)
	}
	ms, _ = e.repo.Memberships(ctx, "owner")
	if len(ms.Owned) != 2 || !ms.LastCreatedAt.After(firstAt) {
		t.Errorf("after a create on the existing doc: owned %d, lastCreatedAt %v (first %v)", len(ms.Owned), ms.LastCreatedAt, firstAt)
	}
}

// TestCreate_StoresVisibility: PRIVATE is stored as asked and reads back private; anything else stores PUBLIC.
func TestCreate_StoresVisibility(t *testing.T) {
	e := newEnv(t, 100)
	ctx := context.Background()
	for n, v := range []string{VisibilityPrivate, VisibilityPublic, ""} {
		id := e.node.Generate()
		_, err := e.repo.Create(ctx, CreateParams{
			UID: "owner", ID: id, IdemKey: idempotency.Key("owner", rpcCreateCommunity, key(10+n)), RequestHash: "h" + key(10+n),
			Name: "Club " + id, MaxOwned: 5, MaxJoined: 50, Visibility: v,
		})
		if err != nil {
			t.Fatal(err)
		}
		c, err := e.repo.Get(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		if want := v == VisibilityPrivate; c.Private() != want || (c.Visibility != VisibilityPrivate && c.Visibility != VisibilityPublic) {
			t.Errorf("visibility %q: stored %q, private %v", v, c.Visibility, c.Private())
		}
	}
}
