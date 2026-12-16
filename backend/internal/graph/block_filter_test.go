package graph

import (
	"context"
	"errors"
	"testing"
)

func TestHiddenByBlock(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name       string
		viewer     Snapshot
		others     map[string]Snapshot
		candidates []string
		want       []string
		wantBatch  bool
	}{
		{
			name:       "viewer blocks and is blocked by: both hidden, no batched read",
			viewer:     Snapshot{Blocked: map[string]bool{"uid-b": true}, BlockedBy: map[string]bool{"uid-c": true}},
			candidates: []string{"uid-b", "uid-c", "uid-d"},
			want:       []string{"uid-b", "uid-c"},
		},
		{
			name:       "viewer and empty ids are never hidden",
			viewer:     Snapshot{Blocked: map[string]bool{"uid-a": true}},
			candidates: []string{"uid-a", "", "uid-a"},
		},
		{
			name:       "overflowed viewer: unknown candidates read their own blocked lists",
			viewer:     Snapshot{BlockedByOverflow: true, Blocked: map[string]bool{"uid-b": true}},
			others:     map[string]Snapshot{"uid-c": {Blocked: map[string]bool{"uid-a": true}}, "uid-d": {}},
			candidates: []string{"uid-b", "uid-c", "uid-d"},
			want:       []string{"uid-b", "uid-c"},
			wantBatch:  true,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			repo := newFakeRepo()
			repo.snapshots["uid-a"] = tc.viewer
			for uid, s := range tc.others {
				repo.snapshots[uid] = s
			}
			svc := newTestServiceWithRepo(repo, true)
			got, err := svc.HiddenByBlock(context.Background(), "uid-a", tc.candidates)
			if err != nil {
				t.Fatal(err)
			}
			if len(got) != len(tc.want) {
				t.Fatalf("hidden = %v, want %v", got, tc.want)
			}
			for _, w := range tc.want {
				if !got[w] {
					t.Fatalf("hidden = %v, want %v", got, tc.want)
				}
			}
			if (repo.batchCalls > 0) != tc.wantBatch {
				t.Fatalf("batched reads = %d, want batch %v", repo.batchCalls, tc.wantBatch)
			}
		})
	}
}

func TestHiddenByBlock_FailsClosed(t *testing.T) {
	t.Parallel()
	repo := newFakeRepo()
	repo.snapshots["uid-a"] = Snapshot{BlockedByOverflow: true}
	repo.batchErr = errors.New("firestore down")
	svc := newTestServiceWithRepo(repo, true)
	if _, err := svc.HiddenByBlock(context.Background(), "uid-a", []string{"uid-b"}); err == nil {
		t.Fatal("want an error from an unknown answer, got nil")
	}
}
