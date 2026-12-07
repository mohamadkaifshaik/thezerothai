package search

import (
	"context"
	"errors"
	"fmt"
	"hash/fnv"
	"slices"
	"strings"
	"sync"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// hiddenCollection is the subcollection users/{uid}/exploreHidden, one doc per hidden post (doc id = post id).
	hiddenCollection = "exploreHidden"
	// hiddenRetention is how long a Not-interested record lives (TTL field expireAt).
	hiddenRetention = 90 * 24 * time.Hour
	// hiddenReadLimit is how many of the newest records feed the ranking.
	hiddenReadLimit = 500
	// hiddenTTL is the per-uid instance cache of the hidden set.
	hiddenTTL = 60 * time.Second
	// hiddenCacheEntries is the per-instance capacity of that cache.
	hiddenCacheEntries = 10_000
	// maxDocIDBytes is Firestore's document id limit.
	maxDocIDBytes = 1500
)

// HiddenStore is the Not-interested record store (users/{uid}/exploreHidden/{postID}).
type HiddenStore interface {
	// Add records h; repeating it for the same post is a no-op that keeps the first CreatedAt.
	Add(ctx context.Context, uid string, h HiddenPost) error
	// Newest returns at most n records, newest CreatedAt first.
	Newest(ctx context.Context, uid string, n int) ([]HiddenPost, error)
}

type firestoreHidden struct{ fs *firestore.Client }

// NewFirestoreHiddenStore returns the Firestore HiddenStore. Newest orders by the automatic single-field index on createdAt.
func NewFirestoreHiddenStore(c *firestore.Client) HiddenStore { return &firestoreHidden{fs: c} }

func (s *firestoreHidden) col(uid string) *firestore.CollectionRef {
	return s.fs.Collection("users").Doc(uid).Collection(hiddenCollection)
}

func (s *firestoreHidden) Add(ctx context.Context, uid string, h HiddenPost) error {
	created := h.CreatedAt.UTC()
	_, err := s.col(uid).Doc(h.PostID).Create(ctx, map[string]any{
		"authorId":  h.AuthorID,
		"createdAt": created,
		"expireAt":  created.Add(hiddenRetention),
	})
	if err != nil && status.Code(err) != codes.AlreadyExists { // the first record wins
		return fmt.Errorf("search: add hidden post: %w", err)
	}
	return nil
}

func (s *firestoreHidden) Newest(ctx context.Context, uid string, n int) ([]HiddenPost, error) {
	snaps, err := s.col(uid).OrderBy("createdAt", firestore.Desc).Limit(n).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("search: read hidden posts: %w", err)
	}
	out := make([]HiddenPost, 0, len(snaps))
	for _, d := range snaps {
		var rec struct {
			AuthorID  string    `firestore:"authorId"`
			CreatedAt time.Time `firestore:"createdAt"`
		}
		if err := d.DataTo(&rec); err != nil {
			return nil, fmt.Errorf("search: decode hidden post: %w", err)
		}
		out = append(out, HiddenPost{PostID: d.Ref.ID, AuthorID: rec.AuthorID, CreatedAt: rec.CreatedAt})
	}
	return out, nil
}

