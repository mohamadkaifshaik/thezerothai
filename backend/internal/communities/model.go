package communities

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// Field limits of a community, in code points after trim and NFC. The number of rules and the capped arrays are
// config (COMMUNITY_MAX_RULES, COMMUNITY_MODLOG_MAX), not constants.
const (
	MinNameRunes        = 1
	MaxNameRunes        = 30
	MaxDescriptionRunes = 160
	MinRuleTitleRunes   = 1
	MaxRuleTitleRunes   = 60
	MaxRuleTextRunes    = 300
)

// DeletedMarker replaces a deleted account's uid in the moderation log (the same marker messaging uses). A log entry keeps its
// action and time, so the owner still sees that something happened.
const DeletedMarker = "_deleted"

// PlatformMarker is the modlog actor of an operator action: `opsctl community restore-hidden` writes one
// RESTORE entry per run with this actor. Like DeletedMarker it can never be a uid (a uid has no `_`), so I-L, the eraser scrub
// and the export never match it. On the wire it is an unset actor with actor_deleted false.
const PlatformMarker = "_platform"

// Status is communities/{cid}.status.
type Status string

const (
	// StatusActive is the normal state.
	StatusActive Status = "ACTIVE"
	// StatusArchived is read-only and out of the directory (F12): the owner's account was deleted with no ACTIVE moderator to take
	// over, or opsctl archived it.
	StatusArchived Status = "ARCHIVED"
	// StatusSuspended is the platform's offline switch (opsctl).
	StatusSuspended Status = "SUSPENDED"
)

// Visibility is communities/{cid}.visibility, fixed at creation (F6).
const (
	// VisibilityPublic: anyone signed in reads the feed, the posts and the members.
	VisibilityPublic = "PUBLIC"
	// VisibilityPrivate: the community is listed, but its posts and members are for members only.
	VisibilityPrivate = "PRIVATE"
)

// MemberState is communityMembers/{uid}.state: never a role.
type MemberState string

const (
	// MemberNone is the absence of a member doc.
	MemberNone MemberState = ""
	// MemberJoined: the doc carries joinedAt.
	MemberJoined MemberState = "JOINED"
	// MemberBanned: the doc carries bannedAt.
	MemberBanned MemberState = "BANNED"
	// MemberRequested: a pending request to join a PRIVATE community; the doc carries requestedAt and counts in the
	// community's pendingRequestCount and the requester's memberships.requested.
	MemberRequested MemberState = "REQUESTED"
	// MemberDeclined: a declined request; the doc carries declinedAt so a new request waits RequestCooldown. Nobody lists it.
	MemberDeclined MemberState = "DECLINED"
)

// Role is the viewer's role in a community, computed from the community doc (OWNER, MODERATOR) and the member doc
// (MEMBER, BANNED); the client never infers one.
type Role int

// The five roles of D4, and REQUESTED (6c-2).
const (
	RoleNone Role = iota
	RoleOwner
	RoleModerator
	RoleMember
	RoleBanned
	// RoleRequested is a caller with a pending join request (a PRIVATE community): not a member.
	RoleRequested
)

// Moderation-log actions.
const (
	ActionHide          = "HIDE"
	ActionRestore       = "RESTORE"
	ActionBan           = "BAN"
	ActionUnban         = "UNBAN"
	ActionMakeModerator = "MAKE_MODERATOR"
	ActionRemoveMod     = "REMOVE_MODERATOR"
	ActionEdit          = "EDIT"
	ActionModeratorLeft = "MODERATOR_LEFT"
	ActionOwnerHandover = "OWNER_HANDOVER"
	ActionRemoveMember  = "REMOVE_MEMBER"
	ActionPin           = "PIN"
	ActionUnpin         = "UNPIN"
	ActionApproveReq    = "APPROVE_REQUEST"
	ActionDeclineReq    = "DECLINE_REQUEST"
)

// Join request caps of a PRIVATE community (Phase 6 design note, approved recommendations).
const (
	// MaxPendingRequests is the most pending requests one community holds (LIMIT_REACHED community_pending_requests).
	MaxPendingRequests = 200
	// MaxRequestsPerUser is the most pending requests one account holds (LIMIT_REACHED community_join_requests).
	MaxRequestsPerUser = 20
	// RequestCooldown is how long after a decline a new request waits (LIMIT_REACHED community_join_declined, retry_after).
	RequestCooldown = 7 * 24 * time.Hour
)

// Rule is one community rule: title 1-60 code points on one line, text 0-300 (the bio rules).
type Rule struct {
	Title string
	Text  string
}

