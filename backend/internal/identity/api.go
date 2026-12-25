// Package identity owns users/{uid}, handles/{handleLower}, exports/{exportId}. It exposes
// Service (consumed by server.go, the Connect handler) and Counters (consumed by other modules through
// this interface only —: "modules depend on each other's api.go interfaces only").
//
// Scope: CreateProfile, CheckHandleAvailability, GetMe, GetProfile, UpdateProfile, ChangeHandle, plus the account
// lifecycle: DeleteAccount, RequestAccountExport and GetAccountExport behind
// FEATURE_ACCOUNT_LIFECYCLE, served by AccountLifecycle (lifecycle*.go) with the deletion orchestrator and export
// composer that other modules join through StepEraser / ExportSection.
package identity

import (
	"context"
	"errors"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// AccountStatus mirrors identityv1.AccountStatus (kept as a plain Go type so this package has no proto
// import at the domain-model layer; server.go converts at the boundary).
type AccountStatus int

const (
	AccountStatusUnspecified AccountStatus = iota
	AccountStatusActive
	AccountStatusSuspended
	AccountStatusDeleting
)

// Profile is the identity module's domain representation of users/{uid}.
type Profile struct {
	UserID string
	// PublicID is users/{uid}.publicId (publicid.go), "" until minted. Always carried internally (cache, Directory,
	// whole-document rewrites); a response carries it only from GetMe and GetProfile to a caller with public_ids on.
	PublicID             string
	Handle               string
	HandleLower          string
	DisplayName          string
	Bio                  string
	ProfileStatus        string
	AvatarURL            string
	AvatarThumbURL       string
	IsPrivate            bool
	Verified             bool
	SubscriptionVerified bool
	Status               AccountStatus
	FollowersCount       int64
	FollowingCount       int64
	PostsCount           int64
	NotificationsSeenAt  time.Time
	HandleChangedAt      time.Time
	SnapshotVersion      int64
	CreatedAt            time.Time
	UpdatedAt            time.Time
	// Profile extras: all absent = none. Never part of the author snapshot. PinnedPostID is omitted from the
	// RPC responses while profile_extras is globally off.
	Location       string
	LocationCityID string
	Website        string
	SocialLinksEnc string
	PinnedPostID   string
	// ReadReceipts is the owner's "Read receipts" setting (F3), stored default false. Messaging reads it through the 60 s
	// profile cache. Shown only to the owner and omitted (false) while FEATURE_READ_RECEIPTS is globally off.
	ReadReceipts bool
	// GroupAddsOff: nobody can add the account to a group chat (messaging's checkAddable). Shown only to the owner.
	GroupAddsOff bool
	// DMPolicy is who may start a direct message with the account (F9); "" = DMPolicyEveryoneRequests, the stored default.
	// A plain string type so Profile stays comparable. Omitted from the RPC responses while dm_policy is globally off.
	DMPolicy DMPolicy
	// DefaultReplyPolicy is the account's default reply policy for new posts; "" = EVERYONE.
	// Omitted from RPC responses while FEATURE_TRANSPARENT_REPLIES is globally off.
	DefaultReplyPolicy DefaultReplyPolicy
	// VerificationTier is the account's verification tier (FEATURE_ACCOUNT_RISK).
	VerificationTier VerificationTier
	// HomeTabsEnc is users/{uid}.homeTabs in a comparable, immutable form (Profile must stay comparable: UpdateProfile detects a
	// no-op with ==). Read it with HomeTabs(); only HomeTabsAdapter writes it.
	HomeTabsEnc string
	// AuthBaselineEnc is users/{uid}.authBaseline in a comparable form (JSON of AuthBaseline, hashes only), "" for an
	// account created before the baseline existed. Never serialized to clients or exports; only GetMe's audit reads it.
	AuthBaselineEnc string
	// DeletionRequestedAt and DeletionJob are the account-deletion job state: zero/nil for every live
	// account, set together by DeleteAccount. Never serialized to clients or exports.
	DeletionRequestedAt time.Time
	DeletionJob         *DeletionJob
	// SessionsValidAfter is users/{uid}.sessionsValidAfter, the session cut (removal-server design 3.3): a request whose
	// ID token auth_time is older is refused with SESSION_ENDED (authn.SessionCutInterceptor, while device_sign_out is not
	// globally off). Zero = no cut. Written only by SessionCuts.EndSessionsBefore (it only moves forward) and cleared
	// only by `opsctl identity sessions clear-cut`. Carried so the 60 s cache has it and a whole-document rewrite keeps it.
	SessionsValidAfter time.Time
	// SessionsEnc is users/{uid}.sessions (sessions.go) in a comparable form; read it with Sessions(). Written only by
	// UpdateSessions, field-level; carried so the cache has it and a whole-document rewrite keeps it.
	SessionsEnc string
	// PlusUntil and PlusVerifiedAt are billing's users/{uid}.plusUntil and .plusVerifiedAt, zero = absent. Identity never
	// sets them (billing writes them field-level; the blue tick reads them through TickSource): they are carried only so
	// a whole-document rewrite keeps them. Never serialized to clients or exports.
	PlusUntil      time.Time
	PlusVerifiedAt time.Time
}

// SessionCuts is the account's session cut, for the composition root: keys' REMOTE removal writes it (as
// keys.SessionCutter) and the authn session-cut interceptor reads it (as authn.SessionCutProvider). *service implements it.
type SessionCuts interface {
	// EndSessionsBefore ends every session of uid that signed in before t: one transaction (1 read, at most 1 write)
	// that stores max(existing, t), so it is idempotent and never moves the cut back; it then drops this instance's
	// cached profile of uid (other instances serve theirs for up to the 60 s cache TTL). A missing users/{uid} is
	// success with nothing written (no session passes account status without a profile). A zero t is an error.
	EndSessionsBefore(ctx context.Context, uid string, t time.Time) error
	// SessionsValidAfter is uid's cut from the cached profile (the same 60 s cache and 10 s negative cache account status
	// uses, so it adds no read to a request): zero when there is none or uid has no profile. A failed read is an error.
	SessionsValidAfter(ctx context.Context, uid string) (time.Time, error)
}

// SessionRevokes is the H1 refresh-token revoke (security audit H1). It is deliberately NOT part of SessionCuts or
// Service: the only holder outside this package is apiserver/keys_wiring.go, which hands it to keys' REMOTE removal
// (TestSessionRevokes_OnlyKeysWiring enforces that). *service implements it.
type SessionRevokes interface {
	// RevokeSessionsAt revokes every Firebase refresh token of uid, the caller's own included, once users/{uid} carries a
	// cut at or after `cut` (read fresh; the C1 precondition in authadmin.go). Call it only after EndSessionsBefore(uid,
	// cut) succeeded. ErrNoSessionCut (no Auth call) when users/{uid} is missing or carries no cut (cleared by `opsctl
	// identity sessions clear-cut`): there is nothing to revoke for. Any other C1 refusal (a cut older than asked, a cut
	// asked more than MaxSessionRevokeCutAge ago, no uid) is ErrAuthAdminRefused; any other failure is an error to retry.
	RevokeSessionsAt(ctx context.Context, uid string, cut time.Time) error
}

// MaxSessionRevokeCutAge is how old a cut RevokeSessionsAt still revokes for. A cut is the remover's auth_time, taken at
// most the reauth window (ACCOUNT_DELETE_REAUTH_MAX_AGE, at most 10 min) before the mark is written; the mark then lives
// keys.RemovalMarkTTL (90 days), and Firestore's TTL deletes it up to about 24 h after expireAt. So a retry of a live mark
// can carry a cut up to 90 days + 10 min + 24 h old; anything older can only come from a bug. apiserver's wiring test
// checks it is at least keys.RemovalMarkTTL (identity does not import keys).
const MaxSessionRevokeCutAge = 90*24*time.Hour + 10*time.Minute + 24*time.Hour

// ErrNoSessionCut is RevokeSessionsAt's answer when there is no cut to revoke for (no users/{uid}, or its cut was
// cleared). No Auth call was made.
var ErrNoSessionCut = errors.New("identity: no session cut to revoke for")

// ReadReceiptsFlag is the wire name of FEATURE_READ_RECEIPTS (F3). It gates SETTING read_receipts=true through UpdateProfile
// (false is never gated, the undo rule), the receipt stamp of MarkConversationRead and the peer_read_at of ListMessages. While
// it is globally off Profile.read_receipts is omitted from every response.
const ReadReceiptsFlag = "read_receipts"

// DMPolicy is the "who can message me" setting. The strings are the stored values; the zero value is the default.
type DMPolicy string

const (
	// DMPolicyEveryoneRequests is today's behaviour: anyone can message, a sender the account does not follow arrives as a request.
	DMPolicyEveryoneRequests DMPolicy = ""
	// DMPolicyFollowingOnly lets only accounts the owner follows start a conversation or add to a pending request.
	DMPolicyFollowingOnly DMPolicy = "following_only"
)

// DMPolicyFlag is the wire name of FEATURE_DM_POLICY (F9). It gates SETTING FOLLOWING_ONLY through UpdateProfile; going back to
// EVERYONE_REQUESTS is never gated (the undo rule). While it is globally off Profile.dm_policy is omitted from every
// response, and messaging ignores a stored FOLLOWING_ONLY (it applies only to a recipient with the flag on).
const DMPolicyFlag = "dm_policy"

// DefaultReplyPolicy is the account-level default reply policy. The strings are the stored values; "" is EVERYONE.
type DefaultReplyPolicy string

const (
	DefaultReplyPolicyEveryone      DefaultReplyPolicy = ""
	DefaultReplyPolicyFollowing     DefaultReplyPolicy = "FOLLOWING"
	DefaultReplyPolicyMentionedOnly DefaultReplyPolicy = "MENTIONED_ONLY"
)

// Restricted reports whether p limits who can reply.
func (p DefaultReplyPolicy) Restricted() bool {
	return p == DefaultReplyPolicyFollowing || p == DefaultReplyPolicyMentionedOnly
}

// TransparentRepliesFlag is the wire name of FEATURE_TRANSPARENT_REPLIES. It gates SETTING a restrictive
// DefaultReplyPolicy via UpdateProfile (EVERYONE is never gated — the undo rule), and omits Profile.limits_replies /
// default_reply_policy while globally off.
const TransparentRepliesFlag = "transparent_replies"

// ProfileTarget is the GetProfile oneof: exactly one of UserID/Handle/PublicID is set. PublicID is served only to a
// caller with public_ids on; for anyone else the target counts as empty (VALIDATION field=target, as before the arm).
type ProfileTarget struct {
	UserID   string
	Handle   string
	PublicID string
}

// PublicIDsFlag is the wire name of FEATURE_PUBLIC_IDS. Two answers of the same flag are used:
//   - not globally off (on, or any allowlist or percent rollout): every account gets a public id, at signup (CreateProfile)
//     and lazily on its own GetMe, whether or not that account is in the cohort, so ids exist before they are shown.
//     The PublicIDs lookups answer only then.
//   - on for the caller: GetMe and GetProfile carry Profile.public_id, and GetProfile serves its public_id target.
//
// Globally off (prod today) nothing changes: no write at signup, no lazy mint, no lookup read, no field on the wire.
const PublicIDsFlag = "public_ids"

// MaxPublicIDLookups is the most distinct ids one PublicIDs call takes (a caller bug beyond it); the misses are read in
// GetAll chunks of publicIDChunk.
const MaxPublicIDLookups = 500

// PublicIDs translates between uids and public ids for the edge (the public-id interceptor, PR 4). Both directions are
// cache-first, then one GetAll per chunk of misses; never one read per row. Every method answers empty, with no read,
// while public_ids is globally off. *service implements it.
type PublicIDs interface {
	// PublicIDsForUIDs maps uid -> public id, reading users/{uid} for cache misses (which also warms the profile cache).
	// A uid whose account has no id yet (not minted: no GetMe since the flag came on and no backfill) or no document
	// (erased) is absent. Account status is not filtered: a SUSPENDED or DELETING account still has its id.
	PublicIDsForUIDs(ctx context.Context, uids []string) (map[string]string, error)
	// UIDsForPublicIDs maps public id -> uid from publicIds/{id}. Malformed ids are skipped without a read; unknown and
	// erased ids are absent. A hit says nothing about the account's status: callers must still apply the usual
	// status, block and visibility checks to the uid (GetProfile does, so NOT_FOUND stays uniform).
	UIDsForPublicIDs(ctx context.Context, publicIDs []string) (map[string]string, error)
	// UIDForPublicID is UIDsForPublicIDs for one id: ErrNotFound when it is malformed, unknown or erased.
	UIDForPublicID(ctx context.Context, publicID string) (string, error)
}

// MeResult is everything GetMe needs beyond the ID token claims (email_verified comes from the token).
type MeResult struct {
	Profile                 Profile
	UnreadNotificationCount int64
	// EnabledFeatures is the caller's server feature flags, e.g. ["graph"]. Nil when no
	// FeatureFlags provider was wired (Phase 0 default) — GetMe still answers without a read either way.
	EnabledFeatures []string
	// PendingFollowRequestCount is the number of follow requests waiting for a protected caller, capped at
	// 1,000 by the counter; 0 for every other caller and when the count failed (WARN, never an error).
	PendingFollowRequestCount int64
	// UnreadConversationCount is the caller's unread direct-message conversations, capped at 100 by
	// the counter; 0 when messaging is off for the caller, when no MessageBadge is wired and when the count failed.
	UnreadConversationCount int64
	// HomeTabs is the caller's pinned Home tabs in order whose kind's flag is on for the caller. Dangling tabs
	// (list deleted or made private) are kept: GetMe adds no read, the client learns it from GetListTimeline. From the profile
	// GetMe already read: 0 extra reads.
	HomeTabs []HomeTab
	// FeaturesNeedingUpdate is GetMeResponse.features_needing_update: ["messaging"] when the caller's app build is below
	// the ClientFloor and messaging would otherwise be on for the caller (the messaging family is then also missing from
	// EnabledFeatures); nil otherwise, and always nil without a ClientFloor.
	FeaturesNeedingUpdate []string
	// SignInMethodsNeedReview is GetMeResponse.sign_in_methods_need_review: true when the caller's token shows a Google
	// or Apple identity, or a password sign-in, that the account's authBaseline has not confirmed. Computed from the
	// token and cached profile (0 extra reads). Always false when FEATURE_SIGN_IN_METHODS is off for the caller.
	SignInMethodsNeedReview bool
}

// ClientFloor is the consumer-side seam to the app version floor (plan 6 section 3.1): BelowFloor reports whether the
// request's app build (the x-dz-client header the apiserver stamped into ctx) is older than its platform's floor.
// Implemented by pkg/platform/clientinfo.Floors; 0 reads. Not a security control: it only decides what GetMe offers.
type ClientFloor interface {
	BelowFloor(ctx context.Context) bool
}

// UpdateProfileParams carries only the fields the caller wants to change (nil = unchanged), matching the
// proto's `optional` fields.
type UpdateProfileParams struct {
	IdempotencyKey string
	DisplayName    *string
	Bio            *string
	ProfileStatus  *string
	// AvatarMediaID: "" removes the avatar; non-empty must reference a READY, caller-owned AVATAR media
	// item (WithAvatarResolver). Without a resolver, or with FEATURE_MEDIA off for the caller, a non-empty
	// value is rejected with ERROR_REASON_MEDIA_NOT_READY.
	AvatarMediaID *string
	// Setting any of the three (a non-empty value, whitespace-only included) needs FEATURE_PROFILE_EXTRAS on
	// for the caller (FEATURE_DISABLED feature=profile_extras, no read; a request that mixes a clear with a set is refused
	// whole). The exact value "" is a clear and is accepted from any authenticated caller whatever the flag, globally off
	// included. nil = unchanged.
	//
	// Location: <= 30 code points after NFC and trim, single line. Website: http(s) URL, <= 100 characters, no userinfo.
	// PinnedPostID: "" unpins; non-empty must be the caller's own visible POST, QUOTE or REPLY (WithPinChecker).
	Location          *string
	LocationCityID    *string
	Website           *string
	SocialLinks       []SocialLink
	UpdateSocialLinks bool
	PinnedPostID      *string
	IsPrivate         *bool
	// ReadReceipts (F3): nil = unchanged. true needs FEATURE_READ_RECEIPTS on for the caller (FEATURE_DISABLED
	// feature=read_receipts, before any read); false never does.
	ReadReceipts *bool
	// GroupAddsOff: nil = unchanged; never gated.
	GroupAddsOff *bool
	// DMPolicy (F9): nil = unchanged. Setting DMPolicyFollowingOnly needs FEATURE_DM_POLICY on for the caller
	// (FEATURE_DISABLED feature=dm_policy, before any read); DMPolicyEveryoneRequests never does.
	DMPolicy *DMPolicy
	// DefaultReplyPolicy: nil = unchanged. Setting a restrictive policy needs FEATURE_TRANSPARENT_REPLIES on for the
	// caller; DefaultReplyPolicyEveryone never does.
	DefaultReplyPolicy *DefaultReplyPolicy
}

// Service is the Connect handler's dependency and the only thing server.go talks to.
type Service interface {
	CreateProfile(ctx context.Context, uid, idempotencyKey, handle, displayName string) (Profile, error)
	CheckHandleAvailability(ctx context.Context, handle string) (available bool, reason string, err error)
	// SuggestHandles returns up to MaxHandleSuggestions free handles derived from handle (see suggest_handles.go).
	// It never writes Firestore. The FEATURE_HANDLE_SUGGESTIONS gate is the handler's (server.go).
	SuggestHandles(ctx context.Context, handle string) ([]string, error)
	GetMe(ctx context.Context, uid string) (MeResult, error)
	GetProfile(ctx context.Context, callerUID string, target ProfileTarget) (Profile, error)
	UpdateProfile(ctx context.Context, uid string, params UpdateProfileParams) (Profile, error)
	ChangeHandle(ctx context.Context, uid, idempotencyKey, newHandle string) (Profile, error)

	// AccountStatus backs pkg/platform/authn.AccountStatusProvider (wired in main.go): whether uid has a
	// profile yet, and its current status, read from the same 60s instance cache as GetMe/GetProfile.
	AccountStatus(ctx context.Context, uid string) (exists bool, status AccountStatus, err error)
	// AccountStatusFresh is AccountStatus without the short "no profile yet" cache: a cached profile still answers
	// (0 reads), a miss re-reads users/{uid}. Backs authn.FreshAccountStatusProvider, which the interceptor asks only for
	// GetMe after AccountStatus said "no profile" (onboarding audit P1-1).
	AccountStatusFresh(ctx context.Context, uid string) (exists bool, status AccountStatus, err error)

	// SessionCuts is part of Service so the composition root gets it at compile time, not from a type assertion that
	// could fail at Build (CR N4).
	SessionCuts
}

// Counters lets other modules atomically adjust denormalized counters on users/{uid} inside their own
// batch/transaction (unit-of-work seam). No module other than identity ever writes to
// users/{uid} directly. Unused until posts/graph exist; kept here so their first write goes through the
// seam the design specifies rather than a shortcut straight to Firestore.
type Counters interface {
	AddPostsCount(b store.Batch, uid string, delta int64)
	AddFollowersCount(b store.Batch, uid string, delta int64)
	AddFollowingCount(b store.Batch, uid string, delta int64)
	// AddCounts combines a followingCount and a followersCount delta into a single Update() call — i.e. one
	// write, not two — for the case where both counters on the *same* uid's doc change together (Block's counter decrements are "combined per doc").
	// A zero delta is simply omitted from the
	// update; if both are zero, no write is appended at all.
	AddCounts(b store.Batch, uid string, followingDelta, followersDelta int64)
}

// TxProfiles lets another module read the author's users/{uid} document INSIDE its own transaction, uncached, so a
// concurrent status change (an opsctl suspension, a DeleteAccount) conflicts with the transaction instead of being
// missed (security review L-7). It is the read-side companion of Counters: no module other
// than identity ever reads or writes users/{uid} directly. Unlike Directory.GetProfiles it does NOT filter by status:
// SUSPENDED and DELETING profiles come back with their Status so the caller can decide.
type TxProfiles interface {
	// ProfileInTx reads users/{uid} through tx. ErrNotFound when the
	// document is absent. The error text never includes the uid.
	ProfileInTx(ctx context.Context, tx *firestore.Transaction, uid string) (Profile, error)
}

// Repo is the storage seam service.go depends on; repo_firestore.go is the Firestore implementation,
// unit tests use an in-memory fake (identity_test.go) that implements the same interface.
type Repo interface {
	// GetProfile reads users/{uid}. Returns ErrNotFound if absent.
	GetProfile(ctx context.Context, uid string) (Profile, error)
	// ResolveHandle reads handles/{handleLower} and returns the owning uid. Returns ErrNotFound if free (no document,
	// or a release hold that is over) and ErrHandleHeld while the handle is in its release hold (handle_hold.go).
	ResolveHandle(ctx context.Context, handleLower string) (string, error)
	// ResolveHandles batch-reads handles/{h} for every handle in handleLowers via one GetAll (<=
	// MaxResolveHandles). Free handles are absent from the result; a handle in its release hold is present with
	// HeldHandleOwner ("").
	ResolveHandles(ctx context.Context, handleLowers []string) (map[string]string, error)
	// SearchHandles runs the handleLower prefix range query (limit already clamped 1..20).
	SearchHandles(ctx context.Context, prefix string, limit int) ([]Profile, error)
	// CreateProfile runs the signup transaction: read users/{uid}+handles/{h}; on first call,
	// create users, handles, and (via graphInit) graph. A replay (users/{uid} already exists) returns the
	// existing profile and performs no writes. authorize (nil = none) runs only on the not-found path, inside the
	// transaction after the users/{uid} read (and, when minting, the publicIds/{publicID} read) and before any other read
	// or write;
	// its error aborts the transaction unchanged and nothing is written. It never runs on a replay.
	// publicID "" mints nothing and reads nothing more; otherwise publicIds/{publicID} is read first (present:
	// ErrPublicIDCollision, no Auth call), users/{uid}.publicId is set and the lookup is created (create-only) in the same
	// transaction. Any other lost create-only write is ErrCreateConflict (not a collision). Nothing is written on either.
	CreateProfile(ctx context.Context, uid, handle, handleLower, displayName, publicID string, now time.Time, authorize func(context.Context) (*AuthBaseline, error)) (profile Profile, replay bool, err error)
	// EnsurePublicID is the lazy mint (one transaction): an ACTIVE users/{uid} without publicId gets publicID and its
	// publicIds lookup; any other document is returned as read with no write. ErrNotFound when absent,
	// ErrPublicIDCollision (which wraps ErrCreateConflict) when the lookup already exists.
	EnsurePublicID(ctx context.Context, uid, publicID string, now time.Time) (Profile, error)
	// ResolvePublicIDs batch-reads publicIds/{id} via one GetAll and maps id -> uid; absent ids are absent.
	ResolvePublicIDs(ctx context.Context, publicIDs []string) (map[string]string, error)
	// UpdateProfile reads users/{uid}, applies mutate, writes the result back and returns the new Profile. When mutate
	// leaves the profile unchanged (the caller must not touch UpdatedAt then) nothing is written.
	UpdateProfile(ctx context.Context, uid string, mutate func(*Profile)) (Profile, error)
	// ChangeHandle runs the rename transaction: reads users/{uid} + handles/{new}. Every invariant — no-op (identical handle), case-only rename
	// (same lower, different case), the handle-change cooldown, and handle uniqueness — is checked here,
	// against the doc read fresh inside this same transaction (M4: never against a value the caller
	// cached earlier, which could be stale relative to a change committed on another instance):
	//   - the account is DELETING (its deletion has started): ErrAccountDeleting, nothing written, before any
	//     other check.
	//   - identical handle: writes nothing, returns the current profile unchanged.
	//   - same handleLower, different case: updates users only; handles/{} is untouched since the
	//     uniqueness key didn't change.
	//   - different handleLower, cooldown not yet elapsed: ErrHandleChangeCooldown, nothing written.
	//   - different handleLower, handles/{new} exists and is owned by a different uid, or is held for another
	//     account whose hold is still in force: ErrHandleTaken.
	//   - different handleLower, handles/{new} exists and is already owned by uid (an idempotent retry), is uid's
	//     own held handle (a reclaim), or is a hold that is over: sets handles/{new} to uid, holds handles/{old},
	//     updates users; same writes as the common case.
	//   - otherwise: creates handles/{new}, holds handles/{old} for HandleReleaseHold, updates users.
	// Returns the resulting profile and the old handleLower the caller should invalidate from its own
	// cache ("" for the no-op/case-only-rename paths, which never release a handle).
	ChangeHandle(ctx context.Context, uid, newHandle, newHandleLower string, now time.Time, cooldown time.Duration) (profile Profile, invalidateOldHandleLower string, err error)
	// UnreadNotificationCount runs a count() aggregation on users/{uid}/notifications with
	// createdAt > since. It counts rows the caller's block/mute context hides, so GetMe uses it only when no
	// NotificationBadge is wired.
	UnreadNotificationCount(ctx context.Context, uid string, since time.Time) (int64, error)
	// GetProfiles batch-reads users/{uid} for every id in uids via one GetAll (<= 50 ids). Ids
	// with no document are simply absent from the result map (not an error).
	GetProfiles(ctx context.Context, uids []string) (map[string]Profile, error)
	// EndSessionsBefore is the session-cut transaction: it reads users/{uid} and, when t is after the stored
	// sessionsValidAfter (or there is none), sets it to t with a field-level update. It returns the profile as written
	// (or as read, wrote false). ErrNotFound when the document is absent (nothing is written, never re-created).
	EndSessionsBefore(ctx context.Context, uid string, t time.Time) (profile Profile, wrote bool, err error)
	// UpdateSessions reads users/{uid} and stores the sessions change returns, when it says they changed. ErrNotFound when
	// the document is absent.
	UpdateSessions(ctx context.Context, uid string, change func(p Profile) ([]AccountSession, bool, error)) (wrote bool, err error)
}

// FeatureFlags reports which server feature flags are enabled for a caller, for
// GetMeResponse.enabled_features. It reads nothing from Firestore. Implemented by pkg/platform/flags.Registry; declared
// here (rather than identity importing that package's concrete type into its exported API) so identity's
// dependency stays interface-shaped.
type FeatureFlags interface {
	EnabledFeatures(uid string) []string
}

// BlockChecker lets GetProfile ask "did target block viewer" without identity importing graph (
// "identity declares a consumer-side interface identity.BlockChecker in its api.go... graph implements it
// ... graph never gets imported by identity" — the same pattern as GraphInitializer below). Backed by the
// viewer's own cached graph.Snapshot.BlockedBy (0 extra reads on a cache hit; the blockedBy-cap
// overflow fallback may add one read on the rare account that has been blocked by more than 10,000 users).
type BlockChecker interface {
	IsBlockedBy(ctx context.Context, viewerUID, targetUID string) (bool, error)
	// IsFollowing reports whether viewerUID follows targetUID, from the viewer's own cached graph snapshot (no read on a hit).
	// GetProfile uses it to decide, before it touches the protected set, whether a viewer is an
	// approved follower who keeps the pin.
	IsFollowing(ctx context.Context, viewerUID, targetUID string) (bool, error)
}

// Directory is the batched, cache-first profile lookup other modules use to hydrate list rows: it checks the cache first, then does one
// GetAll for misses (<= 50), reusing getProfileCached and Cache (no second cache). GetProfiles silently drops uids with no profile or a non-ACTIVE status — callers
// drop the corresponding row rather than erroring. Forget evicts uid's cached profile and unread count
// immediately after another module's own commit changed users/{uid} counters (via Counters), so a
// subsequent read on this instance reflects the write without waiting out the cache TTL (project rule: "update
// the instance cache from written data instead of re-reading").
type Directory interface {
	GetProfiles(ctx context.Context, uids []string) (map[string]Profile, error)
	// LookupProfiles is GetProfiles that also reports, in missing, the uids whose users/{uid} doc was
	// confirmed absent by a fresh read in this call. Non-ACTIVE users (SUSPENDED, DELETING)
	// appear in neither found nor missing, so a caller can never mistake them for deleted. Same read cost.
	LookupProfiles(ctx context.Context, uids []string) (found map[string]Profile, missing []string, err error)
	// ResolveHandles maps lower-case handles to their owning uids for @mention resolution: at
	// most MaxResolveHandles distinct handles, cache-first (the handle->uid cache, then the 10 s negative
	// handle cache), then one GetAll on handles/* for the rest (at most 10). Handles that are unknown, reserved or malformed are
	// absent from the map and are never looked up; the caller leaves them as plain text. It does not check account status.
	ResolveHandles(ctx context.Context, lowers []string) (map[string]string, error)
	// SearchHandles lists users whose handleLower starts with prefix (lower-cased by the service), in handleLower
	// order so an exact match comes first, raw profiles including status (SUSPENDED and DELETING included;
	// filtering is the caller's job, as with posts.Reader). limit is clamped to 1..20. It never writes, and an
	// empty prefix returns nothing without a query. Not cached here; the search module caches by prefix for 60 s.
	SearchHandles(ctx context.Context, prefix string, limit int) ([]Profile, error)
	Forget(uids ...string)
	// ForgetUnread evicts only uid's cached unread count (and pending follow request count), leaving the profile
	// cached (for a caller that just wrote a notification row: the profile is unchanged, the badge is not). An unread
	// count already at UnreadBadgeCap stays cached until its TTL: one more row cannot raise it, and re-counting a
	// capped badge is GetMe's most expensive miss (audit L1).
	ForgetUnread(uids ...string)
}

// UnreadBadgeCap is the most unseen notifications GetMe's unread_notification_count reports (the client shows "99+").
// It must equal notifications.UnreadBadgeCap (identity cannot import notifications; an apiserver test pins the two).
const UnreadBadgeCap = 100

// MaxResolveHandles is the most distinct handles one ResolveHandles call takes (one post carries at most 10
// mentions).
const MaxResolveHandles = 10

// GraphInitializer is the minimal seam identity depends on to create the caller's empty social-graph
// doc inside the same CreateProfile transaction ("create users, handles, graph"). The full
// GraphService (follow/unfollow/block/mute) is a separate module and out of scope for this bootstrap;
// this interface only ever appends one Create() to the batch it's given.
type GraphInitializer interface {
	InitGraph(b store.Batch, uid string, now time.Time)
}

// AvatarRef is a published avatar: the full image and the 96 px thumbnail (Profile.AvatarURL and
// AvatarThumbURL).
type AvatarRef struct {
	URL      string
	ThumbURL string
}

// ErrAvatarNotReady is returned by an AvatarResolver for a media id that is missing, not the caller's, not an
// AVATAR, not READY, or when FEATURE_MEDIA is off for the caller (one answer, no oracle).
var ErrAvatarNotReady = errors.New("identity: avatar media not ready")

// AvatarResolver is the consumer-side seam to the media module; apiserver adapts media.Library and
// the FEATURE_MEDIA check.
type AvatarResolver interface {
	ResolveAvatar(ctx context.Context, uid, mediaID string) (AvatarRef, error)
}

// ProfileExtrasFlag is the wire name of FEATURE_PROFILE_EXTRAS: it gates SETTING the location, website and pinned
// post through UpdateProfile; a clear (the exact value "") is never gated (Amendment 1 A2). Rendering of data already stored stays ungated, except the pin and the
// website, which are omitted while the flag is globally off (D3, Amendment 1 A1).
const ProfileExtrasFlag = "profile_extras"

// ExtrasFlags is the consumer-side flag seam of the profile extras (*flags.Registry satisfies it). It reads nothing from Firestore.
// Enabled is the per-caller answer that gates the writes; GloballyOff is the kill switch: only mode off, never a
// rollout, so an allowlisted user's pin and website keep showing to everyone while the flag ramps. A nil ExtrasFlags
// means off for every caller (fail closed) and globally off.
type ExtrasFlags interface {
	Enabled(uid, name string) bool
	GloballyOff(name string) bool
}

// PinChecker is the consumer-side seam to the posts module (the BlockChecker pattern, so identity never imports posts).
// CanPin reports whether postID is uid's own POST, QUOTE or REPLY that is still visible (not a
// REPOST, not deleted or taken down, not owned by anyone else). Every "no" is the same (false, nil): the caller
// answers one VALIDATION field=pinned_post_id for every cause, so the call is no existence oracle. A non-nil error is
// an infrastructure failure, not a verdict. Read cache-first. A nil checker (the
// WithPinChecker default) turns every non-empty pinned_post_id into that same VALIDATION answer.
type PinChecker interface {
	CanPin(ctx context.Context, uid, postID string) (bool, error)
}

// Pins is the identity step of the post_delete job. ClearIfPinned runs one transaction: it reads
// users/{uid} fresh and only when pinnedPostId == postID updates it to "" (field-level, so a purged
// users doc is never recreated; NotFound is "not pinned"). It never touches a newer pin. cleared reports whether it
// wrote. A takedown does not call it: a restore brings the pin back. *FirestoreRepo implements it.
type Pins interface {
	ClearIfPinned(ctx context.Context, uid, postID string) (cleared bool, err error)
}

// ProtectedSet is one instance's copy of privacy/protectedAuthors: the uids whose accounts are protected.
// It is an immutable snapshot, so Has and CanSee are map lookups with no I/O.
type ProtectedSet interface {
	// Has reports whether uid is a protected account.
	Has(uid string) bool
	// CanSee is the one expression of the D3 predicate: viewer == author || !Has(author) || following.
	// following is the viewer's follow state toward author, decided by the caller from the viewer's own cached graph
	// snapshot before it asks for the set. posts.Audience.CanSee delegates here, so the rule exists in one place;
	// GetProfile (the pin, D4) is the only other caller.
	CanSee(viewerUID, authorUID string, following bool) bool
}

// ProtectedAuthors is the loader of the protected set, declared here so every consumer depends on this
// interface only (the Stage 2 sharded set or Memorystore changes no caller). The implementation is lazy, singleflight,
// at most one load per instance per CACHE_TTL, never on a caller's behalf.
type ProtectedAuthors interface {
	// Current returns the instance's copy of the set. A missing doc is an empty set. When a refresh fails it keeps the
	// last good copy for at most PROTECTED_SET_MAX_STALE; past that, or when the instance never loaded a set, it returns
	// an error and the caller answers UNAVAILABLE. An unknown set is never read as "everyone public".
	Current(ctx context.Context) (ProtectedSet, error)
}

// ProtectedAuthorsCached is the optional second face of a ProtectedAuthors loader (L-4): the copy the instance
// already holds, with no refresh, no log and no read. posts.Audience.ProtectedAuthor type-asserts it for the viewer's
// own and followed authors; a loader without it (a test fake) is asked through Current as before. Staleness: CACHE_TTL.
type ProtectedAuthorsCached interface {
	Cached() (ProtectedSet, bool)
}

// PrivacyListener is told by identity, after the commit, that an account stopped being protected.
// graph owns the privacy_public job that accepts the pending requests; apiserver adapts this to its publish (the
// MediaRetirer split). A nil listener publishes nothing (apiserver wires graph.PrivacyListener since then). identity calls it
// with a detached, short-deadline context; an error is ERROR privacy_public_enqueue_failed and never fails the toggle.
type PrivacyListener interface {
	BecamePublic(ctx context.Context, uid string, at time.Time) error
}

// FollowRequestCounter is the consumer-side seam GetMe uses for pending_follow_request_count (the
// BlockChecker pattern: identity cannot query graph's collection). graph implements it with a count() on
// followRequests where followeeId == uid. identity caches the answer 30 s per uid.
type FollowRequestCounter interface {
	PendingFollowRequests(ctx context.Context, uid string) (int64, error)
}

// MessagingFlag is the wire name of FEATURE_MESSAGING in GetMe.enabled_features. identity cannot import
// messaging, so GetMe reads the per-caller answer from the enabled_features list it already computed (no read).
const MessagingFlag = "messaging"

// MessageBadge is the consumer-side seam to the messaging module for GetMe.unread_conversation_count (
// the BlockChecker / PinChecker pattern, so identity never imports messaging). messaging implements it with a
// count() of users/{uid}/dmInbox where unreadCount > 0, Limit 100. Requests do not count. identity
// caches the answer 30 s per uid and calls it only for a caller with messaging on. A nil MessageBadge
// (WithMessageBadge not called) leaves the count 0.
type MessageBadge interface {
	UnreadConversations(ctx context.Context, uid string) (int64, error)
}

// NotificationBadge is the consumer-side seam to the notifications module for GetMe.unread_notification_count (the
// MessageBadge pattern: notifications imports identity, so identity never imports notifications).
// notifications.UnreadBadge implements it: the rows newer than since that ListNotifications would show (rows whose
// displayed actor the caller blocks or mutes, or who blocks the caller, are not counted), capped at 100. identity
// caches the answer 30 s per uid. An error is WARN unread_notifications_failed and answers 0, never cached. Without it (WithNotificationBadge not called)
// GetMe falls back to Repo.UnreadNotificationCount, the raw count() that also counts hidden rows; apiserver always wires it.
type NotificationBadge interface {
	UnreadNotifications(ctx context.Context, uid string, since time.Time) (int64, error)
}
