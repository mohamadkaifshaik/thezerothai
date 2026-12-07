//go:build integration

package integration

import (
	"bytes"
	"context"
	"encoding/json"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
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

// TestHiddenLifecycle_ScrubsTheDeletedAuthor: when author B deletes the account, the explore_hidden step deletes B's own
// records and then, through the collection-group query on authorId, every other user's record of B's posts (A's p1, p2;
// D's p4), keeping the records of other authors' posts (A's p3); a re-run is a no-op.
func TestHiddenLifecycle_ScrubsTheDeletedAuthor(t *testing.T) {
	client := newClient(t)
	ctx := context.Background()
	hidden := search.NewFirestoreHiddenStore(client)
	const a, b, c, d = "scrub-a", "scrub-b", "scrub-c", "scrub-d"
	seed := []struct {
		owner, author string
		post          int
	}{
		{a, b, 8001}, {a, b, 8002}, {a, c, 8003}, {d, b, 8004}, {b, c, 8005}, {b, c, 8006},
	}
	for i, s := range seed {
		h := search.HiddenPost{PostID: pid(s.post), AuthorID: s.author, CreatedAt: base.Add(time.Duration(i) * time.Second)}
		if err := hidden.Add(ctx, s.owner, h); err != nil {
			t.Fatal(err)
		}
	}
	left := func(uid string) []string {
		docs, err := client.Collection("users").Doc(uid).Collection("exploreHidden").Documents(ctx).GetAll()
		if err != nil {
			t.Fatal(err)
		}
		var ids []string
		for _, s := range docs {
			ids = append(ids, s.Ref.ID)
		}
		return ids
	}

	step := search.NewHiddenEraser(search.NewHiddenLifecycleStore(client))
	cp, done, err := step.PurgeUser(ctx, b, search.HiddenCheckpoint{})
	if err != nil || !done || cp.Deleted != 2 || cp.Authored != 3 {
		t.Fatalf("cp %+v done %v err %v", cp, done, err)
	}
	if got := left(b); len(got) != 0 {
		t.Errorf("B's own records left: %v", got)
	}
	if got := left(a); len(got) != 1 || got[0] != pid(8003) {
		t.Errorf("A's records = %v, want only %s (another author's post)", got, pid(8003))
	}
	if got := left(d); len(got) != 0 {
		t.Errorf("D's records of B's post left: %v", got)
	}
	// No record anywhere still names B.
	rest, err := client.CollectionGroup("exploreHidden").Where("authorId", "==", b).Documents(ctx).GetAll()
	if err != nil || len(rest) != 0 {
		t.Fatalf("records naming B after the step: %d (err %v)", len(rest), err)
	}
	if again, done, err := step.PurgeUser(ctx, b, search.HiddenCheckpoint{}); err != nil || !done || again.Deleted != 0 || again.Authored != 0 {
		t.Fatalf("re-run: %+v done %v err %v", again, done, err)
	}
}

// TestHiddenLifecycle_ExportCrossesPages: 520 records (pairs sharing a createdAt, so the __name__ tiebreak matters) make
// the 500-row export page run StartAfter(createdAt, docRef) against the emulator, both through WriteSection and through
// ExportHiddenPage with a small page: newest first (createdAt desc, then id desc), no duplicates, none missing.
func TestHiddenLifecycle_ExportCrossesPages(t *testing.T) {
	client := newClient(t)
	ctx := context.Background()
	hidden := search.NewFirestoreHiddenStore(client)
	life := search.NewHiddenLifecycleStore(client)
	const uid, n = "lc-pages", 520
	for i := range n {
		h := search.HiddenPost{PostID: pid(9000 + i), AuthorID: "a", CreatedAt: base.Add(time.Duration(i/2) * time.Second)}
		if err := hidden.Add(ctx, uid, h); err != nil {
			t.Fatal(err)
		}
	}
	// Newest first: the larger i is newer (or ties with its pair and has the larger id).
	want := make([]string, n)
	for i := range n {
		want[i] = pid(9000 + n - 1 - i)
	}
	check := func(name string, got []string) {
		t.Helper()
		seen := map[string]bool{}
		for _, id := range got {
			if seen[id] {
				t.Fatalf("%s: %s exported twice", name, id)
			}
			seen[id] = true
		}
		if len(got) != n {
			t.Fatalf("%s: %d rows, want %d", name, len(got), n)
		}
		for i := range got {
			if got[i] != want[i] {
				t.Fatalf("%s: row %d = %s, want %s (newest first)", name, i, got[i], want[i])
			}
		}
	}

	var buf bytes.Buffer
	if err := search.NewHiddenExporter(life).WriteSection(ctx, uid, &buf); err != nil {
		t.Fatal(err)
	}
	var doc struct {
		ExploreHidden []struct{ PostID string } `json:"exploreHidden"`
	}
	if err := json.Unmarshal(buf.Bytes(), &doc); err != nil {
		t.Fatalf("export is not valid JSON: %v", err)
	}
	var got []string
	for _, r := range doc.ExploreHidden {
		got = append(got, r.PostID)
	}
	check("WriteSection", got)

	got = nil
	var after *posts.Position
	for pages := 0; ; pages++ {
		page, err := life.ExportHiddenPage(ctx, uid, after, 7)
		if err != nil {
			t.Fatal(err)
		}
		for _, h := range page {
			got = append(got, h.PostID)
		}
		if len(page) < 7 {
			break
		}
		last := page[len(page)-1]
		after = &posts.Position{CreatedAt: last.CreatedAt, ID: last.PostID}
		if pages > n {
			t.Fatal("the export never ends")
		}
	}
	check("ExportHiddenPage(7)", got)
}
