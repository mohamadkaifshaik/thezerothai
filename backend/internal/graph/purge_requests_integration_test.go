//go:build integration

// purge_requests_integration_test.go exercises the `follow_requests` eraser step and export section against the
// Firestore emulator. Nothing in the product writes followRequests yet, so the
// fixtures write the documents and the matching graph.requested entries directly, in the shape.
package graph_test

import (
	"context"
	"fmt"
	"slices"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

var reqBase = time.Date(2026, 10, 28, 9, 0, 0, 0, time.UTC)

// seedRequest writes followRequests/{from}_{to} and, when the requester has a graph doc, its requested entry (I-R).
func seedRequest(t *testing.T, client *firestore.Client, from, to string, age time.Duration, withRequestedEntry bool) {
	t.Helper()
	ctx := context.Background()
	_, err := client.Collection("followRequests").Doc(from+"_"+to).Set(ctx, map[string]any{"followerId": from, "followeeId": to, "createdAt": reqBase.Add(-age)})
	if err != nil {
		t.Fatal(err)
	}
	if withRequestedEntry {
		if _, err := client.Collection("graph").Doc(from).Update(ctx, []firestore.Update{{Path: "requested", Value: firestore.ArrayUnion(to)}}); err != nil {
			t.Fatal(err)
		}
	}
}

func countRequests(t *testing.T, client *firestore.Client, field, uid string) int {
	t.Helper()
	docs, err := client.Collection("followRequests").Where(field, "==", uid).Limit(1000).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	return len(docs)
}

func requestedOf(t *testing.T, client *firestore.Client, uid string) []string {
	t.Helper()
	snap, err := client.Collection("graph").Doc(uid).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var d struct {
		Requested []string `firestore:"requested"`
	}
	if err := snap.DataTo(&d); err != nil {
		t.Fatal(err)
	}
	return d.Requested
}

// runRequestPurge loops the step to completion and returns the number of calls.
func runRequestPurge(t *testing.T, e *graph.RequestEraser, uid string) int {
	t.Helper()
	ctx := context.Background()
	var cp graph.RequestCheckpoint
	for calls := 1; calls <= 20; calls++ {
		next, done, err := e.PurgeUser(ctx, uid, cp)
		if err != nil {
			t.Fatalf("PurgeUser call %d: %v", calls, err)
		}
		if done {
			return calls
		}
		cp = next
	}
	t.Fatal("the follow_requests step did not finish in 20 calls")
	return 0
}

func TestRequestEraser_Integration(t *testing.T) {
	// out is how many outgoing requests the account has; in is how many incoming requests have a live requester
	// graph doc; ghost is how many incoming requesters have no graph doc (purged earlier).
	tests := []struct {
		name            string
		out, in, ghosts int
		wantCalls       int
	}{
		// Minimum: 1 empty query per side of the requests and 1 per side of the follow-churn counters, nothing to write.
		{"nothing", 0, 0, 0, 4},
		{"one each way", 1, 1, 0, 4},
		// 501 outgoing = pages of 500 + 1, then 3 incoming (2 live, 1 ghost): the ghost fails the first batch and the
		// requester-graph fallback finishes it; the short incoming page moves on to the two churn phases, which end the step.
		{"501 outgoing, 2 incoming and a ghost", 501, 2, 1, 5},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w := newWired(t)
			w.SkipInvariantSweep("raw followRequests seeding: ghost requesters have no graph docs by design")
			ctx := context.Background()
			mustCreateProfile(t, w.identity, "uid-u", "useru")
			var live []string
			for i := 0; i < tt.in; i++ {
				u := fmt.Sprintf("uid-in%d", i)
				mustCreateProfile(t, w.identity, u, fmt.Sprintf("user_in%d", i))
				seedRequest(t, w.client, u, "uid-u", time.Duration(i)*time.Minute, true)
				live = append(live, u)
			}
			for i := 0; i < tt.ghosts; i++ {
				seedRequest(t, w.client, fmt.Sprintf("uid-ghost%d", i), "uid-u", time.Hour, false)
			}
			for i := 0; i < tt.out; i++ {
				seedRequest(t, w.client, "uid-u", fmt.Sprintf("uid-tgt%03d", i), time.Duration(i)*time.Second, false)
			}
			// An unrelated request that names neither side stays untouched.
			seedRequest(t, w.client, "uid-other", "uid-elsewhere", time.Minute, false)

			e := graph.NewRequestEraser(w.graph.repo)
			calls := runRequestPurge(t, e, "uid-u")
			if calls != tt.wantCalls {
				t.Errorf("calls = %d, want %d", calls, tt.wantCalls)
			}

			if n := countRequests(t, w.client, "followerId", "uid-u") + countRequests(t, w.client, "followeeId", "uid-u"); n != 0 {
				t.Errorf("%d request docs naming uid-u remain", n)
			}
			for _, u := range live {
				if got := requestedOf(t, w.client, u); slices.Contains(got, "uid-u") {
					t.Errorf("graph/%s.requested still names uid-u: %v", u, got)
				}
			}
			for i := 0; i < tt.ghosts; i++ {
				snap, err := w.client.Collection("graph").Doc(fmt.Sprintf("uid-ghost%d", i)).Get(ctx)
				if err == nil && snap.Exists() {
					t.Errorf("the purge recreated graph/uid-ghost%d", i)
				}
			}
			if n := countRequests(t, w.client, "followerId", "uid-other"); n != 1 {
				t.Errorf("unrelated request count = %d, want 1", n)
			}

			// A replay (redelivery after completion) finds nothing to do: the minimum of one empty query per side (requests
			// and churn counters), and the unrelated request is still untouched.
			if replay := runRequestPurge(t, e, "uid-u"); replay != 4 {
				t.Errorf("replay calls = %d, want 4", replay)
			}
			if n := countRequests(t, w.client, "followerId", "uid-other"); n != 1 {
				t.Errorf("unrelated request count after the replay = %d, want 1", n)
			}
		})
	}
}

