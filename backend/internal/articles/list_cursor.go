package articles

import (
	"errors"
	"strconv"
	"strings"
	"time"
)

// listCursor is where a ListArticles page ends: the last row's updatedAt and id (the list's sort key).
type listCursor struct {
	UpdatedAt time.Time
	ID        string
}

// listCursorPrefix marks a page token of the newest-first list. Older tokens were a bare article id (the list was in
// id order); ListArticles still reads one by looking the article up.
const listCursorPrefix = "u1."

// encodeListCursor is the page token after a. It is not sealed: the list is always filtered to the caller's own
// articles, so a forged token can only skip within rows the caller may read.
func encodeListCursor(a *record) string {
	return listCursorPrefix + strconv.FormatInt(a.UpdatedAt.UnixNano(), 36) + "." + a.ID
}

var errBadListCursor = errors.New("invalid article cursor")

// decodeListCursor reads a token of encodeListCursor. legacy is true for a token of the old form (a bare id).
func decodeListCursor(token string) (c *listCursor, legacy bool, err error) {
	rest, ok := strings.CutPrefix(token, listCursorPrefix)
	if !ok {
		if validID.MatchString(token) {
			return nil, true, nil
		}
		return nil, false, errBadListCursor
	}
	stamp, id, ok := strings.Cut(rest, ".")
	if !ok || !validID.MatchString(id) {
		return nil, false, errBadListCursor
	}
	nanos, err := strconv.ParseInt(stamp, 36, 64)
	if err != nil {
		return nil, false, errBadListCursor
	}
	return &listCursor{UpdatedAt: time.Unix(0, nanos).UTC(), ID: id}, false, nil
}
