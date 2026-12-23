package moderation

import (
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// sealPage is the token of the page after the row (at, doc) of the queue binding names: opaque, so a moderator's browser never
// holds a case id outside a row, and refused for another queue or filter. "" without a key: the list then ends at one page.
func (r *FirestoreRepo) sealPage(binding string, at time.Time, doc string) string {
	if len(r.cursorKey) == 0 {
		return ""
	}
	return cursor.Encode(r.cursorKey, binding, cursor.Cursor{CreatedAt: at, DocID: doc})
}

// openPage opens a non-empty token of sealPage; any other token is ErrBadPageToken.
func (r *FirestoreRepo) openPage(binding, token string) (cursor.Cursor, error) {
	if len(r.cursorKey) == 0 {
		return cursor.Cursor{}, ErrBadPageToken
	}
	cur, err := cursor.Decode(r.cursorKey, binding, token)
	if err != nil {
		return cursor.Cursor{}, ErrBadPageToken
	}
	return cur, nil
}
