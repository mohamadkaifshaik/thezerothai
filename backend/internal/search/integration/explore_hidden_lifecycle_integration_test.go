//go:build integration

package integration

import (
	"bytes"
	"context"
	"encoding/json"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/search"
)

// TestHiddenLifecycle_EraseAndExport runs the explore_hidden step and export over the emulator: 401 records need two
// batches (400 + 1), a re-run is a no-op, another user's records survive, and the export is newest first across pages.
func TestHiddenLifecycle_EraseAndExport(t *testing.T) {
	client := newClient(t)
	ctx := context.Background()
	hidden := search.NewFirestoreHiddenStore(client)
	life := search.NewHiddenLifecycleStore(client)
	const n = 401
	for i := range n {
		h := search.HiddenPost{PostID: pid(7000 + i), AuthorID: "a", CreatedAt: base.Add(time.Duration(i) * time.Second)}
		if err := hidden.Add(ctx, "lc-u", h); err != nil {
			t.Fatal(err)
		}
	}
	if err := hidden.Add(ctx, "lc-keep", search.HiddenPost{PostID: pid(1), AuthorID: "b", CreatedAt: base}); err != nil {
		t.Fatal(err)
	}

	var buf bytes.Buffer
	if err := search.NewHiddenExporter(life).WriteSection(ctx, "lc-u", &buf); err != nil {
		t.Fatal(err)
	}
	var doc struct {
		ExploreHidden []struct {
			PostID    string
			CreatedAt time.Time
		} `json:"exploreHidden"`
	}
	if err := json.Unmarshal(buf.Bytes(), &doc); err != nil {
		t.Fatalf("export is not valid JSON: %v", err)
	}
	if len(doc.ExploreHidden) != n || doc.ExploreHidden[0].PostID != pid(7000+n-1) || doc.ExploreHidden[n-1].PostID != pid(7000) {
		t.Fatalf("export rows = %d, want %d newest first", len(doc.ExploreHidden), n)
	}

	if bytes.Contains(buf.Bytes(), []byte("authorId")) {
		t.Fatal("the export carries authorId")
	}

	left := func(uid string) int {
		docs, err := client.Collection("users").Doc(uid).Collection("exploreHidden").Documents(ctx).GetAll()
		if err != nil {
			t.Fatal(err)
		}
		return len(docs)
	}
	step := search.NewHiddenEraser(life)
	cp, done, err := step.PurgeUser(ctx, "lc-u", search.HiddenCheckpoint{})
	if err != nil || done || cp.Deleted != 400 || left("lc-u") != 1 {
		t.Fatalf("page 1: cp %+v done %v err %v left %d", cp, done, err, left("lc-u"))
	}
	cp, done, err = step.PurgeUser(ctx, "lc-u", cp)
	if err != nil || !done || cp.Deleted != n || left("lc-u") != 0 {
		t.Fatalf("page 2: cp %+v done %v err %v left %d", cp, done, err, left("lc-u"))
	}
	if again, done, err := step.PurgeUser(ctx, "lc-u", search.HiddenCheckpoint{}); err != nil || !done || again.Deleted != 0 {
		t.Fatalf("re-run: %+v done %v err %v", again, done, err)
	}
	if left("lc-keep") != 1 {
		t.Fatal("another user's record was deleted")
	}
	buf.Reset()
	if err := search.NewHiddenExporter(life).WriteSection(ctx, "lc-u", &buf); err != nil || buf.String() != "{\"exploreHidden\":[]}\n" {
		t.Fatalf("empty export = %q err %v", buf.String(), err)
	}
}
