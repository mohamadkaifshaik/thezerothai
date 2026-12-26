package graph

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// GetRelationships: the caller's relationship to 1-50 users, computed from the caller's
// cached Snapshot only — never from the targets' graphs, so a user who blocked the caller looks exactly like
// a stranger. Duplicates collapse (first occurrence wins) and request order is preserved.
// It reads the caller's snapshot (a cache hit reads nothing) and writes nothing.
func (s *service) GetRelationships(ctx context.Context, callerUID string, targetUIDs []string) (_ []Relationship, err error) {
	defer begin(ctx, "get_relationships")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return nil, err
	}
	if field, reason := relationshipIDsIssue(targetUIDs); field != "" {
		return nil, apierr.Validation(field, reason)
	}
	snap, err := s.Snapshot(ctx, callerUID)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("graph: get relationships: %w", err), callerUID)
	}
	seen := make(map[string]struct{}, len(targetUIDs))
	out := make([]Relationship, 0, len(targetUIDs))
	for _, uid := range targetUIDs {
		if _, dup := seen[uid]; dup {
			continue
		}
		seen[uid] = struct{}{}
		if uid == callerUID {
			out = append(out, Relationship{UserID: uid, FollowState: FollowStateNone})
			continue
		}
		out = append(out, relationshipFor(snap, uid))
	}
	return out, nil
}

// ListBlockedUsers: the caller's own blocked[] array, newest first, hydrated through
// identity.Directory. It reads the graph doc and at most page_size (50 max) profiles via one batched GetAll (fewer when profiles are
// cached). It writes only when the page holds a uid whose profile no longer exists (lazy clean-up: one
// ArrayRemove on the caller's own graph doc, once per stale entry, ever).
func (s *service) ListBlockedUsers(ctx context.Context, callerUID string, pageSize int32, pageToken string) (Page, error) {
	return s.listOwnArray(ctx, callerUID, "blocked", pageSize, pageToken, func(l Lists) ([]string, map[string]time.Time) { return l.Blocked, l.BlockedSince })
}

// ListMutedUsers: as ListBlockedUsers, over muted[]. It reads and writes the same way.
func (s *service) ListMutedUsers(ctx context.Context, callerUID string, pageSize int32, pageToken string) (Page, error) {
	return s.listOwnArray(ctx, callerUID, "muted", pageSize, pageToken, func(l Lists) ([]string, map[string]time.Time) { return l.Muted, l.MutedSince })
}

func (s *service) listOwnArray(ctx context.Context, callerUID, kind string, pageSize int32, pageToken string, pick func(Lists) ([]string, map[string]time.Time)) (_ Page, err error) {
	defer begin(ctx, "list_"+kind)(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Page{}, err
	}
	cur, err := cursor.Decode(s.cursorKey, ownArrayBinding(callerUID, kind), pageToken)
	if err != nil {
		return Page{}, apierr.Validation("page_token", "invalid page_token")
	}

	// A fresh read (not the 60s cache): the array's order is not part of Snapshot, and a user editing their
	// own list expects to see it. The read also refreshes the cached Snapshot for free.
	lists, err := s.repo.GetLists(ctx, callerUID)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list own array: %w", err), callerUID)
	}
	s.cache.Set(callerUID, lists.Snapshot)
	arr, since := pick(lists)

	uids, hasMore, lastIdx := pageNewestFirst(arr, cur, limits.ClampPageSize(pageSize))
	page := Page{}
	if len(uids) == 0 {
		logger.SetRequestField(ctx, fieldConfirmedMissing, 0)
		logger.SetRequestField(ctx, fieldLazyGone, 0)
		if hasMore {
			page.NextPageToken = s.ownArrayToken(callerUID, kind, arr, lastIdx)
		}
		return page, nil
	}
	// Every entry is hydrated, including accounts that also blocked the caller: the lookup is what tells a gone account
	// (lazy clean-up) from a live one. A live account that blocked the caller is listed as an unavailable row carrying
	// only its id (H2): it stays unblockable / unmutable, and nothing of its profile is returned (server.go).
	profiles, missing, err := s.directory.LookupProfiles(ctx, uids)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list own array: hydrate: %w", err), append([]string{callerUID}, uids...)...)
	}
	blockers := map[string]bool{}
	if lists.Snapshot.BlockedByOverflow {
		// Past the blockedBy cap the caller's own array cannot rule a blocker out: ask the rows' own graphs (cache
		// first, batched), and fail closed.
		if blockers, err = s.BlockersAmong(ctx, callerUID, uids); err != nil {
			return Page{}, logger.RedactErr(fmt.Errorf("graph: list own array: %w", err), append([]string{callerUID}, uids...)...)
		}
	}
	unavailable := 0
	for _, uid := range uids {
		p, ok := profiles[uid]
		if !ok {
			continue
		}
		if lists.Snapshot.isBlockedBy(uid) || blockers[uid] {
			unavailable++
			page.Items = append(page.Items, ListItem{User: identity.Profile{UserID: uid}, Since: since[uid], Relationship: relationshipFor(lists.Snapshot, uid), Unavailable: true})
			continue
		}
		page.Items = append(page.Items, ListItem{User: p, Since: since[uid], Relationship: relationshipFor(lists.Snapshot, uid)})
	}
	logger.SetRequestField(ctx, fieldUnavailableRows, unavailable)
	s.lazyCleanup(ctx, callerUID, kind, missing)
	if hasMore {
		// arr and lastIdx are from before the clean-up. That is safe: removed entries all sit at or above
		// lastIdx (they were on this page), so the resume position below lastIdx is unchanged.
		page.NextPageToken = s.ownArrayToken(callerUID, kind, arr, lastIdx)
	}
	return page, nil
}

