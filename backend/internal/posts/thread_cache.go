package posts

import (
	"context"
	"fmt"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
)

const (
	// threadPollTTL is how long the newest rows of a thread answer a first page. The app polls an open thread every 8 s,
	// so without sharing every viewer repeats one query per poll. STALENESS BOUND: a reply, a delete or a hide made on
	// another instance shows up here within threadPollTTL; one made on this instance shows at once (threadCache.forget).
	threadPollTTL = 5 * time.Second
	// threadPagingTTL is how long the same rows answer the later pages of the top sort, which read the list again from its
	// start (thread_top_seen.go). It is the bound every cached post already has (CACHE_TTL).
	threadPagingTTL = 60 * time.Second
	// threadCacheEntries bounds the cached lists. One holds at most topSortReadMax rows.
	threadCacheEntries = 200
	// threadLoadTimeout bounds a shared read, which runs detached from the first caller's cancellation.
	threadLoadTimeout = 5 * time.Second
	// topSortReadMax is the longest read of the frozen top window: every reply it hands out plus one page.
	topSortReadMax = ThreadTopFrozenReplies + ThreadMaxPageSize
)

// threadList names one cached list of a conversation.
type threadList string

const (
	threadChronological threadList = "chrono"
	threadNewest        threadList = "newest"
	threadTop           threadList = "top"
	threadAuthor        threadList = "author"
)

type threadKey struct {
	root string
	list threadList
}

func (k threadKey) flight(asked int) string { return fmt.Sprintf("%s|%s|%d", k.root, k.list, asked) }

// threadRows is the head of one list as read from Firestore: the first `asked` rows, or all of them when there are fewer.
// It is shared between requests and never mutated.
type threadRows struct {
	rows     []*Post
	asked    int
	loadedAt time.Time
}

// answers reports whether the rows hold the first n of the list at now, read at most maxAge ago.
func (r threadRows) answers(n int, now time.Time, maxAge time.Duration) bool {
	age := now.Sub(r.loadedAt)
	return age >= 0 && age < maxAge && (r.asked >= n || len(r.rows) < r.asked)
}

// first is the first n rows (fewer when the list is shorter).
func (r threadRows) first(n int) []*Post { return r.rows[:min(n, len(r.rows)):min(n, len(r.rows))] }

// threadCache shares the head of each thread's lists between viewers. It holds rows exactly as stored: nothing in it
// depends on who asked, and GetThread applies every per-viewer rule (blocks, mutes, private accounts, moderation,
// author status) to the rows it returns, as it does to freshly read ones.
type threadCache struct {
	lru *cache.LRU[threadKey, threadRows]
	sf  singleflight.Group
	now func() time.Time

	mu sync.Mutex
	// forgotten is when this instance last changed a conversation, kept for threadPagingTTL: a read that started before
	// the change must not be cached after it.
	forgotten map[string]time.Time
	// flights are the reads in progress of a conversation, so forget can detach later callers from them.
	flights map[string]map[string]int
}

func newThreadCache(now func() time.Time) *threadCache {
	return &threadCache{
		lru: cache.New[threadKey, threadRows](threadCacheEntries, threadPagingTTL), now: now,
		forgotten: map[string]time.Time{}, flights: map[string]map[string]int{},
	}
}

// load returns at least the first need rows of k's list (fewer when the list is shorter): from the cache when it was
// read at most maxAge ago, else through read, which is asked for `ask` rows (>= need). Concurrent callers share one read.
func (c *threadCache) load(ctx context.Context, k threadKey, need, ask int, maxAge time.Duration, read func(ctx context.Context, limit int) ([]*Post, error)) (threadRows, error) {
	if r, ok := c.lru.Get(k); ok && r.answers(need, c.now(), maxAge) {
		return r, nil
	}
	flight := k.flight(ask)
	c.track(k.root, flight, 1)
	defer c.track(k.root, flight, -1)
	v, err, _ := c.sf.Do(flight, func() (any, error) {
		if r, ok := c.lru.Get(k); ok && r.answers(ask, c.now(), threadPollTTL) {
			// The previous leader filled it between our get and Do. Callers of one flight may differ in need and maxAge, so
			// it must hold for the strictest of them.
			return r, nil
		}
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), threadLoadTimeout)
		defer cancel()
		at := c.now()
		rows, err := read(rctx, ask)
		if err != nil {
			return threadRows{}, err
		}
		r := threadRows{rows: rows, asked: ask, loadedAt: at}
		c.store(k, r)
		return r, nil
	})
	if err != nil {
		return threadRows{}, err
	}
	return v.(threadRows), nil
}

func (c *threadCache) store(k threadKey, r threadRows) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if at, ok := c.forgotten[k.root]; ok && !at.Before(r.loadedAt) {
		return
	}
	c.lru.Set(k, r)
}

// forget drops every cached list of a conversation after this instance changed it. A read already in progress is not
// cached, and callers from now on start their own.
func (c *threadCache) forget(root string) {
	if root == "" {
		return
	}
	now := c.now()
	c.mu.Lock()
	for id, at := range c.forgotten {
		if now.Sub(at) >= threadPagingTTL {
			delete(c.forgotten, id)
		}
	}
	c.forgotten[root] = now
	for flight := range c.flights[root] {
		c.sf.Forget(flight)
	}
	for _, l := range []threadList{threadChronological, threadNewest, threadTop, threadAuthor} {
		c.lru.Delete(threadKey{root, l})
	}
	c.mu.Unlock()
}

func (c *threadCache) track(root, flight string, n int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	m := c.flights[root]
	if m == nil {
		m = map[string]int{}
		c.flights[root] = m
	}
	if m[flight] += n; m[flight] <= 0 {
		delete(m, flight)
	}
	if len(m) == 0 {
		delete(c.flights, root)
	}
}

// threadHead is load for GetThread: rows this instance changed since they were read (a like, a poll vote, a share) are
// replaced by its own newer copy, so a viewer never sees their like undone by a shared page. The rows are never written
// back over that copy: only a fresh read fills the post cache.
func (s *service) threadHead(ctx context.Context, k threadKey, need, ask int, maxAge time.Duration, read func(ctx context.Context, limit int) ([]*Post, error)) (threadRows, error) {
	r, err := s.threads.load(ctx, k, need, ask, maxAge, func(ctx context.Context, limit int) ([]*Post, error) {
		readAt := s.now()
		rows, err := read(ctx, limit)
		if err != nil {
			return nil, err
		}
		s.fill(rows, readAt)
		return rows, nil
	})
	if err != nil {
		return threadRows{}, err
	}
	fresh := make([]*Post, len(r.rows))
	for i, p := range r.rows {
		if own, ok := s.cache.GetPost(p.ID); ok {
			p = own
		}
		fresh[i] = p
	}
	r.rows = fresh
	return r, nil
}
