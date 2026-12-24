package communities

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// Defaults for the moderation caps when a Limits value is zero (the config defaults, COMMUNITY_MAX_MODERATORS, COMMUNITY_RECENT_REMOVALS_MAX
// and COMMUNITY_MODLOG_MAX): a zero cap would make every append drop everything.
const (
	defaultMaxModerators     = 10
	defaultRecentRemovalsMax = 50
	defaultModlogCap         = 100
	// LogPageMax is the most entries ListModerationLog returns in one page (the default too).
	LogPageMax = 25
)

// Moderation is the owner and moderator surface of a community: the four calls behind HideCommunityPost,
// RestoreCommunityPost, SetMemberRole and ListModerationLog. The capped arrays (recentRemovals, modlog) sit behind it, so a later
// `modlog` collection changes no caller. *service implements it, and Service embeds it.
type Moderation interface {
	// HideCommunityPost removes the post from the community's view (A12). Owner or moderator (FORBIDDEN not_moderator otherwise), ARCHIVED is
	// COMMUNITY_STATE, a post that was not created into this community is NOT_FOUND. All reads are fresh. Already hidden writes only the
	// idempotency doc; a replay and a refused request write nothing.
	HideCommunityPost(ctx context.Context, uid string, in PostActionInput) error
	// RestoreCommunityPost is the reverse of HideCommunityPost, with the same roles and errors.
	RestoreCommunityPost(ctx context.Context, uid string, in PostActionInput) error
	// SetMemberRole bans, unbans, appoints or removes a moderator (D4). A request that changes nothing writes only the idempotency
	// doc; a replay and a refused request write nothing.
	SetMemberRole(ctx context.Context, uid string, in RoleInput) (RoleResult, error)
	// ListModerationLog is one page of the log, newest first, for the owner and moderators (FORBIDDEN not_moderator otherwise).
	ListModerationLog(ctx context.Context, uid string, in LogInput) (LogPage, error)
	// ListHiddenCommunityPosts is one page of the posts and replies still hidden in the community that a moderator may restore, post id
	// ascending, for the owner and moderators (FORBIDDEN not_moderator otherwise).
	ListHiddenCommunityPosts(ctx context.Context, uid string, in HiddenInput) (HiddenPostsPage, error)
	// SetCommunityPin pins or unpins a root post (pins.go). Owner or moderator (FORBIDDEN not_moderator otherwise), ARCHIVED is
	// COMMUNITY_STATE, a pin of a post not listed in this community is NOT_FOUND, a fourth pin is LIMIT_REACHED community_pins.
	SetCommunityPin(ctx context.Context, uid string, in PinInput) (View, error)
	// ListPendingCommunityPosts is one page of the posts waiting for approval, oldest first, for the owner and moderators (approval.go).
	ListPendingCommunityPosts(ctx context.Context, uid string, in HiddenInput) (PendingPostsPage, error)
	// DecideCommunityPost approves or declines a waiting post (approval.go). Owner or moderator (FORBIDDEN not_moderator otherwise),
	// ARCHIVED is COMMUNITY_STATE; a post not waiting in this community is a success that writes the idempotency doc only.
	DecideCommunityPost(ctx context.Context, uid string, in DecideInput) error
}

// HiddenInput is a ListHiddenCommunityPosts request after the transport layer. PageSize 0 is HiddenPageDefault; over HiddenPageMax is
// HiddenPageMax.
type HiddenInput struct {
	CommunityID string
	PageSize    int32
	PageToken   string
}

// HiddenItem is one hidden post with who hid it and why, from the newest HIDE entry of the log that names it: HiddenBy is nil and
// ByDeleted false when the log no longer holds one.
type HiddenItem struct {
	HiddenRow
	HiddenBy  *identity.Profile
	ByDeleted bool
	Reason    string
}

// HiddenPostsPage is one page of ListHiddenCommunityPosts. Items never hold a Moderated or Other row.
type HiddenPostsPage struct {
	Items         []HiddenItem
	NextPageToken string
}

