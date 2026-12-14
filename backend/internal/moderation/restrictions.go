// restrictions.go is the per-instance cache of accountRestrictions/{uid} the API's restriction check reads, so an
// active account costs at most one read per RestrictionTTL per instance.
package moderation

import (
	"context"
	"sync"
	"time"
)

// RestrictionTTL is how long an instance trusts a read summary: a new restriction, or an overturned one, takes effect
// within this long.
const RestrictionTTL = 60 * time.Second

// maxCachedRestrictions bounds the cache; past it the cache starts over (a burst of reads, never unbounded memory).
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
	mu  sync.Mutex
	m   map[string]cachedRestrictions
}

// NewRestrictionCache wraps src; now nil means time.Now.
func NewRestrictionCache(src RestrictionSource, now func() time.Time) *RestrictionCache {
	if now == nil {
		now = time.Now
	}
	return &RestrictionCache{src: src, now: now, m: map[string]cachedRestrictions{}}
}

// Get returns uid's summary, from the cache when it is younger than RestrictionTTL. A read error is returned and not
// cached.
func (c *RestrictionCache) Get(ctx context.Context, uid string) (Restrictions, error) {
	now := c.now()
	c.mu.Lock()
	v, ok := c.m[uid]
	c.mu.Unlock()
	if ok && now.Sub(v.at) < RestrictionTTL {
		return v.r, nil
	}
	r, err := c.src.Restrictions(ctx, uid)
	if err != nil {
		return Restrictions{}, err
	}
	c.mu.Lock()
	if len(c.m) >= maxCachedRestrictions {
		c.m = map[string]cachedRestrictions{}
	}
	c.m[uid] = cachedRestrictions{r: r, at: now}
	c.mu.Unlock()
	return r, nil
}
