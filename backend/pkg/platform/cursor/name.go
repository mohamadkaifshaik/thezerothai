package cursor

// name.go is the page token of a search by folded name (SearchLists, SearchCommunities): the position is the last row's name and
// id, sealed like every other token.

import (
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"strings"
	"time"
)

const nameTokenVersion = "v1"

// Name is the position after which a page of a name search starts.
type Name struct {
	Lower string // the folded name
	ID    string
}

// NameBinding ties a page token to the search (list, "lists"), the viewer and the folded prefix. The prefix is hashed so a name
// holding '|' can never make two bindings equal.
func NameBinding(list, viewer, prefix string) string {
	sum := sha256.Sum256([]byte(prefix))
	return list + "|search|" + viewer + "|" + hex.EncodeToString(sum[:16])
}

// EncodeNameAt seals the position n, issued now. The name is base64url inside the token: it may hold ':' or '|'.
func EncodeNameAt(key []byte, binding string, n Name, now time.Time) string {
	doc := nameTokenVersion + ":" + base64.RawURLEncoding.EncodeToString([]byte(n.Lower)) + ":" + n.ID
	return EncodeAt(key, binding, Cursor{CreatedAt: now, DocID: doc}, now)
}

// DecodeNameAt opens a token of EncodeNameAt. An empty token is the first page (ok false, no error); validID checks the id's form.
func DecodeNameAt(key []byte, binding, token string, now time.Time, validID func(string) bool) (n Name, ok bool, err error) {
	if token == "" {
		return Name{}, false, nil
	}
	cur, err := DecodeAt(key, binding, token, now)
	if err != nil {
		return Name{}, false, err
	}
	parts := strings.Split(cur.DocID, ":")
	if len(parts) != 3 || parts[0] != nameTokenVersion || !validID(parts[2]) {
		return Name{}, false, ErrInvalid
	}
	lower, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return Name{}, false, ErrInvalid
	}
	return Name{Lower: string(lower), ID: parts[2]}, true, nil
}
