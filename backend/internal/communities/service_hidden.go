package communities

import (
	"context"
	"errors"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// HiddenPageDefault and HiddenPageMax bound one page of ListHiddenCommunityPosts (the posts seam reads at most 50 a page).
	HiddenPageDefault = 20
	HiddenPageMax     = 50

	hiddenBindingLabel = "community_hidden"
)

func hiddenBinding(uid, cid string) string { return hiddenBindingLabel + "|" + uid + "|" + cid }

func (s *service) hiddenReader() (HiddenRowsReader, error) {
	if s.d.Hidden != nil {
		return s.d.Hidden, nil
	}
	if h, ok := s.d.Repo.(HiddenRowsReader); ok {
		return h, nil
	}
	return nil, errors.New("hidden posts reader is not wired")
}

// ListHiddenCommunityPosts implements Moderation. Order, cheapest first: the community id and the sealed page token (before any read), the
// community (cache first, 60 s; missing and SUSPENDED are the one NOT_FOUND), the caller's role (owner and moderators only, from the same
// entry, so a moderator removed on another instance lists for at most a minute: the queue holds ids, and a restore re-checks the role on
// fresh reads), then one query of at most size rows and the live profiles of who hid them (from the community's log). Moderated and Other rows are dropped (a moderator can never restore them), so a page
// may be short; the token follows the query's last row, not the last row returned.
func (s *service) ListHiddenCommunityPosts(ctx context.Context, uid string, in HiddenInput) (HiddenPostsPage, error) {
	const op = "hidden"
	begin(ctx, op)
	logger.SetRequestField(ctx, fieldModAction, "hidden")
	cid := in.CommunityID
	if err := ValidateCommunityID(cid); err != nil {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	size := int(in.PageSize)
	switch {
	case size <= 0:
		size = HiddenPageDefault
	case size > HiddenPageMax:
		size = HiddenPageMax
	}
	binding := hiddenBinding(uid, cid)
	after := ""
	if in.PageToken != "" {
		cur, err := cursor.Decode(s.d.CursorKey, binding, in.PageToken)
		if err != nil || !ids.ValidPostID(cur.DocID) {
			return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, errPageToken())
		}
		after = cur.DocID
	}
	c, err := s.loadCommunity(ctx, cid)
	if err != nil {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	if c.Status == StatusSuspended {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, ErrNotFound)
	}
	if c.RoleOf(uid) == RoleNone {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, ErrNotModerator)
	}
	reader, err := s.hiddenReader()
	if err != nil {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	rows, last, n, err := reader.ListHiddenRows(ctx, cid, after, size)
	if err != nil {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	hides := map[string]LogEntry{} // the newest HIDE of each post the log still holds
	for _, e := range c.Modlog {
		if e.Action == ActionHide {
			hides[e.PostID] = e
		}
	}
	var named []LogEntry
	page := HiddenPostsPage{Items: make([]HiddenItem, 0, len(rows))}
	for _, r := range rows {
		if !r.Moderated && !r.Other {
			page.Items = append(page.Items, HiddenItem{HiddenRow: r, Reason: hides[r.PostID].Reason})
			named = append(named, hides[r.PostID])
		}
	}
	who, err := s.logPeople(ctx, named)
	if err != nil {
		return HiddenPostsPage{}, mapErr(ctx, op, uid, cid, err)
	}
	for i, e := range named {
		page.Items[i].HiddenBy, page.Items[i].ByDeleted = who(e.Actor)
	}
	if n >= size && last != "" {
		page.NextPageToken = cursor.Encode(s.d.CursorKey, binding, cursor.Cursor{DocID: last})
	}
	return page, nil
}