// LogEntry is one communities/{cid}.modlog element. Actor and Target are a uid or DeletedMarker; Target and PostID are empty
// when not applicable; the author of a hidden post is never stored.
type LogEntry struct {
	Seq    int64
	At     time.Time
	Actor  string
	Action string
	Target string
	PostID string
	// Reason is the actor's text (reason.go); it leaves with the account of either person.
	Reason string
}

// Removal is one communities/{cid}.recentRemovals element (a hide, A3). Written from then on.
type Removal struct {
	PostID string
	At     time.Time
}

// Community is one communities/{cid} document as the module sees it. Slices are copies the caller may keep.
type Community struct {
	ID   string
	Name string
	// NameLower is the stored search key (namekey.Fold(Name)); "" until the backfill on a community written before the field.
	NameLower           string
	Description         string
	Rules               []Rule
	OwnerID             string // "" only when ARCHIVED (or SUSPENDED) with no successor (F12)
	ModeratorIDs        []string
	MemberCount         int64
	Status              Status
	Visibility          string
	RecentRemovals      []Removal
	RemovalsTruncatedAt time.Time // zero = never
	Modlog              []LogEntry
	ModlogSeq           int64
	CreatedAt           time.Time
	UpdatedAt           time.Time
	// Category is the owner's pick; "" for a community written before categories.
	Category Category
	// Avatar is the community's avatar; zero when none.
	Avatar Avatar
	// PinnedPostIDs are the pinned root posts, newest pin first, at most MaxPins (SetCommunityPin).
	PinnedPostIDs []string
	// PendingRequests is how many join requests wait (a PRIVATE community); shown to the owner and moderators only.
	PendingRequests int64
	// PostApproval is which new root posts and quotes wait for a moderator (PostApprovalOff when never set).
	PostApproval PostApproval
}

// PostApproval is a community's post approval setting (UpdateCommunity, owner only). Stored as written; absent is PostApprovalOff.
type PostApproval string

const (
	PostApprovalOff        PostApproval = ""
	PostApprovalNewMembers PostApproval = "new_members"
	PostApprovalAll        PostApproval = "all"
	// postApprovalUnknown is a wire value this server does not know: VALIDATION "post_approval".
	postApprovalUnknown PostApproval = "unknown"
)

// NewMemberWindow is how long after joining a member counts as new for PostApprovalNewMembers.
const NewMemberWindow = 7 * 24 * time.Hour

// Valid reports a setting UpdateCommunity accepts.
func (a PostApproval) Valid() bool {
	return a == PostApprovalOff || a == PostApprovalNewMembers || a == PostApprovalAll
}

// HoldsPostOf reports whether a new root post or quote by uid, JOINED at joinedAt (zero when unknown: treated as new), waits for approval
// at now. The owner and moderators are never held.
func (c Community) HoldsPostOf(uid string, joinedAt, now time.Time) bool {
	if c.RoleOf(uid) != RoleNone {
		return false
	}
	switch c.PostApproval {
	case PostApprovalAll:
		return true
	case PostApprovalNewMembers:
		return joinedAt.IsZero() || now.Sub(joinedAt) < NewMemberWindow
	}
	return false
}

// MaxPins is how many posts a community can pin (COMMUNITY_MAX_PINS).
const MaxPins = 3

// Avatar is a community's avatar: the COMMUNITY_AVATAR media id and its public URLs (400 px, 96 px).
type Avatar struct {
	MediaID, URL, ThumbURL string
}

// RoleOf is the community-doc half of the role (D4): OWNER, MODERATOR or, for everyone else, none (the member doc decides).
// Private reports a PRIVATE community: its posts and member list are for members only.
func (c Community) Private() bool { return c.Visibility == VisibilityPrivate }

func (c Community) RoleOf(uid string) Role {
	switch {
	case uid != "" && c.OwnerID == uid:
		return RoleOwner
	case uid != "" && containsString(c.ModeratorIDs, uid):
		return RoleModerator
	}
	return RoleNone
}

func containsString(s []string, v string) bool {
	for _, x := range s {
		if x == v {
			return true
		}
	}
	return false
}

// Memberships is communityMemberships/{uid}: the per-user index of the communities the user joined, owns, is banned
// from or appears in a moderation log of (I-L). Written only in the transaction of the document it mirrors.
type Memberships struct {
	Joined, Owned, Banned, Modlogged []string
	// Requested are the PRIVATE communities the account has a pending join request in (at most MaxRequestsPerUser).
	Requested []string
	// LastCreatedAt is when the account last created a community (zero = never, or before the field existed). The open-creation
	// 24 h guard reads it in the create transaction.
	LastCreatedAt time.Time
}

