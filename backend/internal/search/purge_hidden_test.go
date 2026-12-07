package search

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// fakeHiddenLife is an in-memory HiddenLifecycleStore: rows newest first, per uid, with the real page sizes. authorOf
// maps a post id to its author (absent = an author no test deletes).
type fakeHiddenLife struct {
	rows          map[string][]ExportedHidden
	authorOf      map[string]string
	batches       []int // deleted count per PurgeHiddenPage call
	authorBatches []int // deleted count per PurgeAuthorHiddenPage call
	err           error
	authorErr     error
}

func (f *fakeHiddenLife) PurgeAuthorHiddenPage(_ context.Context, author string) (int, error) {
	if f.err != nil {
		return 0, f.err
	}
	if f.authorErr != nil {
		return 0, f.authorErr
	}
	owners := make([]string, 0, len(f.rows))
	for o := range f.rows {
		owners = append(owners, o)
	}
	sort.Strings(owners)
	n := 0
	for _, o := range owners {
		kept := f.rows[o][:0:0]
		for _, r := range f.rows[o] {
			if n < hiddenPurgePage && f.authorOf[r.PostID] == author {
				n++
				continue
			}
			kept = append(kept, r)
		}
		f.rows[o] = kept
	}
	f.authorBatches = append(f.authorBatches, n)
	return n, nil
}

func (f *fakeHiddenLife) PurgeHiddenPage(_ context.Context, uid string) (int, error) {
	if f.err != nil {
		return 0, f.err
	}
	n := min(len(f.rows[uid]), hiddenPurgePage)
	f.rows[uid] = f.rows[uid][n:]
	f.batches = append(f.batches, n)
	return n, nil
}

func (f *fakeHiddenLife) ExportHiddenPage(_ context.Context, uid string, after *posts.Position, limit int) ([]ExportedHidden, error) {
	if f.err != nil {
		return nil, f.err
	}
	rows := f.rows[uid]
	start := 0
	if after != nil {
		for i, r := range rows {
			if r.PostID == after.ID {
				start = i + 1
			}
		}
	}
	return rows[start:min(start+limit, len(rows))], nil
}

func seedHiddenLife(uid string, n int) map[string][]ExportedHidden {
	base := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	rows := make([]ExportedHidden, n)
	for i := range rows { // newest first
		rows[i] = ExportedHidden{PostID: fmt.Sprintf("%019d", 5000+n-i), CreatedAt: base.Add(time.Duration(n-i) * time.Minute)}
	}
	return map[string][]ExportedHidden{uid: rows, "keep": {{PostID: "k1", CreatedAt: base}}}
}

// The erase step deletes at most 400 per call, finishes on the first short page, is a no-op on a re-run and leaves other
// users' records alone.
func TestHiddenEraser_PurgeUser(t *testing.T) {
	tests := []struct {
		name      string
		n         int
		wantDone  []bool
		wantBatch []int
	}{
		{"nothing hidden", 0, []bool{true}, []int{0}},
		{"one short page", 7, []bool{true}, []int{7}},
		{"exactly one full page needs the empty page after it", 400, []bool{false, true}, []int{400, 0}},
		{"more than a batch", 950, []bool{false, false, true}, []int{400, 400, 150}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := &fakeHiddenLife{rows: seedHiddenLife("u1", tt.n)}
			e := NewHiddenEraser(f)
			cp := HiddenCheckpoint{}
			for i, want := range tt.wantDone {
				var done bool
				var err error
				if cp, done, err = e.PurgeUser(context.Background(), "u1", cp); err != nil {
					t.Fatal(err)
				}
				if done != want {
					t.Fatalf("call %d: done = %v, want %v", i, done, want)
				}
			}
			if cp.Deleted != tt.n || cp.Authored != 0 || !cp.OwnDone || len(f.rows["u1"]) != 0 || fmt.Sprint(f.batches) != fmt.Sprint(tt.wantBatch) {
				t.Errorf("deleted %d left %d batches %v, want %d/0/%v", cp.Deleted, len(f.rows["u1"]), f.batches, tt.n, tt.wantBatch)
			}
			if len(f.rows["keep"]) != 1 {
				t.Error("another user's record was deleted")
			}
			// Idempotent re-run.
			if again, done, err := e.PurgeUser(context.Background(), "u1", HiddenCheckpoint{}); err != nil || !done || again.Deleted != 0 || again.Authored != 0 {
				t.Errorf("re-run: %+v done %v err %v", again, done, err)
			}
		})
	}

	t.Run("an error keeps the checkpoint and does not finish", func(t *testing.T) {
		boom := errors.New("boom")
		cp := HiddenCheckpoint{Deleted: 5}
		next, done, err := NewHiddenEraser(&fakeHiddenLife{err: boom}).PurgeUser(context.Background(), "u1", cp)
		if !errors.Is(err, boom) || done || next != cp {
			t.Errorf("next %+v done %v err %v", next, done, err)
		}
	})
	t.Run("an author-phase error keeps the checkpoint and does not finish", func(t *testing.T) {
		boom := errors.New("boom")
		f := &fakeHiddenLife{rows: seedHiddenLife("u1", 3), authorErr: boom}
		cp := HiddenCheckpoint{Deleted: 5, OwnDone: true}
		next, done, err := NewHiddenEraser(f).PurgeUser(context.Background(), "u1", cp)
		if !errors.Is(err, boom) || done || next != cp || len(f.batches) != 0 {
			t.Errorf("next %+v done %v err %v batches %v", next, done, err, f.batches)
		}
	})
	t.Run("a cancelled context deletes nothing", func(t *testing.T) {
		f := &fakeHiddenLife{rows: seedHiddenLife("u1", 3)}
		ctx, cancel := context.WithCancel(context.Background())
		cancel()
		if _, done, err := NewHiddenEraser(f).PurgeUser(ctx, "u1", HiddenCheckpoint{}); !errors.Is(err, context.Canceled) || done || len(f.batches) != 0 {
			t.Errorf("done %v err %v batches %v", done, err, f.batches)
		}
	})
}

