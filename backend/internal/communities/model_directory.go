package communities

import (
	"context"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// Category is a community's topic, the stored `category` field: one of the fixed names below, or "" for none (a community
// written before categories).
type Category string

const (
	CategorySports   Category = "SPORTS"
	CategoryTech     Category = "TECH"
	CategoryFood     Category = "FOOD"
	CategoryArt      Category = "ART"
	CategoryMusic    Category = "MUSIC"
	CategoryGaming   Category = "GAMING"
	CategoryLearning Category = "LEARNING"
	CategoryOther    Category = "OTHER"
)

// Categories is the fixed list, in display order.
var Categories = []Category{CategorySports, CategoryTech, CategoryFood, CategoryArt, CategoryMusic, CategoryGaming, CategoryLearning, CategoryOther}

// Valid reports whether c is one of Categories ("" is not).
func (c Category) Valid() bool {
	for _, k := range Categories {
		if c == k {
			return true
		}
	}
	return false
}

// DirectorySort is the order of the ListCommunities directory.
type DirectorySort int

const (
	// SortTop is most members first, ties by id descending (the proto's UNSPECIFIED and TOP).
	SortTop DirectorySort = iota
	// SortNew is newest first: createdAt descending, ties by id descending.
	SortNew
)

// String is the sort's name in a cursor binding and a log line.
func (s DirectorySort) String() string {
	if s == SortNew {
		return "new"
	}
	return "top"
}

// DirectoryAnchor is the position after which a directory page starts: the last row the previous page's query returned
// (ACTIVE or not). MemberCount is used by SortTop only, CreatedAt by SortNew only.
type DirectoryAnchor struct {
	MemberCount int64
	CreatedAt   time.Time
	CommunityID string
}

// DirectorySlice is one directory query's answer: the ACTIVE rows, in order, and the anchor of the next page (nil when
// the query returned fewer than DirectoryMax rows, the end of the list).
type DirectorySlice struct {
	Active []Community
	Next   *DirectoryAnchor
}

// Directory is the listing seam of ListCommunities: the first page of each sort, shared by every viewer of this instance.
// The Stage 0 implementation is one Firestore query per sort behind a 5 minute instance entry; the W4 discovery engine
// replaces it behind this interface without touching the handler or the viewer-role logic. Later pages are not cached:
// the service reads them from the Repo on each call.
type Directory interface {
	// First returns the first page of sort in category ("": all) (at most DirectoryMax rows queried, the ACTIVE ones kept)
	// with whether the entry was already warm. The slice is the caller's to keep. Staleness bound: DirectoryTTL (5 minutes), so a suspension, an
	// archive or a new community reaches the first page within 5 minutes on every instance.
	First(ctx context.Context, sort DirectorySort, category Category) (page DirectorySlice, warm bool, err error)
}

// DirectoryMax is the Limit of each directory query (50, the platform maximum).
const DirectoryMax = 50

// DirectoryTTL is the staleness bound of the shared directory entry.
const DirectoryTTL = 5 * time.Minute

// DirectoryInput is a ListCommunities request after the transport layer.
type DirectoryInput struct {
	Sort DirectorySort
	// Category "" is every category; anything else must be Valid.
	Category  Category
	PageToken string
}

// DirectoryPage is one ListCommunities page. A page may be short (non-ACTIVE rows dropped) while NextPageToken is set.
type DirectoryPage struct {
	Views         []View
	NextPageToken string
}

// MemberFilter selects the rows of ListCommunityMembers (named after the member doc's state, not a role).
type MemberFilter int

const (
	// FilterJoined lists JOINED members, the owner and moderators included (the proto's UNSPECIFIED and JOINED).
	FilterJoined MemberFilter = iota
	// FilterBanned lists BANNED users; the owner and moderators only.
	FilterBanned
	// FilterModerators lists the owner and the moderators (the community document's roles, F24); the owner and moderators
	// only.
	FilterModerators
	// FilterRequested lists the pending join requests of a PRIVATE community, oldest first; the owner and moderators only.
	FilterRequested
)

// String is the filter's name in a cursor binding and a log line.
func (f MemberFilter) String() string {
	switch f {
	case FilterBanned:
		return "banned"
	case FilterModerators:
		return "moderators"
	case FilterRequested:
		return "requested"
	}
	return "joined"
}

// MemberEntry is one member doc as the batch read sees it: its state and the time of that state (joinedAt for JOINED,
// bannedAt for BANNED).
type MemberEntry struct {
	State MemberState
	At    time.Time
}

// MembersInput is a ListCommunityMembers request after the transport layer. PageSize 0 is the default (20), over 50 is clamped.
type MembersInput struct {
	CommunityID string
	Filter      MemberFilter
	PageSize    int32
	PageToken   string
}

// MemberItem is one row of a member page: the live profile, the caller's relationship, the row's role and since (joinedAt, or bannedAt
// on the banned page).
type MemberItem struct {
	Profile      identity.Profile
	Since        time.Time
	Relationship graph.Relationship
	Role         Role
}

// MembersPage is one page of ListCommunityMembers. A page may be short (dropped rows) while NextPageToken is set.
type MembersPage struct {
	Items         []MemberItem
	NextPageToken string
}

// MemberRow is one communityMembers document as the member page query returns it: the uid (the doc id) and joinedAt or bannedAt.
type MemberRow struct {
	UID string
	At  time.Time
}

// MembersQuery is one member page query (`ORDER BY joinedAt|bannedAt DESC, __name__ DESC LIMIT n`). After is the last row of the
// previous page (At, UID); nil is the first page.
type MembersQuery struct {
	CommunityID string
	Banned      bool
	// Requested lists REQUESTED docs by requestedAt ASC, __name__ ASC instead (oldest request first).
	Requested bool
	Limit     int
	After     *cursor.Cursor
}
