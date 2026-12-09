package graph

import (
	"context"
	"reflect"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// TestFollowerExit: removing a follow that was made on the same IST day takes that day's gain back (the pair nets to
// nothing); removing an older follow (or one of unknown age) is a real loss.
func TestFollowerExit(t *testing.T) {
	t.Parallel()
	now := time.Date(2026, 11, 15, 18, 31, 0, 0, time.UTC) // 00:01 on the 16th in IST
	tests := []struct {
		name       string
		createdAt  time.Time
		wantGained int64
		wantLost   int64
	}{
		{"same IST day", time.Date(2026, 11, 15, 18, 30, 30, 0, time.UTC), -1, 0}, // 00:00:30 IST on the 16th
		{"same instant", now, -1, 0},
		{"just before IST midnight", now.Add(-2 * time.Minute), 0, 1},
		{"yesterday", now.Add(-24 * time.Hour), 0, 1},
		{"unknown age", time.Time{}, 0, 1},
		{"future edge (clock skew)", now.Add(48 * time.Hour), 0, 1},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			gained, lost := followerExit(tt.createdAt, now)
			if gained != tt.wantGained || lost != tt.wantLost {
				t.Fatalf("followerExit() = (%d, %d), want (%d, %d)", gained, lost, tt.wantGained, tt.wantLost)
			}
		})
	}
}

// anyStats records the stats stage of any followee.
type anyStats struct{ calls map[string][]stagedFollow }

func (s *anyStats) StageDaily(_ store.Batch, uid, day, shardKey string, d identity.DailyDelta) {
	if s.calls == nil {
		s.calls = map[string][]stagedFollow{}
	}
	s.calls[uid] = append(s.calls[uid], stagedFollow{day, shardKey, d})
}

func (s *anyStats) Off() bool { return false }

// unfollowRepo is a repo whose edge read and commit are injected (no emulator).
func unfollowRepo(t *testing.T, edge *followDoc, commits *int) (*FirestoreRepo, *anyStats) {
	t.Helper()
	client := &firestore.Client{}
	repo := NewFirestoreRepo(client)
	repo.SetCounters(usersCounters{client})
	st := &anyStats{}
	repo.SetStats(st)
	repo.readEdge = func(context.Context, *firestore.DocumentRef) (followDoc, bool, error) {
		if edge == nil {
			return followDoc{}, false, nil
		}
		return *edge, true, nil
	}
	repo.commitBatch = func(context.Context, *store.FirestoreBatch) error { *commits++; return nil }
	return repo, st
}

// TestUnfollow_StatsFollowEdgeAge: an unfollow of a follow made today cancels today's gain; an older follow is a loss;
// no edge is a no-op that neither commits nor stages anything.
func TestUnfollow_StatsFollowEdgeAge(t *testing.T) {
	t.Parallel()
	now := time.Date(2026, 11, 15, 20, 0, 0, 0, time.UTC) // the 16th in IST
	tests := []struct {
		name        string
		edge        *followDoc
		wantChanged bool
		wantCommits int
		want        []stagedFollow
	}{
		{"followed today", &followDoc{CreatedAt: now.Add(-time.Hour)}, true, 1,
			[]stagedFollow{{"20261116", "uid-a", identity.DailyDelta{FollowersGained: -1}}}},
		{"followed earlier", &followDoc{CreatedAt: now.Add(-72 * time.Hour)}, true, 1,
			[]stagedFollow{{"20261116", "uid-a", identity.DailyDelta{FollowersLost: 1}}}},
		{"not following", nil, false, 0, nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			commits := 0
			repo, st := unfollowRepo(t, tt.edge, &commits)
			changed, err := repo.Unfollow(context.Background(), "uid-a", "uid-b", now)
			if err != nil {
				t.Fatalf("Unfollow() error = %v", err)
			}
			if changed != tt.wantChanged || commits != tt.wantCommits {
				t.Fatalf("changed/commits = %v/%d, want %v/%d", changed, commits, tt.wantChanged, tt.wantCommits)
			}
			if !reflect.DeepEqual(st.calls["uid-b"], tt.want) {
				t.Fatalf("followee stats = %+v, want %+v", st.calls["uid-b"], tt.want)
			}
		})
	}
}

// TestFollowChurnRef: one doc per pair per IST day; the id cannot be confused with another pair's.
func TestFollowChurnRef(t *testing.T) {
	t.Parallel()
	r := NewFirestoreRepo(&firestore.Client{})
	ref, err := r.churnRef("uid-a", "uid-b", "20261116")
	if err != nil {
		t.Fatalf("churnRef() error = %v", err)
	}
	if ref.ID != "uid-a_uid-b_20261116" || ref.Parent.ID != followChurnCollection {
		t.Fatalf("ref = %s/%s", ref.Parent.ID, ref.ID)
	}
	if _, err := r.churnRef("uid_a", "uid-b", "20261116"); err == nil {
		t.Fatal("churnRef() accepted a uid with the reserved underscore")
	}
}

// TestFollowChurnData: the unfollow's churn write counts one more exit for the pair and expires on its own.
func TestFollowChurnData(t *testing.T) {
	t.Parallel()
	now := time.Date(2026, 11, 15, 20, 0, 0, 0, time.UTC)
	data := followChurnData("uid-a", "uid-b", "20261116", now)
	if data["followerId"] != "uid-a" || data["followeeId"] != "uid-b" || data["day"] != "20261116" {
		t.Fatalf("data = %v", data)
	}
	if exp, _ := data["expireAt"].(time.Time); !exp.After(now.Add(24 * time.Hour)) {
		t.Fatalf("expireAt = %v, want more than a day after %v", data["expireAt"], now)
	}
	if data["n"] == nil {
		t.Fatal("data has no counter")
	}
}
