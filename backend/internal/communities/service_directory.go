package communities

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Request-line fields of the two list RPCs: counts only, never an id.
const (
	fieldRowsDropped   = "rows_dropped"
	fieldDroppedBy     = "rows_dropped_by"
	causeInactive      = "inactive"
	causeBlocked       = "blocked"
	causeBlockedBy     = "blocked_by"
	cursorBindingLabel = "community_members"
)

// sharedDirectory is the Stage 0 Directory: one Firestore query per sort behind one instance entry for DirectoryTTL. Concurrent
// cold callers of a sort share one refill (singleflight), so a burst on a cold instance costs one refill, not one per request. The
// refill runs detached from the first caller's cancellation (a follower must not inherit a canceled context) but keeps its values.
type sharedDirectory struct {
	repo Repo
	now  func() time.Time

	mu      sync.Mutex
	entries map[directoryKey]directoryEntry
	sf      singleflight.Group
}

// directoryKey names one shared first page: a sort in a category ("" : all).
type directoryKey struct {
	sort     DirectorySort
	category Category
}

func (k directoryKey) String() string { return k.sort.String() + "|" + string(k.category) }

type directoryEntry struct {
	page DirectorySlice
	at   time.Time
}

var _ Directory = (*sharedDirectory)(nil)

func (d *sharedDirectory) warm(key directoryKey) (DirectorySlice, bool) {
	d.mu.Lock()
	defer d.mu.Unlock()
	e, ok := d.entries[key]
	if !ok || d.now().Sub(e.at) >= DirectoryTTL {
		return DirectorySlice{}, false
	}
	return cloneSlice(e.page), true
}

func cloneAll(in []Community) []Community {
	out := make([]Community, len(in))
	for i, c := range in {
		out[i] = clone(c)
	}
	return out
}

func cloneSlice(in DirectorySlice) DirectorySlice {
	out := DirectorySlice{Active: cloneAll(in.Active)}
	if in.Next != nil {
		n := *in.Next
		out.Next = &n
	}
	return out
}

// directoryQuery runs one directory query of DirectoryMax rows for key, after the anchor (nil: the first page).
func directoryQuery(ctx context.Context, repo Repo, key directoryKey, after *DirectoryAnchor) ([]Community, error) {
	if key.sort == SortNew {
		return repo.ListNewest(ctx, key.category, DirectoryMax, after)
	}
	return repo.ListByMemberCount(ctx, key.category, DirectoryMax, after)
}

// sliceOf keeps the ACTIVE rows (a SUSPENDED or ARCHIVED community is not listed; a short page is fine) and anchors the next
// page on the last row queried when the query returned a full page.
func sliceOf(rows []Community) DirectorySlice {
	out := DirectorySlice{Active: make([]Community, 0, len(rows))}
	for _, c := range rows {
		if c.Status == StatusActive {
			out.Active = append(out.Active, c)
		}
	}
	if len(rows) >= DirectoryMax {
		last := rows[len(rows)-1]
		out.Next = &DirectoryAnchor{MemberCount: last.MemberCount, CreatedAt: last.CreatedAt, CommunityID: last.ID}
	}
	return out
}

// First implements Directory. Staleness bound: DirectoryTTL.
func (d *sharedDirectory) First(ctx context.Context, sort DirectorySort, category Category) (DirectorySlice, bool, error) {
	key := directoryKey{sort: sort, category: category}
	if p, ok := d.warm(key); ok {
		return p, true, nil
	}
	v, err, _ := d.sf.Do(key.String(), func() (any, error) {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancel()
		rows, err := directoryQuery(rctx, d.repo, key, nil)
		if err != nil {
			return nil, err
		}
		page := sliceOf(rows)
		d.mu.Lock()
		if d.entries == nil {
			d.entries = map[directoryKey]directoryEntry{}
		}
		d.entries[key] = directoryEntry{page: page, at: d.now()}
		d.mu.Unlock()
		return page, nil
	})
	if err != nil {
		return DirectorySlice{}, false, err
	}
	page, _ := v.(DirectorySlice)
	return cloneSlice(page), false, nil
}

