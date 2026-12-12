package search

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/singleflight"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// defaultPeopleLimit and maxPeopleLimit are SearchPeople's limit: 0 means 10, above 20 is clamped (D1 step 9).
	defaultPeopleLimit = 10
	maxPeopleLimit     = 20
	// prefixCacheTTL is the staleness bound of a prefix entry: a new handle, a rename or a status change
	// shows within 60 s on this instance.
	prefixCacheTTL = 60 * time.Second
	// defaultPrefixEntries is the cache size when the wiring gives none (CACHE_SEARCH_PREFIX_ENTRIES' default).
	defaultPrefixEntries = 2000
	// prefixLoadTimeout bounds one directory read of a prefix entry, which runs detached from the first caller's
	// cancellation because concurrent misses share it.
	prefixLoadTimeout = 5 * time.Second
)

// HandleDirectory is the one identity seam people search needs (identity.Directory satisfies it): the handle-prefix
// reader, at most 20 profiles, raw profiles including status.
type HandleDirectory interface {
	SearchHandles(ctx context.Context, prefix string, limit int) ([]identity.Profile, error)
}

// PeopleDeps wires SearchPeople (WithPeople).
type PeopleDeps struct {
	// Directory fills the prefix cache (identity owns users/*; search never queries it).
	Directory HandleDirectory
	// Graph answers the caller's social context from its 60 s snapshot cache.
	Graph graph.Reader
	// PrefixEntries is CACHE_SEARCH_PREFIX_ENTRIES; <= 0 means the default 2,000.
	PrefixEntries int
	// Prefixes, when set, is the shared prefix cache (NewPrefixCache) that other modules also read through (F36:
	// communities' SearchCommunityMembers); nil builds a private one over Directory with PrefixEntries.
	Prefixes *PrefixCache
}

// PrefixCache is the shared 60 s prefix cache over identity's handle-prefix query (F36 exposes it to communities
// through apiserver). It holds the RAW directory answer: profiles with their status, never filtered for a viewer, so
// one entry can serve every viewer and every module; each caller applies its own visibility rules after the read and
// must not edit the returned slice. Staleness bound: prefixCacheTTL from the fill, per instance.
//
// One entry per prefix remembers the limit it was read with. It answers any request it covers (prefixEntry.covers): a
// limit up to the one it was read with, or any limit once it holds every match. So typeahead (limit 5) after a results
// page (limit 10) reads nothing, and a narrower fill never replaces a wider entry. Concurrent misses for the same
// (prefix, limit) share one directory read (singleflight).
type PrefixCache struct {
	dir     HandleDirectory
	entries *cache.LRU[string, prefixEntry]
	sf      singleflight.Group
}

// prefixEntry is one prefix's raw directory answer and the limit it was read with. Never viewer scoped.
type prefixEntry struct {
	rows    []identity.Profile
	fetched int
}

// covers reports whether the entry answers a request for limit rows: it was read with at least limit, or it is
// complete (the directory returned fewer rows than it was asked for, so no other row matches).
func (e prefixEntry) covers(limit int) bool {
	return e.fetched >= limit || len(e.rows) < e.fetched
}

// first is the entry's first limit rows, capped so an append by a caller can never write into the shared array.
func (e prefixEntry) first(limit int) []identity.Profile {
	if len(e.rows) <= limit {
		return e.rows
	}
	return e.rows[:limit:limit]
}

// NewPrefixCache builds the cache over dir with at most entries keys (<= 0 means the default 2,000).
func NewPrefixCache(dir HandleDirectory, entries int) *PrefixCache {
	if entries <= 0 {
		entries = defaultPrefixEntries
	}
	return &PrefixCache{dir: dir, entries: cache.New[string, prefixEntry](entries, prefixCacheTTL)}
}

