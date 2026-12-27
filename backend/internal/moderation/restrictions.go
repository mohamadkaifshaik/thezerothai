// restrictions.go is the per-instance cache of accountRestrictions/{uid} the API's restriction check reads, so an
// active account costs at most one read per RestrictionTTL per instance.
package moderation

import (
	"context"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
)

// RestrictionTTL is how long an instance trusts a read summary: a new restriction, or an overturned one, takes effect
// within this long on every instance, and at once on the one that wrote it (Forget).
const RestrictionTTL = 60 * time.Second

// maxCachedRestrictions bounds the cache; past it the least recently used entry is evicted per new one (never the
// whole cache at once, which made every cached account reread together).
const maxCachedRestrictions = 50_000

// RestrictionSource reads one account's summary (FirestoreRepo implements it).
type RestrictionSource interface {
	Restrictions(ctx context.Context, uid string) (Restrictions, error)
}

type cachedRestrictions struct {
	r  Restrictions
	at time.Time
}

// RestrictionCache caches a RestrictionSource for RestrictionTTL. Safe for concurrent use.
type RestrictionCache struct {
	src RestrictionSource
	now func() time.Time
	// m bounds memory by LRU eviction only (no TTL of its own): freshness is the entry's read time against now.
	m *cache.LRU[string, cachedRestrictions]
}

// NewRestrictionCache wraps src; now nil means time.Now.
func NewRestrictionCache(src RestrictionSource, now func() time.Time) *RestrictionCache {
	if now == nil {
		now = time.Now
	}
	return &RestrictionCache{src: src, now: now, m: cache.New[string, cachedRestrictions](maxCachedRestrictions, 0)}
}

// Get returns uid's summary, from the cache when it is younger than RestrictionTTL. A read error is returned and not
// cached.
func (c *RestrictionCache) Get(ctx context.Context, uid string) (Restrictions, error) {
	now := c.now()
	v, ok := c.m.Get(uid)
	if ok && now.Sub(v.at) < RestrictionTTL {
		return v.r, nil
	}
	r, err := c.src.Restrictions(ctx, uid)
	if err != nil {
		return Restrictions{}, err
	}
	c.m.Set(uid, cachedRestrictions{r: r, at: now})
	return r, nil
}

// Forget drops uid's summary, so this instance's next call reads the one just written
// (FirestoreRepo.WithRestrictionsChanged).
func (c *RestrictionCache) Forget(uid string) { c.m.Delete(uid) }
