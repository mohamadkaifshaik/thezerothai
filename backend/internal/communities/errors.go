package communities

import (
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// ForbiddenReason is the metadata["reason"] of PERMISSION_DENIED + ERROR_REASON_FORBIDDEN (communities.proto).
// Clients show one fixed message per reason. FORBIDDEN is never an account suspension (that is ACCOUNT_RESTRICTED).
type ForbiddenReason string

const (
	// ReasonBanned: a BANNED user joins or posts.
	ReasonBanned ForbiddenReason = "banned"
	// ReasonNotMember: a non-member or BANNED user posts or replies.
	ReasonNotMember ForbiddenReason = "not_member"
	// ReasonNotModerator: a member, a banned user or an outsider hides, restores, bans, unbans, asks for the BANNED member page or
	// reads the moderation log.
	ReasonNotModerator ForbiddenReason = "not_moderator"
	// ReasonNotOwner: anyone but the owner updates the community or appoints or removes a moderator, or a moderator acts on the
	// owner or on a moderator.
	ReasonNotOwner ForbiddenReason = "not_owner"
	// ReasonNotCreator: CreateCommunity by a caller outside COMMUNITY_CREATORS while COMMUNITY_CREATION=allowlist.
	ReasonNotCreator ForbiddenReason = "not_creator"
	// ReasonAccountTooNew: CreateCommunity in open mode by an account younger than COMMUNITY_CREATE_MIN_ACCOUNT_AGE;
	// metadata["eligible_at"] is when it can (RFC 3339, UTC).
	ReasonAccountTooNew ForbiddenReason = "account_too_new"
	// ReasonPrivate: a non-member reads a PRIVATE community's feed or member list, or anyone joins one (join requests come
	// later).
	ReasonPrivate ForbiddenReason = "private_community"
)

// FeaturePrivate is metadata["feature"] of FEATURE_DISABLED when CreateCommunity asks for PRIVATE while COMMUNITY_PRIVATE is off.
const FeaturePrivate = "private_communities"

// StateReason is the metadata["reason"] of FAILED_PRECONDITION + ERROR_REASON_COMMUNITY_STATE.
type StateReason string

const (
	// StateOwner: the owner leaves (the owner cannot leave).
	StateOwner StateReason = "owner"
	// StateModerator: the owner bans a moderator (remove the role first).
	StateModerator StateReason = "moderator"
	// StateArchived: a write to an ARCHIVED community.
	StateArchived StateReason = "community_archived"
)

// Forbidden is PERMISSION_DENIED + FORBIDDEN with metadata["reason"] = reason. The message is fixed and generic: the client
// branches on the reason.
func Forbidden(reason ForbiddenReason) *apierr.Error {
	return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "you cannot do that in this community").
		WithMeta("reason", string(reason))
}

// StateConflict is FAILED_PRECONDITION + COMMUNITY_STATE with metadata["reason"] = reason.
func StateConflict(reason StateReason) *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "the community state does not allow that").
		WithMeta("reason", string(reason))
}

// Names of the fixed caps behind FAILED_PRECONDITION + LIMIT_REACHED, metadata["limit"] (communities.proto).
const (
	// LimitOwned is COMMUNITIES_MAX_OWNED (2 owned communities per creator, lifetime).
	LimitOwned = "communities_owned"
	// LimitCreatedDaily is the open-creation guard: one CreateCommunity per account per 24 h, exact (the memberships doc's
	// lastCreatedAt, read in the create transaction). The error carries Retry-After.
	LimitCreatedDaily = "communities_created_daily"
	// LimitJoined is COMMUNITIES_MAX_JOINED (50 joined communities per user).
	LimitJoined = "communities_joined"
	// LimitModerators is COMMUNITY_MAX_MODERATORS (10 per community).
	LimitModerators = "community_moderators"
	// LimitPins is MaxPins (3 pinned posts per community).
	LimitPins = "community_pins"
	// LimitPendingRequests is MaxPendingRequests (200 pending join requests per PRIVATE community).
	LimitPendingRequests = "community_pending_requests"
	// LimitJoinRequests is MaxRequestsPerUser (20 pending join requests per person).
	LimitJoinRequests = "community_join_requests"
	// LimitJoinDeclined is RequestCooldown: a request declined less than 7 days ago. The error carries Retry-After.
	LimitJoinDeclined = "community_join_declined"
)

// LimitReached is FAILED_PRECONDITION + LIMIT_REACHED with metadata["limit"] = limit (one of the Limit* names).
func LimitReached(limit string) *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "limit reached").
		WithMeta("limit", limit)
}

// PrivateCommunityError is the refusal of a PRIVATE community's posts or members to a non-member: FORBIDDEN
// private_community. GetCommunityTimeline (timeline) answers it too.
func PrivateCommunityError() *apierr.Error { return Forbidden(ReasonPrivate) }
