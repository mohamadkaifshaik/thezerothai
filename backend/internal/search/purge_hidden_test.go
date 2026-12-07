package search

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// fakeHiddenLife is an in-memory HiddenLifecycleStore: rows newest first, per uid, with the real page sizes.
type fakeHiddenLife struct {
	rows    map[string][]ExportedHidden
	batches []int // deleted count per PurgeHiddenPage call
	err     error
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
		rows[i] = ExportedHidden{PostID: fmt.Sprintf("%019d", 5000+n-i), AuthorID: "a", CreatedAt: base.Add(time.Duration(n-i) * time.Minute)}
	}
	return map[string][]ExportedHidden{uid: rows, "keep": {{PostID: "k1", AuthorID: "z", CreatedAt: base}}}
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
			if cp.Deleted != tt.n || len(f.rows["u1"]) != 0 || fmt.Sprint(f.batches) != fmt.Sprint(tt.wantBatch) {
				t.Errorf("deleted %d left %d batches %v, want %d/0/%v", cp.Deleted, len(f.rows["u1"]), f.batches, tt.n, tt.wantBatch)
			}
			if len(f.rows["keep"]) != 1 {
				t.Error("another user's record was deleted")
			}
			// Idempotent re-run.
			if again, done, err := e.PurgeUser(context.Background(), "u1", HiddenCheckpoint{}); err != nil || !done || again.Deleted != 0 {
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
	t.Run("a cancelled context deletes nothing", func(t *testing.T) {
		f := &fakeHiddenLife{rows: seedHiddenLife("u1", 3)}
		ctx, cancel := context.WithCancel(context.Background())
		cancel()
		if _, done, err := NewHiddenEraser(f).PurgeUser(ctx, "u1", HiddenCheckpoint{}); !errors.Is(err, context.Canceled) || done || len(f.batches) != 0 {
			t.Errorf("done %v err %v batches %v", done, err, f.batches)
		}
	})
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
