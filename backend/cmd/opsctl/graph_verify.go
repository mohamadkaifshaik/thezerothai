package main

import (
	"context"
	"errors"
	"fmt"
	"io"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// graphVerifyUsage documents `opsctl graph-verify` (Graph audit M2: no repair path for counter drift).
const graphVerifyUsage = `  opsctl graph-verify --project P --uid U [--write]
                          (counts the account's follows docs both ways and compares them with users/{uid}.followersCount /
                          followingCount and the graph following array; dry run unless --write, which sets the two counters
                          to the counted edges in one transaction. Never touches edges or arrays. Prints counts only)
`

// graphCountVerifier is the graph repository's counter check (*graph.FirestoreRepo).
type graphCountVerifier interface {
	VerifyCounts(ctx context.Context, uid string, write bool) (graph.CountReport, error)
}

func graphVerify(ctx context.Context, b *backends, uid string, write bool, out io.Writer) error {
	if b.graphCounts == nil {
		return fmt.Errorf("graph-verify is not wired")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	rep, err := b.graphCounts.VerifyCounts(cctx, uid, write)
	if errors.Is(err, graph.ErrUserNotFound) {
		return fmt.Errorf("no users doc for this uid")
	}
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "followers: stored=%d counted=%d\nfollowing: stored=%d counted=%d array=%d\n",
		rep.StoredFollowers, rep.CountedFollowers, rep.StoredFollowing, rep.CountedFollowing, rep.FollowingArrayEntries)
	switch {
	case rep.InStep():
		fmt.Fprintln(out, "in step")
	case rep.Repaired:
		fmt.Fprintln(out, "repaired: counters set to the counted edges")
	case rep.FollowingArrayEntries != rep.CountedFollowing && rep.StoredFollowers == rep.CountedFollowers && rep.StoredFollowing == rep.CountedFollowing:
		fmt.Fprintln(out, "counters in step; following array differs from the edges (Block or Unfollow of the pair heals it)")
	default:
		fmt.Fprintln(out, "drift found (dry run: pass --write to repair the counters)")
	}
	return nil
}