// HiddenRowsReader reads one page of a community's hidden posts and replies after the post id `after`, outside any transaction and
// without reading the community. n is the rows the query read (Moderated and Other rows included) and last the id of the last one.
// FirestoreRepo implements it over the posts seam wired with WithHiddenPosts.
type HiddenRowsReader interface {
	ListHiddenRows(ctx context.Context, cid, after string, limit int) (rows []HiddenRow, last string, n int, err error)
}

// PostActionInput is a HideCommunityPost or RestoreCommunityPost request after the transport layer.
type PostActionInput struct {
	Key         string
	CommunityID string
	PostID      string
	// Reason is for HideCommunityPost only.
	Reason string
}

// RoleAction is what SetMemberRole does to its target.
type RoleAction int

// The eight actions of communities.proto MemberRoleAction (UNSPECIFIED is a VALIDATION error before it gets here).
const (
	RoleActionNone RoleAction = iota
	RoleActionBan
	RoleActionUnban
	RoleActionMakeModerator
	RoleActionRemoveModerator
	// RoleActionRemoveMember takes a JOINED plain member out without a ban (they may join again).
	RoleActionRemoveMember
	// RoleActionTransferOwnership makes a moderator the owner; the former owner becomes a moderator.
	RoleActionTransferOwnership
	// RoleActionApproveRequest makes a pending join request (REQUESTED) a membership.
	RoleActionApproveRequest
	// RoleActionDeclineRequest declines a pending join request; the requester may ask again after RequestCooldown.
	RoleActionDeclineRequest
)

func (a RoleAction) String() string {
	switch a {
	case RoleActionBan:
		return "ban"
	case RoleActionUnban:
		return "unban"
	case RoleActionMakeModerator:
		return "make_moderator"
	case RoleActionRemoveModerator:
		return "remove_moderator"
	case RoleActionRemoveMember:
		return "remove_member"
	case RoleActionTransferOwnership:
		return "transfer_ownership"
	case RoleActionApproveRequest:
		return "approve_request"
	case RoleActionDeclineRequest:
		return "decline_request"
	}
	return "none"
}

// RoleEvent is one committed SetMemberRole change: Actor (the owner or a moderator) took Action on Target in CommunityID.
// At is the commit time (the community's updatedAt), so each change has its own notification row and a later change of
// the same kind (a second ban after an unban) is a new one.
type RoleEvent struct {
	CommunityID string
	ActorUID    string
	TargetUID   string
	Action      RoleAction
	At          time.Time
}

// Events is the seam SetMemberRole tells about a committed change, so the target hears about it (apiserver adapts it to
// notifications.Emitter; communities never imports notifications). It runs after the commit and never inside a
// transaction, only for a write (never a replay or a no-op), and is best effort: it returns nothing and never fails the
// call.
type Events interface {
	RoleChanged(ctx context.Context, e RoleEvent)
}

// JoinRequestEvent is one new join request: Requester asked to join the PRIVATE community CommunityID at At. Moderators are the
// owner and the moderators of the community as the service saw it (the people to tell).
type JoinRequestEvent struct {
	CommunityID string
	Requester   string
	Moderators  []string
	At          time.Time
}

// JoinRequestEvents is the optional half of Events that hears about a new join request (a written JoinCommunity on a PRIVATE
// community, never a replay or an existing request). Same rules as Events: after the commit, best effort.
type JoinRequestEvents interface {
	JoinRequested(ctx context.Context, e JoinRequestEvent)
}

// RoleInput is a SetMemberRole request after the transport layer.
type RoleInput struct {
	Key         string
	CommunityID string
	UserID      string
	Action      RoleAction
	Reason      string
}

// RoleResult is what SetMemberRole answers: the target's role after the call and the community as the caller sees it.
type RoleResult struct {
	Role Role
	View View
}

// LogInput is a ListModerationLog request after the transport layer. PageSize 0 or over LogPageMax is LogPageMax.
type LogInput struct {
	CommunityID string
	PageSize    int32
	PageToken   string
}

