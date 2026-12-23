package lists

// search.go is the lists half of SearchLists (F20, FEATURE_SEARCH_LISTS): public lists whose folded name starts with a folded
// prefix. The search module owns the RPC, its flags and the query grammar; it reaches this file only through Service.SearchLists,
// never the lists collection. The rows are the DiscoverLists rows: the query reads isPrivate == false only (a private list is
// never read), and resolveList applies the GetList rules per row with the viewer's own lists left out.

import (
	"context"
	"errors"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/namekey"
)

const (
	// SearchPageDefault and SearchPageMax bound one SearchLists page (page_size 0 => 20, clamped to 20).
	SearchPageDefault = 20
	SearchPageMax     = 20

	fieldSearchRows    = "rows"
	fieldSearchDropped = "rows_dropped"
)

// NameAnchor is the position after which a SearchLists page starts: the last list the previous page's query returned.
type NameAnchor struct {
	NameLower string
	ListID    string
}

// SearchListsPage is one SearchLists page in folded-name order. A page may be short while NextPageToken is set (rows the viewer
// may not see are skipped, never replaced).
type SearchListsPage struct {
	Views         []View
	NextPageToken string
}

// SearchPageSize clamps a page size: 0 (and anything below 1) => SearchPageDefault, above SearchPageMax => SearchPageMax. A
// negative size is the caller's VALIDATION, decided before this.
func SearchPageSize(n int32) int {
	return limits.Clamp(n, SearchPageDefault, SearchPageMax)
}

// SearchLists implements Service. Order: the sealed token (before any read; a token for another viewer or prefix fails to open),
// one query of at most SearchPageSize public lists in [prefix, prefix+U+10FFFF), then resolveList per row (the owner's profile and
// graph, cache-first; the viewer's graph once, cached) with the DiscoverLists drops (every GetList refusal, the viewer's own
// lists, an owner the viewer blocks), then one batched follow-marker read for the kept rows. The token is issued from the last
// QUERIED row whenever the query returned a full page, so a dropped row never stalls the chain.
//
// prefix must already be folded and validated (namekey.Query): an empty prefix is refused here too, so no caller can turn this
// into a scan of every public list.
func (s *service) SearchLists(ctx context.Context, viewer, prefix string, pageSize int32, token string) (SearchListsPage, error) {
	begin(ctx, "search")
	if err := s.sealed(); err != nil {
		return SearchListsPage{}, mapErr(ctx, "search", viewer, "", err)
	}
	if prefix == "" || prefix != namekey.Fold(prefix) {
		return SearchListsPage{}, mapErr(ctx, "search", viewer, "", errors.New("lists: search prefix is not a folded, non-empty query"))
	}
	binding := cursor.NameBinding("lists", viewer, prefix)
	at, ok, err := cursor.DecodeNameAt(s.d.CursorKey, binding, token, s.now(), ids.ValidPostID)
	if err != nil {
		return SearchListsPage{}, mapErr(ctx, "search", viewer, "", errPageToken())
	}
	var anchor *NameAnchor
	if ok {
		anchor = &NameAnchor{NameLower: at.Lower, ListID: at.ID}
	}
	limit := SearchPageSize(pageSize)
	rows, err := s.d.Repo.SearchByName(ctx, prefix, anchor, limit)
	if err != nil {
		return SearchListsPage{}, mapErr(ctx, "search", viewer, "", err)
	}
	var page SearchListsPage
	views, err := s.resolvePublicBatch(ctx, viewer, rows)
	if err != nil {
		return SearchListsPage{}, mapErr(ctx, "search", viewer, "", err)
	}
	page.Views = views
	logger.SetRequestField(ctx, fieldSearchRows, len(page.Views))
	logger.SetRequestField(ctx, fieldSearchDropped, len(rows)-len(page.Views))
	if len(views) > 0 {
		visible := make([]string, len(views))
		for i, v := range views {
			visible[i] = v.Header.ID
		}
		followed, err := s.FollowedAmong(ctx, viewer, visible)
		if err != nil {
			return SearchListsPage{}, mapErr(ctx, "search", viewer, "", err)
		}
		for i := range page.Views {
			page.Views[i].FollowedByViewer = followed[page.Views[i].Header.ID]
		}
	}
	if len(rows) == limit {
		last := rows[len(rows)-1]
		next := cursor.Name{Lower: last.NameLower, ID: last.ID}
		if next.Lower == "" {
			next.Lower = namekey.Fold(last.Name)
		}
		page.NextPageToken = cursor.EncodeNameAt(s.d.CursorKey, binding, next, s.now())
	}
	return page, nil
}
