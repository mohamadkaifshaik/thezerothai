package identity

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ticks"
)

const (
	// tickTTL is how long a users/{uid} tick read is served from this instance's cache (global constraint: 60 s).
	tickTTL = 60 * time.Second
	// tickCacheMax bounds the tick cache. Entries are a few dozen bytes, so 50,000 are a few MiB. Past it the least
	// recently used entries are evicted, one per new entry (never the whole cache at once, which made every account miss
	// and reread together).
	tickCacheMax = 50_000
	// tickGetChunk is the most users/{uid} refs FirestoreTickGetter sends in one GetAll.
	tickGetChunk = 100
)

// TickRecord is what a users/{uid} document says about its tick. The zero value (no document) is an inactive account
// without a tick.
type TickRecord struct {
	// Active: users/{uid}.status is ACTIVE. Any other status, or no document, shows no tick.
	Active bool
	// Brand: users/{uid}.verified, the team-verified brand (written only by opsctl).
	Brand bool
	// PlusUntil: users/{uid}.plusUntil, the end of paid access (written only by billing); zero = none.
	PlusUntil time.Time
}

type tickEntry struct {
	rec       TickRecord
	fetchedAt time.Time
}

// TickSource answers which tick each account shows now, from one batched read of the uncached users docs and a 60 s
// in-process cache. One per process; safe for concurrent use.
type TickSource struct {
	get      func(ctx context.Context, uids []string) (map[string]TickRecord, error)
	now      func() time.Time
	override func(uid string) bool // dev only: true shows the blue tick without a subscription; nil in prod

	// cache bounds memory by LRU eviction only (no TTL of its own): freshness is fetchedAt against now, so the
	// injected clock decides it.
	cache *cache.LRU[string, tickEntry]
}

// NewTickSource builds a TickSource. get reads the records of the given distinct, non-empty uids (FirestoreTickGetter in
// prod); a uid it returns nothing for has no users doc. now is the clock (time.Now when nil). override may be nil.
func NewTickSource(get func(ctx context.Context, uids []string) (map[string]TickRecord, error), now func() time.Time, override func(uid string) bool) *TickSource {
	if now == nil {
		now = time.Now
	}
	return &TickSource{get: get, now: now, override: override, cache: cache.New[string, tickEntry](tickCacheMax, 0)}
}

// TicksFor returns the tick of every distinct non-empty uid in uids (TickNone included). Uids cached within the last
// 60 s are answered from the cache; the rest are read in one getter call. The tick is evaluated against now() at answer
// time, so a plusUntil that passes inside the cache window drops the tick on time. A getter error is returned as is and
// nothing from that read is cached.
func (t *TickSource) TicksFor(ctx context.Context, uids []string) (map[string]ticks.Tick, error) {
	now := t.now()
	recs := make(map[string]TickRecord, len(uids))
	var miss []string
	missing := make(map[string]struct{})

	for _, uid := range uids {
		if uid == "" {
			continue
		}
		if _, ok := recs[uid]; ok {
			continue
		}
		if _, ok := missing[uid]; ok {
			continue
		}
		if e, ok := t.cache.Get(uid); ok && now.Sub(e.fetchedAt) < tickTTL {
			recs[uid] = e.rec
			continue
		}
		missing[uid] = struct{}{}
		miss = append(miss, uid)
	}

	if len(miss) > 0 {
		// The read holds no lock: concurrent misses of the same uid may both read, which is harmless.
		got, err := t.get(ctx, miss)
		if err != nil {
			return nil, err
		}
		for _, uid := range miss {
			rec := got[uid] // absent: no users doc, cached as inactive so a deleted author is not reread every response
			t.cache.Set(uid, tickEntry{rec: rec, fetchedAt: now})
			recs[uid] = rec
		}
	}

	out := make(map[string]ticks.Tick, len(recs))
	for uid, rec := range recs {
		out[uid] = t.tickOf(uid, rec, now)
	}
	return out, nil
}

// tickOf: only an active account has a tick; brand wins; otherwise a future plusUntil (or the dev override) is blue.
func (t *TickSource) tickOf(uid string, rec TickRecord, now time.Time) ticks.Tick {
	switch {
	case !rec.Active:
		return ticks.TickNone
	case rec.Brand:
		return ticks.TickBrand
	case rec.PlusUntil.After(now), t.override != nil && t.override(uid):
		return ticks.TickPerson
	default:
		return ticks.TickNone
	}
}

// FirestoreTickGetter reads users/{uid} for each uid with GetAll, at most tickGetChunk refs per call. A missing document
// yields no record. It only reads: plusUntil and verified are written by billing and opsctl, never by identity.
func FirestoreTickGetter(client *firestore.Client) func(context.Context, []string) (map[string]TickRecord, error) {
	return func(ctx context.Context, uids []string) (map[string]TickRecord, error) {
		out := make(map[string]TickRecord, len(uids))
		for start := 0; start < len(uids); start += tickGetChunk {
			chunk := uids[start:min(start+tickGetChunk, len(uids))]
			refs := make([]*firestore.DocumentRef, len(chunk))
			for i, uid := range chunk {
				refs[i] = client.Collection(usersCollection).Doc(uid)
			}
			snaps, err := client.GetAll(ctx, refs)
			if err != nil {
				return nil, fmt.Errorf("identity: get ticks: %w", err)
			}
			for i, snap := range snaps {
				if !snap.Exists() {
					continue
				}
				var d userDoc
				if err := snap.DataTo(&d); err != nil {
					return nil, fmt.Errorf("identity: decode tick entry %d: %w", start+i, err)
				}
				out[chunk[i]] = TickRecord{
					Active:    statusFromString(d.Status) == AccountStatusActive,
					Brand:     d.Verified,
					PlusUntil: derefTime(d.PlusUntil),
				}
			}
		}
		return out, nil
	}
}
