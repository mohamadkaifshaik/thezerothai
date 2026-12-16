//go:build integration

package graph_test

import (
	"context"
	"fmt"
	"math/rand"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"cloud.google.com/go/firestore/apiv1/firestorepb"
	"google.golang.org/api/option"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
)

// opCounter counts what Firestore bills: one read per document returned or
// looked up (a missing document in a batch get is billed too), one read for a
// query that returns nothing, one per aggregation result, one write per
// write in a commit.
type opCounter struct {
	mu     sync.Mutex
	reads  int
	writes int
}

func (c *opCounter) add(r, w int) {
	c.mu.Lock()
	c.reads += r
	c.writes += w
	c.mu.Unlock()
}

func (c *opCounter) take() (int, int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	r, w := c.reads, c.writes
	c.reads, c.writes = 0, 0
	return r, w
}

type countingStream struct {
	grpc.ClientStream
	c       *opCounter
	method  string
	results int
}

func (s *countingStream) RecvMsg(m any) error {
	err := s.ClientStream.RecvMsg(m)
	if err != nil {
		if strings.HasSuffix(s.method, "/RunQuery") && s.results == 0 {
			s.c.add(1, 0) // an empty query is billed as one read
		}
		return err
	}
	switch v := m.(type) {
	case *firestorepb.BatchGetDocumentsResponse:
		if v.GetFound() != nil || v.GetMissing() != "" {
			s.results++
			s.c.add(1, 0)
		}
	case *firestorepb.RunQueryResponse:
		if v.GetDocument() != nil {
			s.results++
			s.c.add(1, 0)
		}
	case *firestorepb.RunAggregationQueryResponse:
		if v.GetResult() != nil {
			s.c.add(1, 0)
		}
	}
	return nil
}

type emulatorOwner struct{}

func (emulatorOwner) GetRequestMetadata(context.Context, ...string) (map[string]string, error) {
	return map[string]string{"authorization": "Bearer owner"}, nil
}

func (emulatorOwner) RequireTransportSecurity() bool { return false }

func newCountingClient(t *testing.T) (*firestore.Client, *opCounter) {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	c := &opCounter{}
	unary := func(ctx context.Context, method string, req, reply any, cc *grpc.ClientConn, invoker grpc.UnaryInvoker, opts ...grpc.CallOption) error {
		if r, ok := req.(*firestorepb.CommitRequest); ok {
			c.add(0, len(r.GetWrites()))
		}
		return invoker(ctx, method, req, reply, cc, opts...)
	}
	stream := func(ctx context.Context, desc *grpc.StreamDesc, cc *grpc.ClientConn, method string, streamer grpc.Streamer, opts ...grpc.CallOption) (grpc.ClientStream, error) {
		s, err := streamer(ctx, desc, cc, method, opts...)
		if err != nil {
			return nil, err
		}
		return &countingStream{ClientStream: s, c: c, method: method}, nil
	}
	// With FIRESTORE_EMULATOR_HOST set the client dials its own connection and
	// ignores dial options, so dial the emulator here the same way (the
	// emulator's "owner" bearer token) and hand it the connection.
	addr := os.Getenv("FIRESTORE_EMULATOR_HOST")
	conn, err := grpc.NewClient("passthrough:///"+addr,
		grpc.WithTransportCredentials(insecure.NewCredentials()),
		grpc.WithPerRPCCredentials(emulatorOwner{}),
		grpc.WithChainUnaryInterceptor(unary),
		grpc.WithChainStreamInterceptor(stream),
	)
	if err != nil {
		t.Fatalf("dial emulator: %v", err)
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-cost-%d", rand.Int63()),
		option.WithGRPCConn(conn),
	)
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return client, c
}