// LogItem is one row of the moderation log with its people resolved. Actor and Target are nil when deleted (or never set); the flags say
// which.
type LogItem struct {
	Entry                       LogEntry
	Actor, Target               *identity.Profile
	ActorDeleted, TargetDeleted bool
}

// LogPage is one page of ListModerationLog.
type LogPage struct {
	Items         []LogItem
	NextPageToken string
}

// Errors of the moderation repository, mapped to Connect codes by mapErr only.
var (
	// ErrNotModerator: the caller is neither the owner nor a moderator (FORBIDDEN not_moderator).
	ErrNotModerator = errors.New("communities: not a moderator")
	// ErrModeratorTarget: the owner bans a moderator; the role must be removed first (COMMUNITY_STATE moderator).
	ErrModeratorTarget = errors.New("communities: target is a moderator")
	// ErrBadTarget: the target is not valid for the action (VALIDATION user_id).
	ErrBadTarget = errors.New("communities: invalid target")
	// ErrModeratorCap: the community is at COMMUNITY_MAX_MODERATORS (LIMIT_REACHED community_moderators).
	ErrModeratorCap = errors.New("communities: moderator limit reached")
	// ErrPostNotFound: the post is missing or was not created into this community (NOT_FOUND "post not found").
	ErrPostNotFound = errors.New("communities: post not found")
)

// ModeratePostParams is one Hide or Restore write. RemovalsMax and ModlogMax are the capped array sizes.
type ModeratePostParams struct {
	UID, ID, PostID, IdemKey, RequestHash string
	Restore                               bool
	Reason                                string
	RemovalsMax, ModlogMax                int
}

// ModeratePostResult is what Repo.ModeratePost answers. Community is the freshly written document when Outcome is Written. Reply is true when the
// target was a reply of the community's conversation, known once the post was read, so also on an F16 refusal; false on a replay.
type ModeratePostResult struct {
	Outcome   Outcome
	Community Community
	Reply     bool
}

// ownerOnly reports whether only the owner may take the action (MAKE_MODERATOR, REMOVE_MODERATOR); BAN and UNBAN are open to moderators.
func (a RoleAction) ownerOnly() bool {
	return a == RoleActionMakeModerator || a == RoleActionRemoveModerator || a == RoleActionTransferOwnership
}

// authorizeRole is the caller's right to take action a in c, decided from c alone (never from the target): ErrNotOwner when the
// action is owner-only and uid is not the owner, ErrNotModerator when uid is neither the owner nor a moderator. The caller checks that
// c exists and is not SUSPENDED first. Shared by SetMemberRole's pre-check and ModerationRepo.SetRole's transaction (the authority).
func authorizeRole(c Community, uid string, a RoleAction) error {
	actor := c.RoleOf(uid)
	switch {
	case a.ownerOnly() && actor != RoleOwner:
		return ErrNotOwner
	case actor == RoleNone:
		return ErrNotModerator
	}
	return nil
}

// SetRoleParams is one SetMemberRole write.
type SetRoleParams struct {
	UID, ID, Target, IdemKey, RequestHash string
	Action                                RoleAction
	Reason                                string
	ModlogMax, MaxModerators              int
	// MaxJoined is the target's joined cap, checked by APPROVE_REQUEST (ErrJoinedLimit).
	MaxJoined int
}

// SetRoleResult is what ModerationRepo.SetRole answers. Community is the document after the write (on a replay or no change, as read).
// TargetState is the target's member state afterwards.
type SetRoleResult struct {
	Outcome     Outcome
	Community   Community
	TargetState MemberState
}

// ModerationRepo is the storage of Moderation (FirestoreRepo in production). Each method is one transaction that reads the idempotency
// document first (a replay returns there) and writes it last.
type ModerationRepo interface {
	// ModeratePost hides or restores a post in a community, see Moderation.HideCommunityPost.
	ModeratePost(ctx context.Context, p ModeratePostParams) (ModeratePostResult, error)
	// SetRole applies a SetMemberRole action, see Moderation.SetMemberRole.
	SetRole(ctx context.Context, p SetRoleParams) (SetRoleResult, error)
}
