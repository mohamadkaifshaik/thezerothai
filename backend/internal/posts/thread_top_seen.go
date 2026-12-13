package posts

import (
	"encoding/base64"
	"encoding/binary"
	"fmt"
	"strconv"
	"strings"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

// Top-sorted replies are ordered by likeCount, which moves while someone scrolls. A keyset cursor on the like count of
// the last row skips a reply that gains likes and crosses above the cursor, and repeats one that loses likes and drops
// below it. For the first ThreadTopFrozenReplies replies the page token therefore carries the ids already handed out
// instead of a position: each page reads the top of the list again, from the start, and returns the first replies it
// has not handed out yet. Nothing in that window is skipped or repeated, however the likes move.
//
// The cost is a longer read per page (the ids already handed out plus one page), so the window is kept small. Past it,
// paging goes back to the like-count keyset from the last reply handed out.
const ThreadTopFrozenReplies = 50

// topSeenPrefix marks a top-sort page token carrying the handed-out ids. A keyset token is "<likes>:<id>" and a like
// count never starts with "f".
const topSeenPrefix = "f:"

// encodeTopSeen packs post ids (19-digit snowflakes, which fit an unsigned 64-bit integer) as 8 bytes each.
func encodeTopSeen(postIDs []string) (string, error) {
	buf := make([]byte, 0, 8*len(postIDs))
	for _, id := range postIDs {
		n, err := strconv.ParseUint(id, 10, 64)
		if err != nil || !ids.ValidPostID(id) {
			return "", fmt.Errorf("posts: top seen: bad post id")
		}
		buf = binary.BigEndian.AppendUint64(buf, n)
	}
	return topSeenPrefix + base64.RawURLEncoding.EncodeToString(buf), nil
}

// decodeTopSeen reverses encodeTopSeen. ok is false for anything that is not a seen-ids token, and for a token that
// holds no ids or more than the window.
func decodeTopSeen(raw string) (seen []string, ok bool) {
	rest, found := strings.CutPrefix(raw, topSeenPrefix)
	if !found {
		return nil, false
	}
	buf, err := base64.RawURLEncoding.DecodeString(rest)
	if err != nil || len(buf) == 0 || len(buf)%8 != 0 || len(buf)/8 > ThreadTopFrozenReplies {
		return nil, false
	}
	seen = make([]string, 0, len(buf)/8)
	for i := 0; i < len(buf); i += 8 {
		id := fmt.Sprintf("%019d", binary.BigEndian.Uint64(buf[i:i+8]))
		if !ids.ValidPostID(id) {
			return nil, false
		}
		seen = append(seen, id)
	}
	return seen, true
}

// takeUnseen returns, in order, up to limit of docs whose ids are not in seen.
func takeUnseen(docs []*Post, seen []string, limit int) []*Post {
	skip := make(map[string]bool, len(seen))
	for _, id := range seen {
		skip[id] = true
	}
	out := make([]*Post, 0, limit)
	for _, p := range docs {
		if len(out) >= limit {
			break
		}
		if !skip[p.ID] {
			out = append(out, p)
		}
	}
	return out
}