// markNotInterested records that uid is not interested in postID. The post must be one uid may see (the filter SearchPosts
// applies); otherwise the same NOT_FOUND GetPost gives, so a caller cannot probe hidden posts. The write is idempotent and
// drops uid's cached hidden set so the next Explore read sees it.
func (r *postsRuntime) markNotInterested(ctx context.Context, uid, postID string) error {
	if r.hidden == nil {
		return apierr.New(connect.CodeUnimplemented, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "not interested is not available")
	}
	if !plausibleDocID(postID) { // Firestore would reject it as a document id: never a post, the same NOT_FOUND, no read
		return postNotFound()
	}
	got, err := r.d.Posts.GetMany(ctx, []string{postID})
	if errors.Is(err, posts.ErrInvalidID) { // an empty id or one with '/': never a post, the same NOT_FOUND
		return postNotFound()
	}
	if err != nil {
		return logger.RedactErrPosts(fmt.Errorf("search: read post: %w", err), []string{postID}, uid)
	}
	p := got[postID]
	if p == nil || p.Kind == posts.KindRepost { // Explore never lists a REPOST (its AuthorID is the reposter)
		return postNotFound()
	}
	fl, err := r.filter(ctx, uid, []*posts.Post{p}, false)
	if err != nil {
		return err
	}
	if len(fl.kept) == 0 {
		return postNotFound()
	}
	err = r.hidden.Add(ctx, uid, HiddenPost{PostID: p.ID, AuthorID: p.AuthorID, CreatedAt: r.d.Now()})
	if err != nil {
		return logger.RedactErrPosts(err, []string{postID}, uid)
	}
	r.hiddenGen.invalidate(uid, r.hiddenCache)
	return nil
}

// hiddenSet is uid's newest hiddenReadLimit Not-interested records, from the 60 s instance cache or one query. The
// caller gets its own copy (the cached slice is never handed out). A read that overlapped a write by uid on this
// instance is returned but not cached, so it cannot put a stale set back after the write's invalidation.
func (r *postsRuntime) hiddenSet(ctx context.Context, uid string) ([]HiddenPost, error) {
	if hs, ok := r.hiddenCache.Get(uid); ok {
		return slices.Clone(hs), nil
	}
	if r.hidden == nil {
		return nil, nil
	}
	gen := r.hiddenGen.load(uid)
	hs, err := r.hidden.Newest(ctx, uid, hiddenReadLimit)
	if err != nil {
		return nil, logger.RedactErr(err, uid)
	}
	r.hiddenGen.setIfUnchanged(uid, gen, r.hiddenCache, hs)
	return slices.Clone(hs), nil
}

// hiddenGenStripes is how many write generations hiddenGens keeps (uids share a stripe by hash).
const hiddenGenStripes = 256

// hiddenGens orders hidden-set cache fills against Not interested writes: a write bumps its uid's generation and drops
// the cache entry under mu; a read fills the cache only if the generation it saw before reading is still current, under
// the same mu. Uids sharing a stripe only cost a skipped fill. Bounded memory, no per-uid map.
type hiddenGens struct {
	mu  sync.Mutex
	gen [hiddenGenStripes]uint64
}

func hiddenStripe(uid string) int {
	h := fnv.New32a()
	_, _ = h.Write([]byte(uid))
	return int(h.Sum32() % hiddenGenStripes)
}

func (g *hiddenGens) load(uid string) uint64 {
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.gen[hiddenStripe(uid)]
}

func (g *hiddenGens) invalidate(uid string, c *cache.LRU[string, []HiddenPost]) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.gen[hiddenStripe(uid)]++
	c.Delete(uid)
}

func (g *hiddenGens) setIfUnchanged(uid string, seen uint64, c *cache.LRU[string, []HiddenPost], hs []HiddenPost) {
	g.mu.Lock()
	defer g.mu.Unlock()
	if g.gen[hiddenStripe(uid)] == seen {
		c.Set(uid, hs)
	}
}

// plausibleDocID reports whether id can be a Firestore document id: at most 1500 bytes, not "." or "..", not of the
// reserved __x__ shape. ("" and ids with '/' are left to the reader, which answers posts.ErrInvalidID.)
func plausibleDocID(id string) bool {
	if len(id) > maxDocIDBytes || id == "." || id == ".." {
		return false
	}
	return !(len(id) >= 4 && strings.HasPrefix(id, "__") && strings.HasSuffix(id, "__"))
}

// postNotFound is the NOT_FOUND GetPost gives for a missing, deleted or hidden post (same code, reason and text).
func postNotFound() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "post not found")
}