func TestExportRequests_Integration(t *testing.T) {
	w := newWired(t)
	w.SkipInvariantSweep("raw followRequests seeding")
	for _, u := range []string{"uid-u", "uid-a", "uid-b", "uid-c", "uid-d"} {
		mustCreateProfile(t, w.identity, u, "user_"+u[4:])
	}

	// Empty: two queries, both arrays present (never null).
	// ExportRequests empty
	{
		ctx := context.Background()
		got, err := w.graph.repo.ExportRequests(ctx, "uid-u")
		if err != nil {
			t.Fatal(err)
		}
		if got.Sent == nil || got.Received == nil || len(got.Sent)+len(got.Received) != 0 {
			t.Errorf("empty export = %+v, want two empty non-nil slices", got)
		}
	}

	// u asked a (older) and b (newer); c (older) and d (newer) asked u.
	seedRequest(t, w.client, "uid-u", "uid-a", 2*time.Hour, true)
	seedRequest(t, w.client, "uid-u", "uid-b", time.Hour, true)
	seedRequest(t, w.client, "uid-c", "uid-u", 3*time.Hour, true)
	seedRequest(t, w.client, "uid-d", "uid-u", 30*time.Minute, true)

	// a and d have public ids (b and c none): the row carries it from the same profile read.
	for _, u := range []struct{ uid, pub string }{{"uid-a", "u1aaaaaaaaaaaaaaaaaaaaaaaaa"}, {"uid-d", "u1ddddddddddddddddddddddddd"}} {
		if _, err := w.client.Doc("users/"+u.uid).Update(context.Background(), []firestore.Update{{Path: "publicId", Value: u.pub}}); err != nil {
			t.Fatal(err)
		}
	}

	// 4 request docs + 4 distinct profile lookups (handle and public id on the same read).
	// ExportRequests 2 sent 2 received
	{
		ctx := context.Background()
		got, err := w.graph.repo.ExportRequests(ctx, "uid-u")
		if err != nil {
			t.Fatal(err)
		}
		ids := func(rows []graph.RequestExportRow) []string {
			var out []string
			for _, r := range rows {
				out = append(out, r.PublicID+":"+r.Handle)
			}
			return out
		}
		if want := []string{":user_b", "u1aaaaaaaaaaaaaaaaaaaaaaaaa:user_a"}; !slices.Equal(ids(got.Sent), want) {
			t.Errorf("sent = %v, want %v (newest first)", ids(got.Sent), want)
		}
		if want := []string{"u1ddddddddddddddddddddddddd:user_d", ":user_c"}; !slices.Equal(ids(got.Received), want) {
			t.Errorf("received = %v, want %v (newest first)", ids(got.Received), want)
		}
		if !got.Sent[0].RequestedAt.Equal(reqBase.Add(-time.Hour)) {
			t.Errorf("requestedAt = %v, want %v", got.Sent[0].RequestedAt, reqBase.Add(-time.Hour))
		}
	}
}
