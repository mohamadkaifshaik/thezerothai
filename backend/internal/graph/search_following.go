// search_following.go is SearchFollowing: the people the caller follows, found by name or handle. Firestore cannot search
// inside a user's follows, so the names of the newest ones are read once and kept on the instance for a few minutes: a
// search that is typed letter by letter then reads nothing more.
package graph

import (
	"context"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// followNamesMax is how many of the caller's newest follows are searched by name (the read bound of a cold search);
	// older ones are still found by the start of their handle.
	followNamesMax = 500
	// followNamesTTL is how old a name or a handle in the search may be. Who is followed is never older than the 60 s
	// snapshot, and every row is hydrated again.
	followNamesTTL = 5 * time.Minute
	// followNamesCapacity bounds the instance cache: at about 60 bytes a name, 300 callers are at most 9 MiB.
	followNamesCapacity = 300

	searchFollowingDefault = 20
	searchFollowingMax     = 50
	searchFollowingRunes   = 50
	// handlePrefixMin is the shortest text looked up among all handles; handlePrefixRows is Directory's own limit.
	handlePrefixMin  = 2
	handlePrefixRows = 20
)

// followName is one followee as the search sees them, lower-cased.
type followName struct{ uid, handle, name string }

// matches reports whether q starts the handle, the name or a word of the name.
func (f followName) matches(q string) bool {
	return strings.HasPrefix(f.handle, q) || strings.HasPrefix(f.name, q) || strings.Contains(f.name, " "+q)
}

// followQuery is the text as it is compared: trimmed, without a leading @, lower-cased, single spaces. ok is false for one
// that is empty, too long or holds a control character.
func followQuery(raw string) (q string, ok bool) {
	if !utf8.ValidString(raw) || strings.ContainsFunc(raw, unicode.IsControl) {
		return "", false
	}
	q = strings.ToLower(strings.Join(strings.Fields(strings.TrimPrefix(strings.TrimSpace(raw), "@")), " "))
	return q, q != "" && utf8.RuneCountInString(q) <= searchFollowingRunes
}

// SearchFollowing implements Service (the proto doc comment is the contract).
func (s *service) SearchFollowing(ctx context.Context, callerUID, query string, limit int32) (_ []ListItem, err error) {
	defer begin(ctx, "search_following")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return nil, err
	}
	q, ok := followQuery(query)
	if !ok {
		return nil, apierr.Validation("query", "query must be 1 to 50 characters")
	}
	want := limits.Clamp(limit, searchFollowingDefault, searchFollowingMax)
	logger.SetRequestField(ctx, "query_len", len(q)) // never the text itself
	snap, err := s.Snapshot(ctx, callerUID)
	if err != nil {
		return nil, s.internalErr("search following", err, callerUID)
	}
	if len(snap.Following) == 0 {
		return nil, nil
	}
	names, hit, err := s.followNamesOf(ctx, callerUID)
	if err != nil {
		return nil, s.internalErr("search following", err, callerUID)
	}
	logger.SetRequestField(ctx, "names_cache_hit", hit)
	var found []string
	seen := map[string]bool{}
	add := func(uid string) {
		if !seen[uid] && len(found) < want && snap.isFollowing(uid) && !snap.isBlocked(uid) && !snap.isBlockedBy(uid) {
			seen[uid] = true
			found = append(found, uid)
		}
	}
	for _, n := range names {
		if n.matches(q) {
			add(n.uid)
		}
	}
	if len(snap.Following) > followNamesMax && len(found) < want && len(q) >= handlePrefixMin && !strings.Contains(q, " ") {
		rows, err := s.directory.SearchHandles(ctx, q, handlePrefixRows)
		if err != nil {
			return nil, s.internalErr("search following handles", err, callerUID)
		}
		for _, p := range rows {
			add(p.UserID)
		}
	}
	if len(found) == 0 {
		return nil, nil
	}
	profiles, err := s.directory.GetProfiles(ctx, found)
	if err != nil {
		return nil, s.internalErr("search following hydrate", err, append([]string{callerUID}, found...)...)
	}
	items := make([]ListItem, 0, len(found))
	for _, uid := range found {
		if p, ok := profiles[uid]; ok {
			items = append(items, ListItem{User: p, Relationship: relationshipFor(snap, uid)})
		}
	}
	return items, nil
}

// followNamesOf is the caller's newest follows with their names, newest first: from the instance cache, else the caller's
// graph and one batched read of the profiles the Directory does not hold.
func (s *service) followNamesOf(ctx context.Context, callerUID string) (names []followName, hit bool, err error) {
	if names, ok := s.followNames.Get(callerUID); ok {
		return names, true, nil
	}
	lists, err := s.repo.GetLists(ctx, callerUID)
	if err != nil {
		return nil, false, err
	}
	s.cache.Set(callerUID, lists.Snapshot)
	uids := slices.Clone(lists.Following[max(0, len(lists.Following)-followNamesMax):])
	slices.Reverse(uids)
	profiles, err := s.directory.GetProfiles(ctx, uids)
	if err != nil {
		return nil, false, err
	}
	names = make([]followName, 0, len(uids))
	for _, uid := range uids {
		if p, ok := profiles[uid]; ok {
			names = append(names, followName{uid: uid, handle: strings.ToLower(p.Handle), name: strings.ToLower(p.DisplayName)})
		}
	}
	s.followNames.Set(callerUID, names)
	return names, false, nil
}