// CreateInput is a CreateCommunity request after the transport layer.
type CreateInput struct {
	Key         string
	Name        string
	Description string
	Rules       []Rule
	// Category "" is none (an older client); anything else must be Valid.
	Category Category
	// Visibility is VisibilityPublic or VisibilityPrivate; anything else (an unknown wire value) is VALIDATION "visibility".
	Visibility string
}

// UpdateInput is an UpdateCommunity request: a nil field is unchanged; Rules non-nil replaces every rule (an empty list removes them
// all).
type UpdateInput struct {
	Key         string
	CommunityID string
	Name        *string
	Description *string
	Rules       *[]Rule
	// Category nil is unchanged; set, it must be Valid (a category cannot be cleared).
	Category *Category
	// AvatarMediaID nil is unchanged; "" removes the avatar; otherwise a COMMUNITY_AVATAR media id of the caller's.
	AvatarMediaID *string
	// PostApproval nil is unchanged; set, it must be Valid.
	PostApproval *PostApproval
}

// View is a community as one caller sees it: the document and the caller's role.
type View struct {
	Community Community
	Role      Role
	// Activity is set by WithActivity only.
	Activity Activity
}

// Person is one role holder on GetCommunity: the live profile row and the caller's relationship to it.
type Person struct {
	Profile      identity.Profile
	Relationship graph.Relationship
}

// Detail is what GetCommunity answers: the header, the owner (nil when none or not ACTIVE) and the ACTIVE moderators in appointment
// order.
type Detail struct {
	View       View
	Owner      *Person
	Moderators []Person
}

// Service is everything the CommunityService handlers call (the seam: handlers call only this): Create, Update
// and Get; Join, Leave and the lists; the moderation calls.
type Service interface {
	// Moderation is the owner and moderator surface: Hide, Restore, SetMemberRole and ListModerationLog.
	Moderation
	// CreateCommunity creates a community owned by uid, who becomes its first member. COMMUNITY_CREATORS is checked first (FORBIDDEN
	// not_creator, before any read), then the key and the text rules. The owned cap is exact and lifetime. A replay
	// and a refused request write nothing.
	CreateCommunity(ctx context.Context, uid string, in CreateInput) (View, error)
	// UpdateCommunity changes the set fields of uid's own community. A request that changes nothing writes only the idempotency doc; a
	// replay writes nothing.
	UpdateCommunity(ctx context.Context, uid string, in UpdateInput) (View, error)
	// GetCommunity returns one community with its owner and moderators as uid may see it. It writes nothing.
	GetCommunity(ctx context.Context, uid, communityID string) (Detail, error)
	// JoinCommunity makes uid a JOINED member. One transaction that never reads the community document: memberCount is a
	// blind Increment and the status comes from the 60 s cache. Already a member writes only the idempotency doc;
	// banned or at the cap writes nothing; a replay writes nothing.
	JoinCommunity(ctx context.Context, uid string, in MembershipInput) (View, error)
	// LeaveCommunity removes uid's membership. The owner cannot leave. A moderator also leaves moderatorIds in the same transaction (logged
	// MODERATOR_LEFT). The community is read fresh in the transaction for a caller who may be a moderator. A caller who is not a member
	// writes only the idempotency doc; the owner and a replay write nothing.
	LeaveCommunity(ctx context.Context, uid string, in MembershipInput) (View, error)
	// ListMyCommunities lists the communities uid is JOINED in, newest join first (not paged at Stage 0). Community documents that are
	// not cached are read.
	ListMyCommunities(ctx context.Context, uid, pageToken string) (MyCommunities, error)
	// WithActivity fills Activity on views the caller was just answered with (activity.go). seen is the newest post they saw, by
	// community. It never fails: a number that cannot be read stays 0.
	WithActivity(ctx context.Context, uid string, views []View, seen map[string]string)
	// ListCommunities is one directory page: ACTIVE communities in the order in.Sort names, the first page from the shared Directory
	// entry (5 min), later pages from the Repo, with the caller's role per row (memberships cached 60 s).
	ListCommunities(ctx context.Context, uid string, in DirectoryInput) (DirectoryPage, error)
	// ListCommunityMembers is one member page (BANNED for the owner and moderators only).
	ListCommunityMembers(ctx context.Context, uid string, in MembersInput) (MembersPage, error)
	// SearchCommunities is ACTIVE communities whose folded name starts with prefix (F21, search.SearchCommunities), in
	// folded-name order, with the caller's role per row; prefix is already folded (namekey.Query). See search.go.
	SearchCommunities(ctx context.Context, uid, prefix string, pageSize int32, pageToken string) (SearchPage, error)
	// SearchCommunityMembers finds members (JOINED) or, for the owner and moderators, banned users of one community by
	// handle prefix: at most limit rows (1..20), handle order, no page token (F36, FEATURE_COMMUNITY_MEMBER_SEARCH).
	SearchCommunityMembers(ctx context.Context, uid string, in SearchInput) ([]MemberItem, error)
}

