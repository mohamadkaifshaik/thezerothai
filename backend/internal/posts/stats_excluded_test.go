package posts

import (
	"reflect"
	"testing"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/shardcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// excludingStats is recStats that leaves some actors out of the creator stats (identity.ActorExcluder).
type excludingStats struct {
	recStats
	excluded map[string]bool
}

func (e *excludingStats) ExcludesActor(uid string) bool { return e.excluded[uid] }

// shardSets records the data of every Set staged on a counter shard.
type shardSets struct {
	counterBatch
	data []map[string]any
}

func (b *shardSets) Set(ref *firestore.DocumentRef, data interface{}, opts ...firestore.SetOption) store.Batch {
	b.counterBatch.Set(ref, data, opts...)
	if m, ok := data.(map[string]any); ok && ref.Parent != nil && ref.Parent.ID == ViewShardsSubcollection {
		b.data = append(b.data, m)
	}
	return b
}

// shardFields are the field names one shard write increments.
func shardFields(t *testing.T, b *shardSets) map[string]bool {
	t.Helper()
	if len(b.data) != 1 {
		t.Fatalf("shard writes = %d, want 1", len(b.data))
	}
	out := map[string]bool{}
	for k := range b.data[0] {
		out[k] = true
	}
	return out
}

// A hot like, repost, reply or quote by an excluded actor marks its excluded field in the same shard write; anyone
// else's does not, and a cold write is unchanged (StageDaily drops it there).
func TestStageCounter_MarksExcludedActors(t *testing.T) {
	r := NewFirestoreRepo(&firestore.Client{})
	r.SetHotCounterThreshold(10)
	r.w.Stats = &excludingStats{excluded: map[string]bool{"seed": true}}

	for _, tc := range []struct {
		name     string
		stage    func(b store.Batch, actor string) func()
		excluded string
	}{
		{"like", func(b store.Batch, a string) func() { return r.StageLikeCount(b, hotPID, a, 1, 50) }, "excludedLikeCount"},
		{"unlike", func(b store.Batch, a string) func() { return r.StageLikeCount(b, hotPID, a, -1, 50) }, "excludedLikeCount"},
		{"repost", func(b store.Batch, a string) func() { return r.StageRepostCount(b, hotPID, a, 1, 50) }, "excludedRepostCount"},
		{"reply", func(b store.Batch, a string) func() {
			return r.stageChildCounter(b, hotPID, replyCountField, a, 50, false)
		}, "excludedReplyCount"},
		{"quote", func(b store.Batch, a string) func() {
			return r.stageChildCounter(b, hotPID, quoteCountField, a, 50, false)
		}, "excludedQuoteCount"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b := &shardSets{}
			tc.stage(b, "seed")
			if f := shardFields(t, b); !f[tc.excluded] || len(f) != 2 {
				t.Fatalf("seed: shard fields = %v, want the counter and %s", f, tc.excluded)
			}
			b = &shardSets{}
			tc.stage(b, "fan")
			if f := shardFields(t, b); f[tc.excluded] || len(f) != 1 {
				t.Fatalf("fan: shard fields = %v, want the counter only", f)
			}
		})
	}

	// Shares are no engagement: never marked.
	b := &shardSets{}
	r.StageShareCount(b, hotPID, 1, 50)
	if f := shardFields(t, b); len(f) != 1 {
		t.Fatalf("share: shard fields = %v", f)
	}
	// Cold: the plain Update, no shard.
	b = &shardSets{}
	r.StageLikeCount(b, hotPID, "seed", 1, 1)
	if len(b.data) != 0 || len(b.updates) != 1 {
		t.Fatalf("cold seed like: shards %v updates %v", b.data, b.updates)
	}
	// A writer that excludes nobody (or no Stats) marks nothing.
	r.w.Stats = &recStats{}
	b = &shardSets{}
	r.StageLikeCount(b, hotPID, "seed", 1, 50)
	if f := shardFields(t, b); len(f) != 1 {
		t.Fatalf("no excluder: shard fields = %v", f)
	}
}

// The fold subtracts the excluded fields from the creator stat, drains them off the shard, and never writes them onto
// the post: the post's likeCount still counts the seed account's like.
func TestFold_ExcludedFields(t *testing.T) {
	data := map[string]any{"likeCount": int64(3), "excludedLikeCount": int64(2), "replyCount": int64(1), "excludedReplyCount": int64(1)}
	if n := engagementOfShard(data); n != 1 {
		t.Fatalf("engagementOfShard = %d, want 1 (4 engagements, 3 by excluded actors)", n)
	}
	post := (&firestore.Client{}).Collection("posts").Doc("p1")
	shard := viewShards.ShardRef(post, 2)
	rec := &recUpdates{}
	shardcount.StageDeltaFold(dropOnParent{Batch: rec, parent: post.Path}, post, []shardcount.Shard{{Ref: shard, Data: data}}, append(counterFoldsOf(data), markerFolds...)...)
	if len(rec.paths) != 2 || len(rec.ups[0]) != 4 {
		t.Fatalf("updates = %v %+v, want a 4-field shard drain and the post", rec.paths, rec.ups)
	}
	got := map[string]any{}
	for _, u := range rec.ups[1] {
		got[shardcount.Key(u.FieldPath)] = u.Value
	}
	want := map[string]any{"likeCount": firestore.Increment(int64(3)), "replyCount": firestore.Increment(int64(1))}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("post update = %v, want %v", got, want)
	}
}

// A repair of likeCount drains excludedLikeCount with it, so a later fold never subtracts a like that is already gone.
func TestStageSetCountersDrainsExcluded(t *testing.T) {
	post := (&firestore.Client{}).Collection("posts").Doc("p1")
	shard := viewShards.ShardRef(post, 0)
	rec := &recUpdates{}
	stageSetCounter(rec, post, []shardcount.Shard{{Ref: shard, Data: map[string]any{
		"likeCount": int64(3), "excludedLikeCount": int64(1), "excludedRepostCount": int64(1),
	}}}, likeCountField, 9)
	if len(rec.ups) != 2 || len(rec.ups[1]) != 2 || shardcount.Key(rec.ups[1][1].FieldPath) != shardcount.Key(excludedLikeCountField) {
		t.Fatalf("updates = %+v, want the post set and a shard drain of likeCount and excludedLikeCount", rec.ups)
	}
}