// membershipsCached is the caller's communityMemberships for the directory's viewer_role only, cached 60 s per uid (staleness bound:
// a join or leave on another instance, a ban or an eraser run shows within 60 s; this instance's own Join, Leave and Create drop the
// entry at once). Join's joined cap and ListMyCommunities never use it: they read fresh.
func (s *service) membershipsCached(ctx context.Context, uid string) (Memberships, error) {
	if m, ok := s.cache.getMemberships(uid); ok {
		return m, nil
	}
	m, err := s.d.Repo.Memberships(ctx, uid)
	if err != nil {
		return Memberships{}, err
	}
	s.cache.putMemberships(uid, m)
	return m, nil
}

const directoryTokenVersion = "v1"

func directoryBinding(uid string, key directoryKey) string {
	b := "communities|directory|" + uid + "|" + key.sort.String()
	if key.category != "" { // a page of every category keeps the binding it had before categories
		b += "|" + string(key.category)
	}
	return b
}

func directoryTokenDoc(a DirectoryAnchor) string {
	return directoryTokenVersion + ":" + strconv.FormatInt(a.MemberCount, 10) + ":" + strconv.FormatInt(a.CreatedAt.UnixNano(), 10) + ":" + a.CommunityID
}

// decodeDirectoryAnchor opens a directory page token sealed to binding: nil for "" (the first page), VALIDATION "page_token"
// for a tampered, expired, foreign or other-sort token.
func decodeDirectoryAnchor(key []byte, binding, token string, now time.Time) (*DirectoryAnchor, error) {
	if token == "" {
		return nil, nil
	}
	cur, err := cursor.DecodeAt(key, binding, token, now)
	if err != nil || cursor.IsFirstPage(cur) {
		return nil, errPageToken()
	}
	parts := strings.Split(cur.DocID, ":")
	if len(parts) != 4 || parts[0] != directoryTokenVersion || !ids.ValidPostID(parts[3]) {
		return nil, errPageToken()
	}
	n, err := strconv.ParseInt(parts[1], 10, 64)
	if err != nil || n < 0 {
		return nil, errPageToken()
	}
	at, err := strconv.ParseInt(parts[2], 10, 64)
	if err != nil {
		return nil, errPageToken()
	}
	return &DirectoryAnchor{MemberCount: n, CreatedAt: time.Unix(0, at).UTC(), CommunityID: parts[3]}, nil
}