// Lookup is SearchHandles through the cache: prefix must already be lower-cased and validated, limit clamped 1..20 by
// the caller. It answers at most limit rows in handle order. hit reports a cache answer (0 reads). The returned slice
// is shared and read-only.
func (c *PrefixCache) Lookup(ctx context.Context, prefix string, limit int) (profiles []identity.Profile, hit bool, err error) {
	if e, ok := c.entries.Get(prefix); ok && e.covers(limit) {
		return e.first(limit), true, nil
	}
	v, err, _ := c.sf.Do(prefix+"/"+strconv.Itoa(limit), func() (any, error) {
		if e, ok := c.entries.Get(prefix); ok && e.covers(limit) { // the previous leader filled it meanwhile
			return e, nil
		}
		lctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), prefixLoadTimeout)
		defer cancel()
		rows, err := c.dir.SearchHandles(lctx, prefix, limit)
		if err != nil {
			return nil, err
		}
		e := prefixEntry{rows: rows, fetched: limit}
		// A narrower fill that finished after a wider one must not replace it.
		if old, ok := c.entries.Get(prefix); !ok || old.fetched <= e.fetched {
			c.entries.Set(prefix, e)
		}
		return e, nil
	})
	if err != nil {
		return nil, false, err
	}
	return v.(prefixEntry).first(limit), false, nil
}

// SearchHandles is Lookup without the hit flag, so *PrefixCache satisfies HandleDirectory-shaped seams.
func (c *PrefixCache) SearchHandles(ctx context.Context, prefix string, limit int) ([]identity.Profile, error) {
	profiles, _, err := c.Lookup(ctx, prefix, limit)
	return profiles, err
}

// people holds the SearchPeople dependencies and the shared prefix cache.
type people struct {
	graph graph.Reader
	// prefixes caches the RAW directory answer per prefix, shared by every viewer (PrefixCache).
	// Staleness bound: prefixCacheTTL (60 s) from the fill, per instance. The entry holds profiles with their status
	// and is filtered per viewer after the read, so no block, mute, follow or status of any viewer is ever cached in it
	// and an entry can safely serve two viewers who see different rows. The cached slices are read-only.
	prefixes *PrefixCache
}

func newPeople(d PeopleDeps) *people {
	pc := d.Prefixes
	if pc == nil {
		pc = NewPrefixCache(d.Directory, d.PrefixEntries)
	}
	return &people{graph: d.Graph, prefixes: pc}
}

// peopleLimit applies D1 step 9: negative is VALIDATION `limit`, 0 means 10, above 20 is clamped.
func peopleLimit(limit int32) (int, error) {
	switch {
	case limit < 0:
		return 0, apierr.Validation("limit", "limit must not be negative")
	case limit == 0:
		return defaultPeopleLimit, nil
	case limit > maxPeopleLimit:
		return maxPeopleLimit, nil
	}
	return int(limit), nil
}

// dropped counts the rows removed from one answer, by cause (logged as dropped_*, never the handles).
type dropped struct{ status, blockedBy, overflow int }

func (d dropped) total() int { return d.status + d.blockedBy + d.overflow }

// People is SearchPeople. Flag: search, checked before anything else (nothing else runs when off).
//
// Rules: the query is validated and classified before any read (a bad or 1-character query is VALIDATION
// `query`; a `#` sigil or a rest that is not a 2 to 15 character handle prefix answers empty with unsupported_query =
// true); the raw profiles come from the shared 60 s prefix cache or one identity.Directory.SearchHandles; each row is
// then filtered for THIS viewer from graph.Reader.Snapshot: users who are not ACTIVE and users who blocked the viewer
// are dropped (the answer is then what a missing user's would be: no row, no flag), users the viewer blocks or mutes
// stay with relationship.blocking / muting set, protected accounts stay with user.is_private set, and the viewer's own
// row stays. With blockedBy overflowed a blocker cannot be ruled out without a lookup, so only the viewer and
// accounts the viewer follows are kept. When dropped rows leave the answer short of limit, one wider read (20) fills
// it. At most limit rows (0 means 10, max 20), handle order, no token.
func (s *service) People(ctx context.Context, uid, query string, limit int32) (*searchv1.SearchPeopleResponse, error) {
	if err := s.guard(ctx, uid, FlagSearch); err != nil {
		return nil, err
	}
	if s.people == nil {
		return nil, errNotImplemented()
	}
	n, err := peopleLimit(limit)
	if err != nil {
		return nil, err
	}
	// The raw query is never logged (D10): only its kind and length.
	logger.SetRequestField(ctx, "query_len", len(query))
	res, prefix := parsePeopleQuery(query)
	switch res {
	case peopleInvalid:
		return nil, apierr.Validation("query", "query is empty, longer than 50 characters or holds a control character")
	case peopleTooShort:
		return nil, apierr.Validation("query", "query too short: type at least 2 characters")
	case peopleUnsupported:
		logger.SetRequestField(ctx, "query_kind", "unsupported")
		logger.SetRequestField(ctx, "results", 0)
		return &searchv1.SearchPeopleResponse{UnsupportedQuery: true}, nil
	}
	logger.SetRequestField(ctx, "query_kind", "handle")
	return s.people.search(ctx, uid, prefix, n)
}

