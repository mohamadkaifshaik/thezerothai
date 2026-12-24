//go:build integration

package communities

import (
	"context"
	"fmt"
	"testing"
)

// TestRepo_JoinedAmong: JOINED members only, over more than one query.
func TestRepo_JoinedAmong(t *testing.T) {
	e := newListEnv(t)
	cid := "0000000000000000842"
	e.seedModsCommunity(t, cid)
	uids := []string{"owner", "b000", "nobody"}
	for i := range 40 {
		uids = append(uids, fmt.Sprintf("j%03d", i))
	}
	got, err := e.repo.JoinedAmong(context.Background(), cid, uids)
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 4 || !got["owner"] || !got["j000"] || !got["j002"] || got["b000"] {
		t.Errorf("joined = %v", got)
	}
}