// ListCommunities implements Service. Order, cheapest first: the category, the sealed page token (a tampered, expired, foreign,
// other-sort or other-category token stops here, before any lookup), the page (the first from the shared Directory entry, a later one from one Repo query of
// DirectoryMax), then the caller's memberships (cached 60 s) for viewer_role. ACTIVE rows only, no block filtering (D7); the role
// comes from the community doc (OWNER, MODERATOR) and the memberships (MEMBER, BANNED). The token is issued whenever the query
// returned a full page, anchored on the last row queried (so a page may be short while the token is set).
func (s *service) ListCommunities(ctx context.Context, uid string, in DirectoryInput) (DirectoryPage, error) {
	begin(ctx, "directory")
	logger.SetRequestField(ctx, "sort", in.Sort.String())
	if in.Category != "" && !in.Category.Valid() {
		return DirectoryPage{}, mapErr(ctx, "directory", uid, "", apierr.Validation("category", "category is not a known value"))
	}
	logger.SetRequestField(ctx, "category", string(in.Category))
	key := directoryKey{sort: in.Sort, category: in.Category}
	binding := directoryBinding(uid, key)
	if in.PageToken != "" && len(s.d.CursorKey) == 0 {
		return DirectoryPage{}, mapErr(ctx, "directory", uid, "", errors.New("communities: page tokens are not wired (no CursorKey)"))
	}
	after, err := decodeDirectoryAnchor(s.d.CursorKey, binding, in.PageToken, s.now())
	if err != nil {
		return DirectoryPage{}, mapErr(ctx, "directory", uid, "", err)
	}
	var page DirectorySlice
	if after == nil {
		var warm bool
		page, warm, err = s.listing.First(ctx, in.Sort, in.Category)
		logger.SetRequestField(ctx, fieldCacheHit, warm)
	} else {
		var rows []Community
		rows, err = directoryQuery(ctx, s.d.Repo, key, after)
		page = sliceOf(rows)
	}
	if err != nil {
		return DirectoryPage{}, mapErr(ctx, "directory", uid, "", err)
	}
	ms, err := s.membershipsCached(ctx, uid)
	if err != nil {
		return DirectoryPage{}, mapErr(ctx, "directory", uid, "", err)
	}
	joined, banned, requested := setOf(ms.Joined), setOf(ms.Banned), setOf(ms.Requested)
	out := DirectoryPage{Views: make([]View, 0, len(page.Active))}
	for _, c := range page.Active {
		out.Views = append(out.Views, View{Community: c, Role: viewerRole(c, uid, joined, banned, requested)})
	}
	// Without a CursorKey (a test wiring) the list ends at the first page rather than issuing an unsealed token.
	if page.Next != nil && len(s.d.CursorKey) > 0 {
		now := s.now()
		out.NextPageToken = cursor.EncodeAt(s.d.CursorKey, binding, cursor.Cursor{CreatedAt: now, DocID: directoryTokenDoc(*page.Next)}, now)
	}
	return out, nil
}

func setOf(in []string) map[string]bool {
	m := make(map[string]bool, len(in))
	for _, v := range in {
		m[v] = true
	}
	return m
}

// memberItems builds the member rows exactly as ListCommunityMembers shows them (SearchCommunityMembers reuses it): a row
// whose account is missing or not ACTIVE is left out, and so are the D7 drops for a caller who is not the owner or a
// moderator (a member the caller blocks or who blocks the caller; a muted member is shown). The role is BANNED on the
// banned page, else the community document's role (MEMBER when none). The drops are logged by cause, never the uids.
func memberItems(ctx context.Context, c Community, rows []MemberRow, profiles map[string]identity.Profile, snap graph.Snapshot, isMod bool, f MemberFilter) []MemberItem {
	items := make([]MemberItem, 0, len(rows))
	var inactive, blocked, blockedBy int
	for _, r := range rows {
		p, ok := profiles[r.UID]
		switch {
		case !ok || p.Status != identity.AccountStatusActive:
			inactive++
			continue
		case !isMod && snap.Blocked[r.UID]:
			blocked++
			continue
		case !isMod && snap.BlockedBy[r.UID]:
			blockedBy++
			continue
		}
		var role Role
		switch f {
		case FilterBanned:
			role = RoleBanned
		case FilterRequested:
			role = RoleRequested
		default:
			if role = c.RoleOf(r.UID); role == RoleNone {
				role = RoleMember
			}
		}
		items = append(items, MemberItem{Profile: p, Since: r.At, Relationship: graph.RelationshipFor(snap, r.UID), Role: role})
	}
	logger.SetRequestField(ctx, fieldRowsDropped, inactive+blocked+blockedBy)
	logger.SetRequestField(ctx, fieldDroppedBy, map[string]int{causeInactive: inactive, causeBlocked: blocked, causeBlockedBy: blockedBy})
	return items
}

func membersBinding(uid, cid string, f MemberFilter) string {
	return cursorBindingLabel + "|" + uid + "|" + cid + "|" + f.String()
}

func errPageToken() *apierr.Error { return apierr.Validation("page_token", "invalid page_token") }

