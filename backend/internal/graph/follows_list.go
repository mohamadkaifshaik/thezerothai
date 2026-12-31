package graph

import (
	"context"
	"fmt"
	"strings"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ListFollowers: who follows targetUID, newest first. It reads the caller graph
// and target profile (both cache-first), at most page_size edges and at most page_size profiles (one GetAll), and
// writes nothing.
func (s *service) ListFollowers(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (Page, error) {
	return s.listFollowEdges(ctx, callerUID, targetUID, pageSize, pageToken, true)
}

// ListFollowing: whom targetUID follows, newest first.
func (s *service) ListFollowing(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string) (Page, error) {
	return s.listFollowEdges(ctx, callerUID, targetUID, pageSize, pageToken, false)
}

func (s *service) listFollowEdges(ctx context.Context, callerUID, targetUID string, pageSize int32, pageToken string, followers bool) (_ Page, err error) {
	op := "list_following"
	if followers {
		op = "list_followers"
	}
	defer begin(ctx, op)(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Page{}, err
	}
	if targetUserIDIssue(targetUID) {
		return Page{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	after, err := s.decodeEdgeCursor(callerUID, pageToken, targetUID, followers)
	if err != nil {
		return Page{}, err
	}

	// Target visibility: a target that is missing, not ACTIVE, or has blocked the caller is NOT_FOUND, the
	// same error GetProfile returns. Checked before the edge query so a hidden target costs
	// no edge reads. IsBlockedBy is cache-first and applies the D2 overflow fallback.
	blockedBy, err := s.IsBlockedBy(ctx, callerUID, targetUID)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: %w", err), callerUID, targetUID)
	}
	if blockedBy {
		return Page{}, notFoundErr()
	}
	targets, err := s.directory.GetProfiles(ctx, []string{targetUID})
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: target: %w", err), callerUID, targetUID)
	}
	if _, ok := targets[targetUID]; !ok {
		return Page{}, notFoundErr()
	}
	snap, err := s.Snapshot(ctx, callerUID)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: %w", err), callerUID, targetUID)
	}

	// A protected account's follower and following lists belong to its approved followers. Decided
	// before any page read, from the caller's own snapshot already held.
	if err := s.refuseProtectedList(ctx, callerUID, targetUID, snap); err != nil {
		return Page{}, err
	}

	size := limits.ClampPageSize(pageSize)
	edges, err := s.repo.ListEdges(ctx, EdgeQuery{UID: targetUID, Followers: followers, Limit: size, After: after})
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: %w", err), callerUID, targetUID)
	}
	return s.edgePage(ctx, callerUID, snap, edges, size, edgeCursorBinding(callerUID, targetUID, followers), func(e Edge) string { return e.otherUID(followers) }, targetUID)
}

// edgePage turns one query result into a Page: it hydrates the other side through identity.Directory (one GetAll),
// drops rows for deleted or inactive users and for anyone in a block relationship with the caller in either direction
// (the page may come back short and the client follows next_page_token), attaches the caller's
// relationship from snap, and seals the next token to binding when the query returned a full page. ListFollowers,
// ListFollowing and ListFollowRequests share it (one hydration, one drop rule, one cursor). redact names
// extra uids to scrub from error text. Reads: <= len(edges) profiles.
func (s *service) edgePage(ctx context.Context, callerUID string, snap Snapshot, edges []Edge, size int, binding string, other func(Edge) string, redact ...string) (Page, error) {
	// "List paging": Limit(page_size), not +1 - a token is issued whenever the query returned a
	// full page (one empty final call when the total is an exact multiple of the page size).
	hasMore := len(edges) == size
	if len(edges) == 0 {
		return Page{}, nil
	}
	uids := make([]string, len(edges))
	for i, e := range edges {
		uids[i] = other(e)
	}
	profiles, err := s.directory.GetProfiles(ctx, uids)
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: hydrate: %w", err), append(append([]string{callerUID}, redact...), uids...)...)
	}
	hidden, err := s.HiddenByBlock(ctx, callerUID, uids) // no extra read unless the caller's blockedBy list is past its cap
	if err != nil {
		return Page{}, logger.RedactErr(fmt.Errorf("graph: list edges: blocks: %w", err), append(append([]string{callerUID}, redact...), uids...)...)
	}
	page := Page{}
	dropped := 0
	for i, e := range edges {
		uid := uids[i]
		p, ok := profiles[uid]
		if !ok || hidden[uid] {
			dropped++
			continue
		}
		page.Items = append(page.Items, ListItem{User: p, Since: e.CreatedAt, Relationship: relationshipFor(snap, uid)})
	}
	logger.SetRequestField(ctx, fieldRowsDropped, dropped)
	if hasMore {
		last := edges[len(edges)-1]
		page.NextPageToken = cursor.Encode(s.cursorKey, binding, cursor.Cursor{CreatedAt: last.CreatedAt, DocID: last.DocID})
	}
	return page, nil
}

// edgeCursorBinding ties a page token to (caller, list kind, target) via the AEAD additional data (security
// review M1): a token issued to one caller, or for another user's list, fails to open for anyone else.
func edgeCursorBinding(callerUID, targetUID string, followers bool) string {
	kind := "following"
	if followers {
		kind = "followers"
	}
	return callerUID + "|" + kind + "|" + targetUID
}

// decodeEdgeCursor verifies the token and that its doc id belongs to this list (a followers token replayed
// against following, or another user's list, is rejected rather than silently skipping rows).
func (s *service) decodeEdgeCursor(callerUID, token, targetUID string, followers bool) (*cursor.Cursor, error) {
	ownsDoc := func(id string) bool { return strings.HasPrefix(id, targetUID+"_") }
	if followers {
		ownsDoc = func(id string) bool { return strings.HasSuffix(id, "_"+targetUID) }
	}
	return s.decodeBoundCursor(edgeCursorBinding(callerUID, targetUID, followers), token, ownsDoc)
}

// decodeBoundCursor opens a page token sealed to binding and checks with ownsDoc that its doc id belongs to the list.
// An empty token is the first page (nil). Any failure is VALIDATION page_token, rejected before any lookup.
func (s *service) decodeBoundCursor(binding, token string, ownsDoc func(docID string) bool) (*cursor.Cursor, error) {
	cur, err := cursor.Decode(s.cursorKey, binding, token)
	if err != nil {
		return nil, apierr.Validation("page_token", "invalid page_token")
	}
	if cursor.IsFirstPage(cur) {
		return nil, nil
	}
	if !ownsDoc(cur.DocID) {
		return nil, apierr.Validation("page_token", "invalid page_token")
	}
	return &cur, nil
}
