//go:build integration

package hotcount

import (
	"context"
	"errors"
	"fmt"
	"math/rand/v2"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

var fam = Family{Name: "followers", Collection: "users", Field: "followersCount"}

func testClient(t *testing.T) *firestore.Client {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	c, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int64()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func stage(t *testing.T, c *Counter, id string, delta int64) {
	t.Helper()
	b := store.NewFirestoreBatch(c.client)
	c.Stage(b, id, delta)
	if err := b.Commit(context.Background()); err != nil {
		t.Errorf("stage: %v", err)
	}
}

func parentCount(t *testing.T, client *firestore.Client, id string) int64 {
	t.Helper()
	s, err := client.Collection("users").Doc(id).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	n, _ := s.Data()["followersCount"].(int64)
	return n
}

func leftOver(t *testing.T, client *firestore.Client) int {
	t.Helper()
	docs, err := client.Collection(Collection).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	return len(docs)
}

func TestIntegration_FoldMovesEverythingOnce(t *testing.T) {
	ctx := context.Background()
	client := testClient(t)
	for _, id := range []string{"a_b", "z"} {
		if _, err := client.Collection("users").Doc(id).Set(ctx, map[string]any{"followersCount": 100, "handle": id}); err != nil {
			t.Fatal(err)
		}
	}
	c := New(client, fam, 1)
	for range 30 {
		stage(t, c, "a_b", 1)
	}
	stage(t, c, "a_b", -4)
	stage(t, c, "z", -3)
	stage(t, c, "ghost", 1) // no such account

	sum, held, err := Pending(ctx, client, nil, fam, "a_b")
	if err != nil || sum != 26 || len(held) == 0 {
		t.Fatalf("Pending = %d (%d documents), %v; want 26", sum, len(held), err)
	}
	res, err := Fold(ctx, client, fam)
	if err != nil || res.Gone != 1 || res.Contended != 0 || res.More {
		t.Fatalf("Fold = %+v, %v; want one gone parent and nothing left", res, err)
	}
	if a, z := parentCount(t, client, "a_b"), parentCount(t, client, "z"); a != 126 || z != 97 {
		t.Errorf("counts = %d and %d, want 126 and 97", a, z)
	}
	if n := leftOver(t, client); n != 0 {
		t.Errorf("%d pending documents left", n)
	}
	if _, err := client.Collection("users").Doc("ghost").Get(ctx); err == nil {
		t.Error("the fold created the missing parent")
	}
	if res, err := Fold(ctx, client, fam); err != nil || res != (Result{}) {
		t.Errorf("a second fold = %+v, %v; want nothing to do", res, err)
	}
}

// Writers, and two folds that overlap (a Scheduler retry), lose and repeat nothing: the count is exactly the writes that
// committed. A writer retries contention as every real caller does (a transaction, or store.CommitWithRetry).
func TestIntegration_FoldDuringWrites(t *testing.T) {
	ctx := context.Background()
	client := testClient(t)
	if _, err := client.Collection("users").Doc("star").Set(ctx, map[string]any{"followersCount": 0}); err != nil {
		t.Fatal(err)
	}
	c := New(client, fam, 1)
	var writers, folds sync.WaitGroup
	var stop atomic.Bool
	var committed atomic.Int64
	for range 6 {
		writers.Add(1)
		go func() {
			defer writers.Done()
			for range 25 {
				res, err := store.CommitWithRetry(ctx, func() *store.FirestoreBatch { return store.NewFirestoreBatch(client) },
					store.RetryConfig{MaxAttempts: 5, Backoff: 50 * time.Millisecond}, func(b store.Batch) { c.Stage(b, "star", 1) })
				switch {
				case res.Committed:
					committed.Add(1)
				case !errors.Is(err, store.ErrContended):
					t.Errorf("write: %v", err)
				}
			}
		}()
	}
	for range 2 {
		folds.Add(1)
		go func() {
			defer folds.Done()
			for !stop.Load() {
				if _, err := Fold(ctx, client, fam); err != nil {
					t.Errorf("fold: %v", err)
				}
			}
		}()
	}
	writers.Wait()
	stop.Store(true)
	folds.Wait()
	for range 5 {
		if res, err := Fold(ctx, client, fam); err != nil || res.Contended == 0 {
			break
		}
	}
	if committed.Load() == 0 {
		t.Fatal("no write committed")
	}
	if n := parentCount(t, client, "star"); n != committed.Load() || leftOver(t, client) != 0 {
		t.Errorf("count = %d with %d pending documents, want the %d committed writes and 0", n, leftOver(t, client), committed.Load())
	}
}

func TestIntegration_FoldPagesAndReportsUnknown(t *testing.T) {
	ctx := context.Background()
	client := testClient(t)
	bw := client.BulkWriter(ctx)
	const n = foldPage + 20
	for i := range n {
		id := fmt.Sprintf("u%03d", i)
		if _, err := bw.Set(client.Collection("users").Doc(id), map[string]any{"followersCount": 1}); err != nil {
			t.Fatal(err)
		}
		if _, err := bw.Set(ref(client, fam, id, 3), pendingDoc{Family: fam.Name, ID: id, N: 2}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := bw.Set(client.Collection(Collection).Doc("aaa_x_0"), pendingDoc{Family: "aaa", ID: "secret-uid", N: 1}); err != nil {
		t.Fatal(err)
	}
	bw.End()
	res, err := Fold(ctx, client, fam)
	if err == nil || !strings.Contains(err.Error(), `unknown family "aaa"`) || strings.Contains(err.Error(), "secret-uid") {
		t.Errorf("error = %v, want the unknown family named and no id", err)
	}
	if res.Folded != n || leftOver(t, client) != 1 {
		t.Errorf("Fold = %+v with %d left, want %d folded and only the unknown one left", res, leftOver(t, client), n)
	}

	done, cancel := context.WithCancel(ctx)
	cancel()
	if res, err := Fold(done, client, fam); err != nil || !res.More {
		t.Errorf("out of time: %+v, %v; want More and no error", res, err)
	}
}

func TestIntegration_StageDrop(t *testing.T) {
	client := testClient(t)
	c := New(client, fam, 1)
	for range 20 {
		stage(t, c, "gone", 1)
	}
	stage(t, c, "kept", 1)
	b := store.NewFirestoreBatch(client)
	StageDrop(b, client, fam, "gone")
	if err := b.Commit(context.Background()); err != nil {
		t.Fatal(err)
	}
	if n := leftOver(t, client); n != 1 {
		t.Errorf("%d pending documents left, want only the other account's", n)
	}
}