// requireReadable is the private-community read gate of the member page and member search: a PRIVATE community answers only
// its members (the owner and moderators are members), from the 60 s member cache; anyone else gets FORBIDDEN private_community.
// A PUBLIC community passes with no read.
func (s *service) requireReadable(ctx context.Context, c Community, uid string) error {
	if !c.Private() || c.RoleOf(uid) != RoleNone {
		return nil
	}
	st, err := s.MemberState(ctx, c.ID, uid)
	if err != nil {
		return mapErr(ctx, "private_gate", uid, c.ID, err)
	}
	if st != MemberJoined {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:private")
		return Forbidden(ReasonPrivate)
	}
	return nil
}

// ListCommunityMembers implements Service. Order, cheapest first: the community id and the sealed page token
// (a tampered, expired, foreign or wrong-filter token stops here), the community (cache first; missing and SUSPENDED
// are the one NOT_FOUND), the BANNED gate (the community document alone decides, so a member asking for BANNED stops after the community
// read), the page query, the live profiles (Directory drops accounts that are not ACTIVE) and the caller's graph.
//
// D7 drops for a caller who is not the owner or a moderator: a member the caller blocks or who blocks the caller; a muted member is
// shown. The owner and moderators see every member either way (F14), so they can ban. A token is issued whenever the query returned a
// full page (the last row queried, not the last row kept), so a page may be short while the token is set.
func (s *service) ListCommunityMembers(ctx context.Context, uid string, in MembersInput) (MembersPage, error) {
	begin(ctx, "members")
	cid := in.CommunityID
	if err := ValidateCommunityID(cid); err != nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, err)
	}
	size := limits.ClampPageSize(in.PageSize)
	binding := membersBinding(uid, cid, in.Filter)
	var after *cursor.Cursor
	if in.PageToken != "" {
		cur, err := cursor.Decode(s.d.CursorKey, binding, in.PageToken)
		if err != nil || !ids.ValidUID(cur.DocID) {
			return MembersPage{}, mapErr(ctx, "members", uid, cid, errPageToken())
		}
		after = &cur
	}
	c, err := s.loadCommunity(ctx, cid)
	if err != nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, err)
	}
	if c.Status == StatusSuspended {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, ErrNotFound)
	}
	if err := s.requireReadable(ctx, c, uid); err != nil {
		return MembersPage{}, err
	}
	isMod := c.RoleOf(uid) != RoleNone // OWNER or MODERATOR, from the community document
	if in.Filter != FilterJoined && !isMod {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:not_moderator")
		return MembersPage{}, Forbidden(ReasonNotModerator)
	}
	var rows []MemberRow
	more := false
	if in.Filter == FilterModerators {
		rows, more, err = s.moderatorRows(ctx, c, size, after)
	} else {
		rows, err = s.d.Repo.ListMembers(ctx, MembersQuery{
			CommunityID: cid, Banned: in.Filter == FilterBanned, Requested: in.Filter == FilterRequested, Limit: size, After: after,
		})
		more = len(rows) == size
	}
	if err != nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, err)
	}
	if len(rows) == 0 {
		return MembersPage{}, nil
	}
	uids := make([]string, len(rows))
	for i, r := range rows {
		uids[i] = r.UID
	}
	profiles, err := s.d.Directory.GetProfiles(ctx, uids)
	if err != nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, fmt.Errorf("load members: %w", err))
	}
	if s.d.Graph == nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, errors.New("graph reader is not wired"))
	}
	snap, err := s.d.Graph.Snapshot(ctx, uid)
	if err != nil {
		return MembersPage{}, mapErr(ctx, "members", uid, cid, fmt.Errorf("load graph: %w", err))
	}
	page := MembersPage{Items: memberItems(ctx, c, rows, profiles, snap, isMod, in.Filter)}
	if more {
		last := rows[len(rows)-1]
		page.NextPageToken = cursor.Encode(s.d.CursorKey, binding, cursor.Cursor{CreatedAt: last.At, DocID: last.UID})
	}
	return page, nil
}