// IDSource issues community ids (a Snowflake node, rule 1). *snowflake.Node satisfies it.
type IDSource interface {
	Generate() string
}

// Outcome is how a repository write ended.
type Outcome int

const (
	// Written: the documents changed.
	Written Outcome = iota
	// Replayed: the idempotency record already existed and answered; nothing was written.
	Replayed
	// Unchanged: only the idempotency document was written.
	Unchanged
)

// Errors of the repository, mapped to Connect codes by the service only.
var (
	// ErrNotFound is the one cause-blind answer for a community the caller cannot reach: missing, or SUSPENDED (N3).
	ErrNotFound = errors.New("communities: community not found")
	// ErrKeyReused: the idempotency key was used for a different request body.
	ErrKeyReused = errors.New("communities: idempotency key reused")
	// ErrOwnedLimit: the creator is at COMMUNITIES_MAX_OWNED.
	ErrOwnedLimit = errors.New("communities: owned limit reached")
	// ErrJoinedLimit: the creator is at COMMUNITIES_MAX_JOINED.
	// (CreatedRecentlyError is the third create cap: it carries when the next create can work.)
	ErrJoinedLimit = errors.New("communities: joined limit reached")
	// ErrNotOwner: the caller is not the community's owner.
	ErrNotOwner = errors.New("communities: not the owner")
	// ErrArchived: the community is ARCHIVED.
	ErrArchived = errors.New("communities: community archived")
	// ErrBanned: the caller is BANNED from the community (JoinCommunity).
	ErrBanned = errors.New("communities: banned from the community")
	// ErrOwnerLeave: the caller owns the community and so cannot leave it (LeaveCommunity).
	ErrOwnerLeave = errors.New("communities: the owner cannot leave")
	// ErrPendingCap: the community holds MaxPendingRequests requests (LIMIT_REACHED community_pending_requests).
	ErrPendingCap = errors.New("communities: pending request limit reached")
	// ErrRequestCap: the caller holds MaxRequestsPerUser requests (LIMIT_REACHED community_join_requests).
	ErrRequestCap = errors.New("communities: join request limit reached")
	// ErrAvatarNotReady is an avatar media id the caller may not set (missing, someone else's, wrong purpose, not
	// published, retired, already attached, or swept): one answer, no oracle.
	ErrAvatarNotReady = errors.New("communities: avatar media not ready")
)

// CreateParams is one CreateCommunity write.
type CreateParams struct {
	UID, ID, IdemKey, RequestHash string
	Name, Description             string
	Rules                         []Rule
	Category                      Category
	Visibility                    string // VisibilityPublic or VisibilityPrivate
	MaxOwned, MaxJoined           int
	// MinGap, when > 0, refuses a create less than MinGap after the account's last one (CreatedRecentlyError). The service sets
	// CreateGap in open mode for callers outside COMMUNITY_CREATORS, and 0 otherwise.
	MinGap time.Duration
}

// CreateResult is what Repo.Create answers. Community is the stored document (on a replay, re-read).
type CreateResult struct {
	Outcome   Outcome
	Community Community
}

// UpdateParams is one UpdateCommunity write. ModlogMax is COMMUNITY_MODLOG_MAX.
type UpdateParams struct {
	UID, ID, IdemKey, RequestHash string
	Name, Description             *string
	Rules                         *[]Rule
	Category                      *Category
	AvatarMediaID                 *string
	PostApproval                  *PostApproval
	ModlogMax                     int
}

// UpdateResult is what Repo.Update answers. Community is the stored document after the write (on a replay, re-read).
type UpdateResult struct {
	Outcome   Outcome
	Community Community
}

// MembershipInput is a JoinCommunity or LeaveCommunity request after the transport layer.
type MembershipInput struct {
	Key         string
	CommunityID string
}

// MyCommunities is what ListMyCommunities answers: the caller's communities newest join first, each with the caller's role, and whether
// the caller may call CreateCommunity.
type MyCommunities struct {
	Items     []View
	CanCreate bool
}

// JoinParams is one JoinCommunity write.
type JoinParams struct {
	UID, ID, IdemKey, RequestHash string
	MaxJoined                     int
	// Private makes the join a request (state REQUESTED): the transaction then reads the community for the pending cap.
	Private bool
	// MemberCount is the count of the cached community: it decides whether the +1 goes to the pending documents (hotcount).
	MemberCount int64
}

