package main

import (
	"bytes"
	"context"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

type fakeCountVerifier struct {
	rep   graph.CountReport
	err   error
	write bool
}

func (f *fakeCountVerifier) VerifyCounts(_ context.Context, _ string, write bool) (graph.CountReport, error) {
	f.write = write
	return f.rep, f.err
}

func TestGraphVerify(t *testing.T) {
	cases := []struct {
		name  string
		rep   graph.CountReport
		write bool
		want  string
	}{
		{"in step", graph.CountReport{StoredFollowers: 2, CountedFollowers: 2, StoredFollowing: 1, CountedFollowing: 1, FollowingArrayEntries: 1}, false, "in step"},
		{"drift dry run", graph.CountReport{StoredFollowers: -3, CountedFollowers: 2}, false, "drift found"},
		{"repaired", graph.CountReport{StoredFollowers: -3, CountedFollowers: 2, Repaired: true}, true, "repaired"},
		{"array only", graph.CountReport{StoredFollowing: 1, CountedFollowing: 1, FollowingArrayEntries: 2}, false, "following array differs"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f := &fakeCountVerifier{rep: tc.rep}
			var out bytes.Buffer
			if err := graphVerify(context.Background(), &backends{graphCounts: f}, "uid-a", tc.write, &out); err != nil {
				t.Fatal(err)
			}
			if !strings.Contains(out.String(), tc.want) || f.write != tc.write {
				t.Fatalf("out = %q (write=%v), want %q", out.String(), f.write, tc.want)
			}
			if strings.Contains(out.String(), "uid-a") {
				t.Fatal("output names the uid")
			}
		})
	}
	if err := graphVerify(context.Background(), &backends{graphCounts: &fakeCountVerifier{err: graph.ErrUserNotFound}}, "x", false, &bytes.Buffer{}); err == nil {
		t.Fatal("missing user: want an error")
	}
}
