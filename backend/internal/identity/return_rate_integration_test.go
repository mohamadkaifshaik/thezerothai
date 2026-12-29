//go:build integration

package identity_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// TestScanReturnCohort_Integration: the window is [from, to), pages follow (createdAt, id) without a gap or a repeat, and a
// row carries the newest use over all of an account's sessions, an ended one included.
func TestScanReturnCohort_Integration(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	repo := identity.NewFirestoreRepo(client, graph.NewFirestoreRepo(client))
	from := time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC)
	to := from.Add(30 * 24 * time.Hour)
	session := func(seen time.Time, ended bool) map[string]any {
		return map[string]any{"signedInAt": from, "lastSeenAt": seen, "ended": ended}
	}
	docs := map[string]map[string]any{
		"early":     {"status": "ACTIVE", "createdAt": from.Add(-time.Second)},
		"a":         {"status": "ACTIVE", "createdAt": from, "sessions": []any{session(from.Add(48*time.Hour), false), session(from.Add(40*24*time.Hour), true)}},
		"b":         {"status": "ACTIVE", "createdAt": from}, // the same moment: the id breaks the tie
		"suspended": {"status": "SUSPENDED", "createdAt": from.Add(time.Hour)},
		"late":      {"status": "ACTIVE", "createdAt": to},
	}
	for uid, data := range docs {
		if _, err := client.Collection("users").Doc(uid).Set(ctx, data); err != nil {
			t.Fatal(err)
		}
	}
	var got []identity.ReturnCohortRow
	var after *identity.ReturnCohortRow
	for {
		page, err := repo.ScanReturnCohort(ctx, from, to, after, 2)
		if err != nil {
			t.Fatal(err)
		}
		got = append(got, page...)
		if len(page) < 2 {
			break
		}
		after = &page[len(page)-1]
	}
	var ids []string
	for _, r := range got {
		ids = append(ids, r.UID)
	}
	if fmt.Sprint(ids) != "[a b suspended]" {
		t.Fatalf("scanned %v, want [a b suspended]", ids)
	}
	if !got[0].Active || !got[0].LastSeenAt.Equal(from.Add(40*24*time.Hour)) || !got[0].Returned() {
		t.Errorf("a = %+v; want active and seen on day 40", got[0])
	}
	if !got[1].LastSeenAt.IsZero() || got[1].Returned() {
		t.Errorf("b = %+v; want never seen", got[1])
	}
	if got[2].Active {
		t.Errorf("suspended = %+v; want not active", got[2])
	}
	if _, err := repo.ScanReturnCohort(ctx, from, to, nil, identity.ReturnCohortPage+1); err == nil {
		t.Error("a page over the bound was accepted")
	}
}