// lazyCleanup removes uids confirmed to have no users/{uid} doc from the caller's OWN array (refinement).
// At most one page (<= 50 ids) and one write, with no read. Best effort: a failure is logged
// as a WARN with a count only and never fails the list RPC. No raw uids are logged. Under
// DEGRADED_MODE=readonly the list RPCs still run (they are NO_SIDE_EFFECTS) but must stay write-free, so the
// write is skipped (DEBUG only); the stale entries are cleaned up on a later call once the mode is off.
func (s *service) lazyCleanup(ctx context.Context, callerUID, kind string, missing []string) {
	logger.SetRequestField(ctx, fieldConfirmedMissing, len(missing))
	logger.SetRequestField(ctx, fieldLazyGone, 0)
	if len(missing) == 0 {
		return
	}
	if s.readOnly {
		slog.DebugContext(ctx, "graph_lazy_cleanup_skipped_readonly", "kind", kind, "count", len(missing))
		return
	}
	if err := s.repo.RemoveOwnArrayEntries(ctx, callerUID, kind, missing, s.now()); err != nil {
		slog.WarnContext(ctx, "graph_lazy_cleanup_failed", "kind", kind, "count", len(missing),
			"uid_hash", logger.HashUID(callerUID), "err", logger.RedactErr(err, append([]string{callerUID}, missing...)...))
		return
	}
	logger.SetRequestField(ctx, fieldLazyGone, len(missing))
	s.cache.Invalidate(callerUID)
}

// ownArrayBinding ties an own-list page token to the caller and the list (D-5, security review M1): a
// blocked-list token can't be replayed against the muted list, or presented by another user.
func ownArrayBinding(callerUID, kind string) string { return callerUID + "|own-" + kind }

func (s *service) ownArrayToken(callerUID, kind string, arr []string, lastIdx int) string {
	return cursor.Encode(s.cursorKey, ownArrayBinding(callerUID, kind), cursor.Cursor{CreatedAt: time.UnixMicro(int64(lastIdx)).UTC(), DocID: arr[lastIdx]})
}

// pageNewestFirst walks arr (insertion order, oldest first) from the newest end. The cursor records the
// last-returned uid and its array index (in CreatedAt's micros, since these arrays have no timestamps):
// resume just below that uid's current index, or — if it was removed meanwhile — just below the recorded
// index. Returns the uids for this page, whether older entries remain, and the index of the
// last uid returned.
func pageNewestFirst(arr []string, cur cursor.Cursor, limit int) (uids []string, hasMore bool, lastIdx int) {
	start := len(arr) - 1
	if !cursor.IsFirstPage(cur) {
		idx := -1
		for i, v := range arr {
			if v == cur.DocID {
				idx = i
				break
			}
		}
		if idx < 0 {
			idx = int(cur.CreatedAt.UnixMicro())
			if idx > len(arr) {
				idx = len(arr)
			}
		}
		start = idx - 1
	}
	i := start
	for ; i >= 0 && len(uids) < limit; i-- {
		uids = append(uids, arr[i])
		lastIdx = i
	}
	return uids, i >= 0, lastIdx
}