// search is the cached read plus the per-viewer filter for a validated prefix.
func (p *people) search(ctx context.Context, uid, prefix string, limit int) (*searchv1.SearchPeopleResponse, error) {
	profiles, hit, err := p.prefixes.Lookup(ctx, prefix, limit)
	if err != nil {
		return nil, mapErr("search handles", err, uid)
	}
	logger.SetRequestField(ctx, "cache_hit", hit)
	if len(profiles) == 0 { // nothing to filter: no graph read
		logger.SetRequestField(ctx, "results", 0)
		return &searchv1.SearchPeopleResponse{}, nil
	}
	snap, err := p.graph.Snapshot(ctx, uid)
	if err != nil {
		return nil, mapErr("caller snapshot", err, uid)
	}
	items, drop := filterPeople(uid, snap, profiles, limit)
	// Rows this viewer may not see (not ACTIVE, a blocker) used part of the read. When the read was cut at limit, more
	// matches may exist: read once more at maxPeopleLimit so the answer fills. Only an answer that lost rows pays for
	// it, and the wider entry then serves every narrower limit of this prefix from the cache. At limit 20 (identity's
	// bound) the answer can still come back short.
	if len(items) < limit && drop.total() > 0 && len(profiles) == limit && limit < maxPeopleLimit {
		wider, _, err := p.prefixes.Lookup(ctx, prefix, maxPeopleLimit)
		if err != nil {
			return nil, mapErr("search handles", err, uid)
		}
		items, drop = filterPeople(uid, snap, wider, limit)
		logger.SetRequestField(ctx, "refilled", true)
	}
	logger.SetRequestField(ctx, "results", len(items))
	logger.SetRequestField(ctx, "dropped_status", drop.status)
	logger.SetRequestField(ctx, "dropped_blocked_by", drop.blockedBy)
	logger.SetRequestField(ctx, "dropped_overflow", drop.overflow)
	return &searchv1.SearchPeopleResponse{Users: graph.ListItemsToProto(items)}, nil
}

// filterPeople applies the viewer's view to the shared raw rows (steps 3 to 6). It never edits profiles
// (they are shared with the cache) and returns at most limit rows in the input (handle) order.
func filterPeople(uid string, snap graph.Snapshot, profiles []identity.Profile, limit int) ([]graph.ListItem, dropped) {
	var d dropped
	items := make([]graph.ListItem, 0, min(len(profiles), limit))
	for _, pr := range profiles {
		if len(items) == limit {
			break
		}
		switch {
		case pr.Status != identity.AccountStatusActive:
			d.status++
			continue
		case pr.UserID != uid && snap.BlockedBy[pr.UserID]:
			d.blockedBy++
			continue
		case pr.UserID != uid && snap.BlockedByOverflow && !snap.Following[pr.UserID]:
			d.overflow++
			continue
		}
		items = append(items, graph.ListItem{User: pr, Relationship: graph.RelationshipFor(snap, pr.UserID)})
	}
	return slices.Clip(items), d
}

// mapErr turns a dependency error into the handler's error: a client disconnect or deadline is not a server fault
// (no INTERNAL, no ERROR line); anything else is wrapped with the caller's uid redacted, because the error is logged
// at ERROR with its whole cause chain and Firestore's text embeds document paths.
func mapErr(op string, err error, uid string) error {
	switch {
	case errors.Is(err, context.Canceled):
		return apierr.New(connect.CodeCanceled, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "request canceled")
	case errors.Is(err, context.DeadlineExceeded):
		return apierr.New(connect.CodeDeadlineExceeded, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "deadline exceeded")
	}
	return logger.RedactErr(fmt.Errorf("search: %s: %w", op, err), uid)
}
