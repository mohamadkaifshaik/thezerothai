// mutuals.go is ListMutuals: the accounts that follow a user AND that the caller follows. On the caller's own profile
// these are the caller's mutual follows; on another profile, "followed by people you follow".
//
// Cost shape: instead of scanning the target's followers (unbounded for a big account), it walks the caller's own
// followees (at most 5,000, already in one graph doc) newest first, in chunks of 30, and asks Firestore which of each
// chunk follow the target: one `in` query per chunk, billed as its matches (minimum 1). A call scans at most
// mutualsMaxChunks chunks, so its reads are bounded by mutualsMaxChunks + page_size + the hydration, whatever the size
// of either account.
package graph

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"golang.org/x/sync/errgroup"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

const (
	// mutualsChunk is the Firestore `in` limit: followees asked about per query.
	mutualsChunk = 30
	// mutualsMaxChunks bounds one call's scan (300 followees): a page may come back short with a token.
	mutualsMaxChunks = 10
)

// mutualsWaves is how many chunks are asked about at the same time, wave after wave (mutualsMaxChunks in all). The first
// chunk goes alone because it often fills the page; after it the scan is a search, and three round trips beat ten. At most
// the rest of one wave (5 queries, one read each when empty) is read for nothing.
var mutualsWaves = []int{1, 3, 6}

func mutualsBinding(callerUID, targetUID string) string { return callerUID + "|mutuals|" + targetUID }

// ListMutuals implements Service. Validation and visibility are ListFollowers': flag, user id, page token, then the
// target missing / not ACTIVE / blocked the caller (NOT_FOUND), then PROTECTED_ACCOUNT. Rows the caller blocks or is
// blocked by, and users who are not ACTIVE, are dropped.
func (s *service) ListMutuals(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (_ Page, err error) {
	defer begin(ctx, "list_mutuals")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Page{}, err
	}
	if targetUserIDIssue(targetUID) {
		return Page{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	binding := mutualsBinding(callerUID, targetUID)
	cur, err := cursor.Decode(s.cursorKey, binding, pageToken)
	if err != nil {
		return Page{}, apierr.Validation("page_token", "invalid page_token")
	}
	if callerUID != targetUID {
		blockedBy, err := s.IsBlockedBy(ctx, callerUID, targetUID)
		if err != nil {
			return Page{}, logger.RedactErr(fmt.Errorf("graph: list mutuals: %w", err), callerUID, targetUID)
		}
		if blockedBy {
			return Page{}, notFoundErr()
		}
	}
	targets, err := s.directory.GetProfiles(ctx, []string{targetUID})
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list mutuals: target: %w", err), callerUID, targetUID)
	}
	if _, ok := targets[targetUID]; !ok {
		return Page{}, notFoundErr()
	}
	// The ordered followees come from one fresh read of the caller's graph, which also refreshes the snapshot cache.
	lists, err := s.repo.GetLists(ctx, callerUID)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list mutuals: %w", err), callerUID, targetUID)
	}
	snap := lists.Snapshot
	s.cache.Set(callerUID, snap)
	if callerUID != targetUID && snap.isBlocked(targetUID) {
		return Page{}, notFoundErr()
	}
	if err := s.refuseProtectedList(ctx, callerUID, targetUID, snap); err != nil {
		return Page{}, err
	}

	size := limits.ClampPageSize(pageSize)
	following := lists.Following
	start := len(following) - 1
	if !cursor.IsFirstPage(cur) {
		start = resumeIndex(following, cur) - 1
	}

	type hit struct {
		uid   string
		since time.Time
	}
	var hits []hit
	next := start // the newest followee not yet scanned; -1 when the scan is complete
	for _, wave := range mutualsWaves {
		if next < 0 || len(hits) >= size {
			break
		}
		found, err := s.mutualEdges(ctx, targetUID, following, next, wave)
		if err != nil {
			return Page{}, logger.RedactErr(fmt.Errorf("graph: list mutuals: %w", err), callerUID, targetUID)
		}
		lo := max(0, next-wave*mutualsChunk+1)
		i := next
		for ; i >= lo && len(hits) < size; i-- {
			if at, ok := found[following[i]]; ok {
				hits = append(hits, hit{uid: following[i], since: at})
			}
		}
		next = i
	}

	page := Page{}
	if next >= 0 {
		// Names the newest followee not yet scanned: resumeIndex finds it again even if older entries were removed.
		page.NextPageToken = cursor.Encode(s.cursorKey, binding, cursor.Cursor{CreatedAt: time.UnixMicro(int64(next + 1)).UTC(), DocID: following[next]})
	}
	if len(hits) == 0 {
		logger.SetRequestField(ctx, fieldRowsDropped, 0)
		return page, nil
	}
	uids := make([]string, len(hits))
	for i, h := range hits {
		uids[i] = h.uid
	}
	profiles, err := s.directory.GetProfiles(ctx, uids)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list mutuals: hydrate: %w", err), append([]string{callerUID, targetUID}, uids...)...)
	}
	dropped := 0
	for _, h := range hits {
		p, ok := profiles[h.uid]
		if !ok || snap.isBlockedBy(h.uid) || snap.isBlocked(h.uid) {
			dropped++
			continue
		}
		page.Items = append(page.Items, ListItem{User: p, Since: h.since, Relationship: relationshipFor(snap, h.uid)})
	}
	logger.SetRequestField(ctx, fieldRowsDropped, dropped)
	return page, nil
}

// mutualEdges asks, for `chunks` chunks of following from index next down, which of them follow targetUID and since when,
// one query per chunk, all at the same time.
func (s *service) mutualEdges(ctx context.Context, targetUID string, following []string, next, chunks int) (map[string]time.Time, error) {
	g, gctx := errgroup.WithContext(ctx)
	results := make([][]Edge, chunks)
	for n := range chunks {
		hi := next - n*mutualsChunk
		if hi < 0 {
			break
		}
		chunk := make([]string, 0, mutualsChunk)
		for i := hi; i >= max(0, hi-mutualsChunk+1); i-- {
			if following[i] != targetUID {
				chunk = append(chunk, following[i])
			}
		}
		g.Go(mw.RecoverGo(ctx, slog.Default(), "graph/list_mutuals", func() (err error) {
			results[n], err = s.repo.ListEdgesToAmong(gctx, targetUID, chunk, len(chunk))
			return err
		}))
	}
	if err := g.Wait(); err != nil {
		return nil, err
	}
	found := map[string]time.Time{}
	for _, edges := range results {
		for _, e := range edges {
			found[e.FollowerID] = e.CreatedAt
		}
	}
	return found, nil
}

// resumeIndex is the position just after the cursor's followee in following (so scanning resumes at index-1). The
// followee is found by id; if it has since been unfollowed, the index recorded at encode time is used, clamped.
func resumeIndex(following []string, cur cursor.Cursor) int {
	for i, v := range following {
		if v == cur.DocID {
			return i + 1
		}
	}
	idx := int(cur.CreatedAt.UnixMicro())
	return min(max(idx, 0), len(following))
}
