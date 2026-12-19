//go:build integration

package graph_test

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// TestBlockFollowStorm_Integration: two users who follow each other fire Follow, Unfollow, Block and Unblock at each
// other concurrently. Whatever interleaving wins, every call answers a defined result (success, NOT_FOUND,
// TARGET_BLOCKED, a limit or a retryable UNAVAILABLE), counters never go negative, and the full invariant sweep holds.
func TestBlockFollowStorm_Integration(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "storma", "storma")
	mustCreateProfile(t, w.identity, "stormb", "stormb")
	seedFollow(t, w, "storma", "stormb", time.Now().Add(-48*time.Hour))
	seedFollow(t, w, "stormb", "storma", time.Now().Add(-48*time.Hour))

	ops := []func(i int) error{
		func(i int) error {
			_, err := w.graph.Block(ctx, "storma", fmt.Sprintf("blk-a-%013d", i), "stormb")
			return err
		},
		func(i int) error {
			_, err := w.graph.Block(ctx, "stormb", fmt.Sprintf("blk-b-%013d", i), "storma")
			return err
		},
		func(i int) error {
			_, err := w.graph.Follow(ctx, "storma", fmt.Sprintf("fol-a-%013d", i), "stormb")
			return err
		},
		func(i int) error {
			_, err := w.graph.Follow(ctx, "stormb", fmt.Sprintf("fol-b-%013d", i), "storma")
			return err
		},
		func(i int) error {
			_, err := w.graph.Unfollow(ctx, "storma", fmt.Sprintf("unf-a-%013d", i), "stormb")
			return err
		},
		func(i int) error {
			_, err := w.graph.Unblock(ctx, "stormb", fmt.Sprintf("unb-b-%013d", i), "storma")
			return err
		},
	}
	errs := runConcurrently(len(ops)*3, func(i int) error { return ops[i%len(ops)](i) })
	for i, err := range errs {
		if err == nil {
			continue
		}
		var ae *apierr.Error
		if !errors.As(err, &ae) {
			t.Fatalf("op %d: untyped error %v", i, err)
		}
		switch ae.Code {
		case connect.CodeNotFound, connect.CodeFailedPrecondition, connect.CodeUnavailable:
		default:
			t.Fatalf("op %d: unexpected code %v (%v)", i, ae.Code, err)
		}
	}
	for _, uid := range []string{"storma", "stormb"} {
		fing, fers := rawCounts(t, w, uid)
		if fing < 0 || fers < 0 {
			t.Fatalf("%s counts went negative: (%d, %d)", uid, fing, fers)
		}
		rep, err := w.graph.repo.VerifyCounts(ctx, uid, false)
		if err != nil {
			t.Fatal(err)
		}
		if !rep.InStep() {
			t.Fatalf("%s drifted after the storm: %+v", uid, rep)
		}
	}
}
