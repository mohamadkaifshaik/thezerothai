package timeline

import (
	"fmt"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/protobuf/proto"

	timelinev1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// withoutTokens is resp with each token replaced by whether it was set: tokens are sealed with a random nonce, so two
// equal answers never carry equal token bytes.
func withoutTokens(resp *timelinev1.GetHomeTimelineResponse) *timelinev1.GetHomeTimelineResponse {
	c := proto.Clone(resp).(*timelinev1.GetHomeTimelineResponse)
	set := func(tok string) string { return fmt.Sprint(tok != "") }
	c.SinceToken, c.NextPageToken, c.GapPageToken = set(c.SinceToken), set(c.NextPageToken), set(c.GapPageToken)
	return c
}

// batchedPosts adds posts.AuthorRecentBatcher to the fake and counts which lookup path Home takes.
type batchedPosts struct {
	*fakePosts
	batches, singles atomic.Int64
}

func (b *batchedPosts) AuthorRecent(a string) (posts.Recent, bool) {
	b.singles.Add(1)
	return b.fakePosts.AuthorRecent(a)
}

func (b *batchedPosts) AuthorRecentMany(authors []string) ([]posts.Recent, []bool) {
	b.batches.Add(1)
	recents, oks := make([]posts.Recent, len(authors)), make([]bool, len(authors))
	for i, a := range authors {
		recents[i], oks[i] = b.fakePosts.AuthorRecent(a)
	}
	return recents, oks
}

// TestHomeBatchedAuthorRecentMatchesPerAuthor pins that a posts reader implementing AuthorRecentBatcher gives Home the
// same responses (cold open, cached reopen, refresh) as per-author AuthorRecent lookups, in one batched call per request.
func TestHomeBatchedAuthorRecentMatchesPerAuthor(t *testing.T) {
	t.Parallel()
	build := func(batched bool) (*rig, *batchedPosts) {
		r := newRig(t)
		var bp *batchedPosts
		if batched {
			bp = &batchedPosts{fakePosts: r.posts}
			r.srv.deps.Posts = bp
		}
		authors := r.follow("me", 120)
		for i, a := range authors {
			var mine []*posts.Post
			for j := range 1 + i%25 { // some authors past MaxRecent (truncated entries), most not
				mine = append(mine, r.posts.add(a, r.ms(-time.Duration(i*37+j*11)*time.Minute)))
			}
			if i%2 == 0 { // half the authors have a fresh author-recent entry: complete, or truncated past MaxRecent
				sortDesc(mine)
				r.posts.StoreAuthorRecent(a, mine, len(mine) > posts.MaxRecent, r.clock.Now())
			}
		}
		return r, bp
	}
	plain, _ := build(false)
	batch, bp := build(true)
	steps := []func(r *rig, prev string) (string, proto.Message){
		func(r *rig, _ string) (string, proto.Message) { // cold open: fills the author-recent entries
			resp := r.mustHome("", "", 30)
			return resp.SinceToken, withoutTokens(resp)
		},
		func(r *rig, _ string) (string, proto.Message) { // reopen inside the TTL: served from the entries
			r.clock.Advance(5 * time.Second)
			resp := r.mustHome("", "", 30)
			return resp.SinceToken, withoutTokens(resp)
		},
		func(r *rig, since string) (string, proto.Message) { // refresh from the reopen's since_token
			r.clock.Advance(20 * time.Second)
			r.posts.add("f3", r.ms(-time.Second))
			resp := r.mustHome(since, "", 30)
			return resp.SinceToken, withoutTokens(resp)
		},
	}
	var ps, bs string
	queries := make([]int, len(steps))
	for i, step := range steps {
		var pm, bm proto.Message
		ps, pm = step(plain, ps)
		bs, bm = step(batch, bs)
		queries[i] = batch.posts.queryCount("ByAuthors")
		if pq := plain.posts.queryCount("ByAuthors"); pq != queries[i] {
			t.Fatalf("step %d: %d chunk queries so far with the batch, %d per author", i, queries[i], pq)
		}
		if !proto.Equal(pm, bm) {
			t.Fatalf("step %d: batched Home response differs from per-author lookups\nplain: %v\nbatch: %v", i, pm, bm)
		}
	}
	// Complete entries cover a cold open, so its chunks hold only the authors without one: fewer queries than one
	// chunk per 30 of the 121 home authors (5). Otherwise this test would not exercise the entries at all.
	if queries[0] >= 5 {
		t.Fatalf("the cold open made %d chunk queries: the author-recent entries were not used", queries[0])
	}
	if got := bp.batches.Load(); got != int64(len(steps)) {
		t.Fatalf("AuthorRecentMany calls = %d, want one per Home request (%d)", got, len(steps))
	}
	if got := bp.singles.Load(); got != 0 {
		t.Fatalf("Home made %d single AuthorRecent lookups alongside the batch", got)
	}
}