// JoinResult is what Repo.Join answers. State is the caller's member state after the call (JOINED, or REQUESTED for a private
// community).
type JoinResult struct {
	Outcome Outcome
	State   MemberState
}

// LeaveParams is one LeaveCommunity write. ModeratorHint is the service's guess from the cached community that the caller may be a
// moderator; the repository also treats a community in the caller's modlogged as a hint (a promotion logs the target, I-L) and then
// reads the community fresh in the transaction.
type LeaveParams struct {
	UID, ID, IdemKey, RequestHash string
	ModeratorHint                 bool
	ModlogMax                     int
	MemberCount                   int64 // as in JoinParams
}

// LeaveResult is what Repo.Leave answers. State is the caller's member state after the call (none, or BANNED when the ban stays).
// Community is set only when the transaction read the community document (the moderator path): the freshly written document, which
// the service may cache.
type LeaveResult struct {
	Outcome   Outcome
	State     MemberState
	Community *Community
	// Withdrew: the caller had a pending join request, now gone (member_count unchanged).
	Withdrew bool
}

// Repo is the storage of the module (FirestoreRepo in production). Create and Update are one transaction each that reads the
// idempotency document first (a replay returns there) and writes it last.
type Repo interface {
	Create(ctx context.Context, p CreateParams) (CreateResult, error)
	Update(ctx context.Context, p UpdateParams) (UpdateResult, error)
	// Get reads communities/{id} outside any transaction: ErrNotFound when it does not exist. It
	// does not apply the SUSPENDED rule; the service does.
	Get(ctx context.Context, id string) (Community, error)
	// Member reads the member doc: MemberNone when there is none.
	Member(ctx context.Context, communityID, uid string) (MemberState, error)
	// Join is one transaction (see JoinCommunity): ErrBanned, ErrJoinedLimit, or ErrNotFound (the community document is gone)
	// leave nothing written.
	Join(ctx context.Context, p JoinParams) (JoinResult, error)
	// Leave is one transaction (see LeaveCommunity): ErrOwnerLeave and ErrNotFound leave nothing written.
	Leave(ctx context.Context, p LeaveParams) (LeaveResult, error)
	// Memberships reads communityMemberships/{uid} outside any transaction: empty when there is none.
	Memberships(ctx context.Context, uid string) (Memberships, error)
	// GetMany reads the community documents with one GetAll. Missing ids are absent from the map.
	GetMany(ctx context.Context, ids []string) (map[string]Community, error)
	// ListByMemberCount is the TOP directory query (memberCount DESC, __name__ DESC, Limit <= 50), in category ("" : all),
	// starting after after (nil: the first page); Status is not filtered.
	ListByMemberCount(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error)
	// ListNewest is the NEW directory query (createdAt DESC, __name__ DESC, Limit <= 50), in category ("": all), starting after
	// after (nil: the first page); Status is not filtered.
	ListNewest(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error)
	// ListMembers is one member page (joinedAt or bannedAt DESC, __name__ DESC; presence of the field is the filter).
	ListMembers(ctx context.Context, q MembersQuery) ([]MemberRow, error)
	// JoinedAmong reports which of uids are JOINED in communityID (ListCommonGround).
	JoinedAmong(ctx context.Context, communityID string, uids []string) (map[string]bool, error)
	// MembersByUID reads the member docs of uids in communityID with one GetAll (at most maxMembersByUID uids). A uid
	// without a JOINED or BANNED doc is absent from the map.
	MembersByUID(ctx context.Context, communityID string, uids []string) (map[string]MemberEntry, error)
	// SearchByName reads ACTIVE communities whose nameLower starts with prefix, nameLower then id ascending, strictly after
	// the anchor when set, at most limit (clamped to 1..SearchPageMax).
	SearchByName(ctx context.Context, prefix string, after *NameAnchor, limit int) ([]Community, error)
}

// CreatedRecentlyError is Repo.Create's answer when CreateParams.MinGap has not passed since the account's last create. Until is
// when a create can work again. Nothing is written.
type CreatedRecentlyError struct{ Until time.Time }

func (e *CreatedRecentlyError) Error() string { return "communities: created a community too recently" }

// DeclinedRecentlyError is Repo.Join's answer for a request less than RequestCooldown after a decline. Until is when a new request
// can work. Nothing is written.
type DeclinedRecentlyError struct{ Until time.Time }

func (e *DeclinedRecentlyError) Error() string { return "communities: join request declined recently" }