// TestCostProfile_Integration measures billed reads and writes per Graph flow
// on the emulator, cold (a new instance: empty caches, as after a Cloud Run
// cold start) and warm (the same instance again). It asserts budgets so a
// regression (an N+1, a lost cache) fails, and logs a table for the release
// checklist (`go test -tags integration -run TestCostProfile -v`).
func TestCostProfile_Integration(t *testing.T) {
	client, ops := newCountingClient(t)
	setup := newInstance(client)
	ctx := context.Background()
	t.Cleanup(func() { assertGraphInvariants(t, client) })

	uids := mustCreateUsers(t, setup.identity, "c", 25)
	me, target, other := uids[0], uids[1], uids[2]
	// target has 20 followers, 10 of whom "me" follows: a realistic page.
	for i := 3; i < 23; i++ {
		seedFollow(t, setup, uids[i], target, time.Now().Add(-time.Duration(i)*time.Minute))
		if i < 13 {
			seedFollow(t, setup, me, uids[i], time.Now().Add(-time.Duration(i)*time.Minute))
		}
	}
	mustCreateProfile(t, setup.identity, "uid-priv", "user_priv")
	protect(t, setup, "uid-priv")

	type row struct {
		flow             string
		coldR, coldW     int
		warmR, warmW     int
		budgetR, budgetW int
	}
	var rows []row
	measure := func(flow string, budgetR, budgetW int, cold, warm func(w wired)) {
		t.Helper()
		w := newInstance(client)
		ops.take()
		cold(w)
		cr, cw := ops.take()
		wr, ww := -1, -1
		if warm != nil {
			warm(w)
			wr, ww = ops.take()
		}
		rows = append(rows, row{flow, cr, cw, wr, ww, budgetR, budgetW})
		if cr > budgetR || cw > budgetW {
			t.Errorf("%s: cold %d reads / %d writes, budget %d / %d", flow, cr, cw, budgetR, budgetW)
		}
	}
	key := func(i int) string { return fmt.Sprintf("costprofilekey%04d", i) }
	n := 0
	next := func() string { n++; return key(n) }
	ok := func(name string, err error) {
		t.Helper()
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
	}

	measure("GetProfileRelationship", 6, 0, func(w wired) {
		_, err := w.graph.GetProfileRelationship(ctx, me, target)
		ok("GetProfileRelationship", err)
	}, func(w wired) {
		_, err := w.graph.GetProfileRelationship(ctx, me, target)
		ok("GetProfileRelationship warm", err)
	})
	measure("GetRelationships (20 ids)", 10, 0, func(w wired) {
		_, err := w.graph.GetRelationships(ctx, me, uids[3:23])
		ok("GetRelationships", err)
	}, func(w wired) {
		_, err := w.graph.GetRelationships(ctx, me, uids[3:23])
		ok("GetRelationships warm", err)
	})
	measure("Follow", 12, 6, func(w wired) {
		_, err := w.graph.Follow(ctx, me, next(), target)
		ok("Follow", err)
	}, nil)
	measure("Follow replay (same key)", 12, 6, func(w wired) {
		k := next()
		_, err := w.graph.Follow(ctx, me, k, other)
		ok("Follow other", err)
		ops.take()
		_, err = w.graph.Follow(ctx, me, k, other)
		ok("Follow replay", err)
	}, nil)
	measure("Unfollow", 12, 6, func(w wired) {
		_, err := w.graph.Unfollow(ctx, me, next(), target)
		ok("Unfollow", err)
	}, nil)
	measure("Follow request (protected)", 12, 6, func(w wired) {
		_, err := w.graph.Follow(ctx, me, next(), "uid-priv")
		ok("Follow request", err)
	}, nil)
	measure("Accept follow request", 14, 8, func(w wired) {
		_, err := w.graph.RespondToFollowRequest(ctx, "uid-priv", next(), me, true)
		ok("Accept", err)
	}, nil)
	measure("Mute", 8, 4, func(w wired) {
		_, err := w.graph.Mute(ctx, me, next(), other)
		ok("Mute", err)
	}, nil)
	measure("Unmute", 8, 4, func(w wired) {
		_, err := w.graph.Unmute(ctx, me, next(), other)
		ok("Unmute", err)
	}, nil)
	measure("Block (mutual follows)", 14, 10, func(w wired) {
		_, err := w.graph.Block(ctx, me, next(), other)
		ok("Block", err)
	}, nil)
	measure("Unblock", 10, 6, func(w wired) {
		_, err := w.graph.Unblock(ctx, me, next(), other)
		ok("Unblock", err)
	}, nil)
	measure("ListFollowers (page of 20)", 45, 0, func(w wired) {
		_, err := w.graph.ListFollowers(ctx, me, target, 20, "")
		ok("ListFollowers", err)
	}, func(w wired) {
		_, err := w.graph.ListFollowers(ctx, me, target, 20, "")
		ok("ListFollowers warm", err)
	})
	measure("ListFollowing (page of 20)", 30, 0, func(w wired) {
		_, err := w.graph.ListFollowing(ctx, me, me, 20, "")
		ok("ListFollowing", err)
	}, func(w wired) {
		_, err := w.graph.ListFollowing(ctx, me, me, 20, "")
		ok("ListFollowing warm", err)
	})
	measure("ListMutuals (10 of 11 followed)", 30, 0, func(w wired) {
		_, err := w.graph.ListMutuals(ctx, me, target, 20, "")
		ok("ListMutuals", err)
	}, func(w wired) {
		_, err := w.graph.ListMutuals(ctx, me, target, 20, "")
		ok("ListMutuals warm", err)
	})
	measure("ListBlockedUsers", 10, 0, func(w wired) {
		_, err := w.graph.ListBlockedUsers(ctx, me, 20, "")
		ok("ListBlockedUsers", err)
	}, nil)
	measure("ListSuggestedUsers (10)", 40, 0, func(w wired) {
		_, err := w.graph.ListSuggestedUsers(ctx, uids[23], 10)
		ok("ListSuggestedUsers", err)
	}, func(w wired) {
		_, err := w.graph.ListSuggestedUsers(ctx, uids[23], 10)
		ok("ListSuggestedUsers warm", err)
	})

	var b strings.Builder
	fmt.Fprintf(&b, "\n| Flow | Cold reads | Cold writes | Warm reads | Warm writes | Budget (r/w) |\n|---|---|---|---|---|---|\n")
	for _, r := range rows {
		warmR, warmW := "-", "-"
		if r.warmR >= 0 {
			warmR, warmW = fmt.Sprint(r.warmR), fmt.Sprint(r.warmW)
		}
		fmt.Fprintf(&b, "| %s | %d | %d | %s | %s | %d/%d |\n", r.flow, r.coldR, r.coldW, warmR, warmW, r.budgetR, r.budgetW)
	}
	t.Log(b.String())
}