// Account deletion of an author also scrubs the records other users hold about the author's posts (authorId == uid,
// a collection-group query), after the author's own records, at most 400 per call; other records stay and a re-run is a
// no-op.
func TestHiddenEraser_ScrubsOtherUsersRecordsOfTheAuthor(t *testing.T) {
	base := time.Date(2026, 10, 1, 0, 0, 0, 0, time.UTC)
	f := &fakeHiddenLife{rows: map[string][]ExportedHidden{}, authorOf: map[string]string{}}
	add := func(owner, post, author string) {
		f.rows[owner] = append(f.rows[owner], ExportedHidden{PostID: post, CreatedAt: base})
		f.authorOf[post] = author
	}
	for i := range 5 { // the author's own hides of other people's posts
		add("b", fmt.Sprintf("own%d", i), "c")
	}
	add("a", "b1", "b")
	add("a", "b2", "b")
	add("a", "c1", "c")
	for i := range 450 {
		add("d", fmt.Sprintf("bd%03d", i), "b")
	}
	add("d", "c2", "c")

	e := NewHiddenEraser(f)
	cp, done, err := e.PurgeUser(context.Background(), "b", HiddenCheckpoint{})
	if err != nil || done || !cp.OwnDone || cp.Deleted != 5 || cp.Authored != 400 {
		t.Fatalf("call 1: cp %+v done %v err %v", cp, done, err)
	}
	// A checkpoint persisted mid-scrub round-trips through JSON (the lifecycle stores it between calls).
	raw, _ := json.Marshal(cp)
	var back HiddenCheckpoint
	if err := json.Unmarshal(raw, &back); err != nil || back != cp {
		t.Fatalf("checkpoint round trip: %s -> %+v (%v)", raw, back, err)
	}
	cp, done, err = e.PurgeUser(context.Background(), "b", back)
	if err != nil || !done || cp.Deleted != 5 || cp.Authored != 452 {
		t.Fatalf("call 2: cp %+v done %v err %v", cp, done, err)
	}
	if fmt.Sprint(f.batches) != "[5]" || fmt.Sprint(f.authorBatches) != "[400 52]" {
		t.Errorf("own batches %v author batches %v, want [5] / [400 52]", f.batches, f.authorBatches)
	}
	ids := func(owner string) string {
		var out []string
		for _, r := range f.rows[owner] {
			out = append(out, r.PostID)
		}
		return strings.Join(out, ",")
	}
	if len(f.rows["b"]) != 0 || ids("a") != "c1" || ids("d") != "c2" {
		t.Errorf("left b=%q a=%q d=%q, want \"\" / c1 / c2", ids("b"), ids("a"), ids("d"))
	}
	if again, done, err := e.PurgeUser(context.Background(), "b", HiddenCheckpoint{}); err != nil || !done || again.Deleted != 0 || again.Authored != 0 {
		t.Errorf("re-run: %+v done %v err %v", again, done, err)
	}
	// A checkpoint written before the scrub phase existed ({"Deleted": n}) resumes at the owner's own records.
	var old HiddenCheckpoint
	if err := json.Unmarshal([]byte(`{"Deleted":7}`), &old); err != nil || old.OwnDone || old.Deleted != 7 {
		t.Errorf("old checkpoint decodes to %+v (%v)", old, err)
	}
}

// The export streams valid JSON newest first across pages of 500.
func TestHiddenExporter_WriteSection(t *testing.T) {
	if got := (&HiddenExporter{}).Name(); got != "explore_hidden" {
		t.Fatalf("Name = %q", got)
	}
	for _, n := range []int{0, 1, 500, 501, 1000} {
		t.Run(fmt.Sprint(n, " records"), func(t *testing.T) {
			src := &fakeHiddenLife{rows: seedHiddenLife("u1", n)}
			var buf bytes.Buffer
			if err := NewHiddenExporter(src).WriteSection(context.Background(), "u1", &buf); err != nil {
				t.Fatal(err)
			}
			var doc struct {
				ExploreHidden []ExportedHidden `json:"exploreHidden"`
			}
			if err := json.Unmarshal(buf.Bytes(), &doc); err != nil {
				t.Fatalf("not valid JSON: %v\n%s", err, buf.String())
			}
			if len(doc.ExploreHidden) != n {
				t.Fatalf("rows = %d, want %d", len(doc.ExploreHidden), n)
			}
			// The author of a hidden post is another user's uid: never exported.
			if bytes.Contains(buf.Bytes(), []byte("authorId")) {
				t.Fatalf("the export carries authorId: %s", buf.String())
			}
			for i := 1; i < n; i++ {
				if !doc.ExploreHidden[i-1].CreatedAt.After(doc.ExploreHidden[i].CreatedAt) {
					t.Fatalf("not newest first at %d", i)
				}
			}
		})
	}
	t.Run("a source error is returned", func(t *testing.T) {
		boom := errors.New("boom")
		if err := NewHiddenExporter(&fakeHiddenLife{err: boom}).WriteSection(context.Background(), "u1", &bytes.Buffer{}); !errors.Is(err, boom) {
			t.Errorf("err = %v", err)
		}
	})
}
