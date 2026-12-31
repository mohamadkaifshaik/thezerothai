package identity

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"
	"golang.org/x/sync/singleflight"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	geo "github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/handle"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/publicid"
)

const (
	// profileReadTimeout bounds a shared users/{uid} read, which outlives the call that started it.
	profileReadTimeout = 5 * time.Second
	// profileReadOp names a panic of that read in Error Reporting.
	profileReadOp = "identity/profile_read"
)

// service is the default Service implementation: business rules + validation over a Repo, backed by an
// instance Cache. It holds no Firestore-specific knowledge (that's repo_firestore.go).
type service struct {
	repo  Repo
	cache *Cache
	// profileFlight shares one users/{uid} read among concurrent cache misses for the same uid (audit P5): a client's
	// parallel startup RPCs on a cold instance each missed the cache and each read the document.
	profileFlight        singleflight.Group
	handleChangeCooldown time.Duration
	now                  func() time.Time
	blockChecker         BlockChecker
	features             FeatureFlags
	// clientFloor is the app version floor GetMe applies to enabled_features (client_floor.go); nil = none.
	clientFloor ClientFloor
	avatars     AvatarResolver
	// pins and extras are the profile-extras seams. Both nil by default: no checker means a non-empty pinned_post_id is
	// VALIDATION, and no flags means profile_extras is off for every caller and globally off.
	pins   PinChecker
	extras ExtrasFlags
	// signup is the M2 Auth-user check at the CreateProfile boundary; nil (tests) skips it. apiserver.Build always
	// wires it, so production never runs without it.
	signup *authAdmin
	// sessionAuth is the H1 refresh-token revoke on a session cut (RevokeSessionsAt), the same authAdmin as signup (one
	// narrow client, C2). Nil (tests) makes RevokeSessionsAt an error, never a silent success.
	sessionAuth *authAdmin
	// authValidityOnce/authValidityCache: the per-instance Auth part of TokenValidity (token_validity.go).
	authValidityOnce  sync.Once
	authValidityCache *cache.LRU[string, cachedAuthValidity]
	// snap is the profile-snapshot-refresh trigger (profile_snapshot.go); nil = never publishes.
	snap *profileSnapshots
	// retire hands a replaced or removed avatar to the media module after the commit (media_retire.go
	// A4); nil = never, the pre-A4 behaviour.
	retire *mediaRetire
	// privacy is the is_private toggle (privacy.go); nil = the behaviour (protect refused as coming soon).
	privacy *privacyDeps
	// listener is told after a committed unprotect (WithPrivacyListener); nil publishes nothing.
	listener *privacyListener
	// protected is the set loader GetProfile asks (AQ6) before it returns the pin of a protected account to a
	// viewer who is neither the account nor a follower; nil = the pin is not filtered (tests, behaviour).
	protected ProtectedAuthors
	// requests counts a protected caller's pending follow requests for GetMe; nil = always 0.
	requests FollowRequestCounter
	// badge counts a messaging caller's unread conversations for GetMe; nil = always 0.
	badge    MessageBadge
	badgeLog *slog.Logger
	// notifBadge counts the caller's visible unseen notifications for GetMe; nil = the raw Repo.UnreadNotificationCount.
	notifBadge    NotificationBadge
	notifBadgeLog *slog.Logger
	// pinLog and reqLog receive the WARN lines; nil means slog.Default.
	pinLog, reqLog *slog.Logger
	// authAudit turns on the GetMe sign-in identity audit (auth_baseline.go); false = the comparison never runs.
	authAudit    bool
	authAuditLog *slog.Logger
	// newPublicID draws a public id; nil means NewPublicID (crypto/rand). Tests replace it to force collisions.
	newPublicID func() (string, error)
	// signInMethodsStore persists ConfirmSignInMethods and RemoveSignInMethod transactions (idempotency + quota +
	// users/{uid}.authBaseline / sessionsValidAfter); nil disables mutations (UNAVAILABLE).
	signInMethodsStore         SignInMethodsStore
	signInMethodRemovalsPerDay int64
	// push drops the push registrations of the sessions that are ended (sessions.go); nil = none.
	push PushDropper
}

// Option configures optional identity.New dependencies that didn't exist in the Phase 0 bootstrap
// A variadic option keeps every existing New(repo, cache, cooldown) call site compiling
// unchanged rather than forcing a positional-argument churn across every test file.
type Option func(*service)

// WithBlockChecker wires the graph module's block check into GetProfile. Nil (the default)
// disables the check, matching the Phase 0 bootstrap's behavior.
func WithBlockChecker(bc BlockChecker) Option {
	return func(s *service) { s.blockChecker = bc }
}

// WithProtectedAuthors wires the protected set into GetProfile's pin rule. Nil keeps the pin unfiltered. log receives the WARN pin_omitted line; nil means slog.Default.
func WithProtectedAuthors(p ProtectedAuthors, log *slog.Logger) Option {
	return func(s *service) { s.protected, s.pinLog = p, log }
}

// WithFollowRequestCounter wires GetMe's pending_follow_request_count. Nil leaves it 0. log receives the WARN for a failed count; nil means slog.Default.
func WithFollowRequestCounter(c FollowRequestCounter, log *slog.Logger) Option {
	return func(s *service) { s.requests, s.reqLog = c, log }
}

// WithMessageBadge wires GetMe's unread_conversation_count. Nil leaves it 0. log receives the WARN for
// a failed count; nil means slog.Default().
func WithMessageBadge(b MessageBadge, log *slog.Logger) Option {
	return func(s *service) { s.badge, s.badgeLog = b, log }
}

// WithNotificationBadge wires GetMe's unread_notification_count to the notifications module's filtered count. Nil
// keeps the raw Repo.UnreadNotificationCount, which also counts rows the caller's block/mute context hides. log
// receives the WARN for a failed count; nil means slog.Default().
func WithNotificationBadge(b NotificationBadge, log *slog.Logger) Option {
	return func(s *service) { s.notifBadge, s.notifBadgeLog = b, log }
}

// WithAvatarResolver wires UpdateProfile.avatar_media_id. Nil keeps non-empty values rejected.
func WithAvatarResolver(r AvatarResolver) Option {
	return func(s *service) { s.avatars = r }
}

// WithPinChecker wires UpdateProfile.pinned_post_id. Nil keeps non-empty values rejected with VALIDATION.
func WithPinChecker(c PinChecker) Option {
	return func(s *service) { s.pins = c }
}

// WithExtrasFlags wires the profile_extras flag: the per-caller gate on setting the new fields and the
// global-off check that omits the pin from responses. Nil means off for everyone.
func WithExtrasFlags(f ExtrasFlags) Option {
	return func(s *service) { s.extras = f }
}

// WithFeatureFlags wires GetMe.enabled_features. Nil (the default) reports no flags.
func WithFeatureFlags(ff FeatureFlags) Option {
	return func(s *service) { s.features = ff }
}

// WithSignupAuth wires the M2 check : before a first profile is created the caller's
// own Firebase Auth user must exist and be enabled, because an ID token can outlive its deleted or disabled user.
// auth is the same narrow client the account lifecycle holds (C2); log receives the C3 audit line. The same wrapper
// also serves RevokeSessionsAt (H1), so apiserver hands the Auth client to identity in exactly two places.
func WithSignupAuth(auth AuthClient, log *slog.Logger) Option {
	return func(s *service) {
		if auth != nil {
			s.signup = newAuthAdmin(auth, log)
			s.sessionAuth = s.signup
		}
	}
}

// service implements both Service (the Connect handler's dependency) and Directory (batch profile lookups for
// graph, posts, media and moderation); apiserver binds the latter from the same value, and this is the compile-time
// proof that the binding cannot fail at startup.
var _ Directory = (*service)(nil)

// New builds the identity Service.
func New(repo Repo, c *Cache, handleChangeCooldown time.Duration, opts ...Option) Service {
	s := &service{repo: repo, cache: c, handleChangeCooldown: handleChangeCooldown, now: time.Now}
	for _, opt := range opts {
		opt(s)
	}
	return s
}

// ProfileNotFoundError is the one NOT_FOUND "profile not found" answer for a missing user, exposed so other
// modules (posts' GetUserTimeline) return the same bytes as GetProfile instead of copying the string.
func ProfileNotFoundError() error { return notFoundErr() }

func notFoundErr() error {
	return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "profile not found")
}

// getProfileCached is the read-through cache every RPC uses: a cache hit (60s TTL) and a
// negative-cache hit (M1: ~10s "no profile yet" cache) read nothing; the latter matters because this is
// exactly what authn.AccountStatusInterceptor calls (via AccountStatus below) for every request from a
// caller who never completes sign-up, so without it such a caller could burn one Firestore read per
// request indefinitely.
func (s *service) getProfileCached(ctx context.Context, uid string) (Profile, error) {
	return s.loadProfile(ctx, uid, true)
}

// loadProfile is getProfileCached with a switch for the negative cache. GetMe passes useNegative=false: it is
// the call a client makes right after CreateProfile, which may have committed through another instance whose
// write this instance's cache never saw, so a cached "no profile yet" must not answer it. GetMe runs once per
// session start/refresh, so one extra read for a profile-less caller is cheap; the per-request interceptor path
// keeps the short negative cache. A miss still refreshes the negative entry for that path.
func (s *service) loadProfile(ctx context.Context, uid string, useNegative bool) (Profile, error) {
	if p, ok := s.cache.GetProfile(uid); ok {
		return p, nil
	}
	if useNegative && s.cache.GetNotFound(uid) {
		return Profile{}, notFoundErr()
	}
	p, err := s.readProfile(ctx, uid, useNegative)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			s.cache.SetNotFound(uid)
			return Profile{}, notFoundErr()
		}
		return Profile{}, logger.RedactErr(fmt.Errorf("identity: get profile: %w", err), uid)
	}
	s.cache.SetProfile(p)
	return p, nil
}

// readProfile reads users/{uid}. On the per-request path (shared) concurrent misses for one uid share a single read. GetMe
// (not shared) always reads for itself: a read that started before another instance's CreateProfile committed must not
// answer it. The shared read runs detached, for at most profileReadTimeout: a caller that hangs up or runs out of time
// leaves on its own, and the others still get their answer.
func (s *service) readProfile(ctx context.Context, uid string, shared bool) (Profile, error) {
	if !shared {
		return s.repo.GetProfile(ctx, uid)
	}
	read := s.profileFlight.DoChan(uid, func() (any, error) {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), profileReadTimeout)
		defer cancel()
		var p Profile
		// DoChan re-raises a panic on a goroutine of its own, beyond every recover: make it the read's error.
		err := mw.RecoverGo(rctx, s.auditLog(), profileReadOp, func() (err error) {
			p, err = s.repo.GetProfile(rctx, uid)
			return err
		})()
		return p, err
	})
	select {
	case <-ctx.Done():
		return Profile{}, ctx.Err()
	case r := <-read:
		p, _ := r.Val.(Profile)
		return p, r.Err
	}
}

// CreateProfile: see repo_firestore.go for the transaction. Idempotent by uid: a
// replay (profile already exists) is a pure read, no writes and no Auth call. Auth (M2): exactly
// one users.get of the token's own uid, only when users/{uid} does not exist, before any create; a deleted or
// disabled Auth user is PERMISSION_DENIED, an Auth outage UNAVAILABLE (fail closed), nothing written either way.
// No extra Firestore operation.
//
// Request log (onboarding audit, Phase D): account_op "create_profile" and outcome one of created, replay,
// rejected:validation, rejected:handle_taken, rejected:refused, unavailable or error. No handle, name or uid is logged.
func (s *service) CreateProfile(ctx context.Context, uid, idempotencyKey, handle, displayName string) (Profile, error) {
	logger.SetRequestField(ctx, "account_op", "create_profile")
	outcome := func(o string) { logger.SetRequestField(ctx, "outcome", o) }
	// Backstop that keeps the uid and public id spaces disjoint, whatever FEATURE_PUBLIC_IDS says: the edge
	// (pkg/platform/publicid) passes an unknown public id and the tombstone to handlers as if they were unknown uids,
	// which is only safe while no account can have such a uid. A Firebase uid (28 mixed-case characters) never does;
	// this refuses one that would, before any read, write or Auth call, with the terminal signup refusal (not a
	// sign-in-again answer the app would loop on).
	if ValidPublicID(uid) || uid == publicid.Tombstone {
		outcome("rejected:refused")
		return Profile{}, apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "this account cannot be used to sign up")
	}
	if idempotencyKeyIssue(idempotencyKey) {
		outcome("rejected:validation")
		return Profile{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if reason := handleFormatIssue(handle); reason != "" {
		outcome("rejected:validation")
		return Profile{}, apierr.Validation("handle", "handle must be 3-15 characters: letters, numbers, underscore, and not reserved").WithMeta("reason", reason)
	}
	if displayNameIssue(displayName) {
		outcome("rejected:validation")
		return Profile{}, apierr.Validation("display_name", "display name must be 1-50 characters and contain a visible character")
	}

	handleLower := strings.ToLower(handle)
	var authorize func(context.Context) (*AuthBaseline, error)
	if s.signup != nil {
		authorize = func(ctx context.Context) (*AuthBaseline, error) {
			return s.signup.checkSignup(ctx, newSignupTarget(uid))
		}
	}
	// While public_ids is not globally off the same transaction also creates the public id (publicIds/{id}, 1 write).
	profile, replay, err := s.createProfileMinting(ctx, uid, handle, handleLower, normalizeDisplayName(displayName), authorize)
	if err != nil {
		switch {
		case errors.Is(err, errSignupRefused), errors.Is(err, ErrAuthAdminRefused):
			outcome("rejected:refused")
			return Profile{}, apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "this account cannot be used to sign up")
		case errors.Is(err, errSignupUnavailable):
			outcome("unavailable")
			return Profile{}, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-up is temporarily unavailable, please retry").WithCause(err)
		}
		if errors.Is(err, ErrHandleTaken) {
			outcome("rejected:handle_taken")
			s.cache.InvalidateHandleFree(handleLower)
			return Profile{}, apierr.New(connect.CodeAlreadyExists, commonv1.ErrorReason_ERROR_REASON_HANDLE_TAKEN, "handle is taken")
		}
		outcome("error")
		return Profile{}, logger.RedactErr(fmt.Errorf("identity: create profile: %w", err), uid)
	}
	// A replay is the app retrying after it lost the first answer; how often that happens is worth seeing.
	if replay {
		outcome("replay")
	} else {
		outcome("created")
	}
	s.cache.SetProfile(profile)
	return s.present(profile), nil
}

// CheckHandleAvailability reads once and never writes (a cache hit on the handle map or the 10 s negative handle
// cache reads nothing). A stale "available" is only a hint; CreateProfile/ChangeHandle stay transactional.
//
// Request log (onboarding audit, Phase D): handle_op "check", outcome one of available, taken, held, held_own, invalid:<reason>
// or error, and handle_check_cached true when no read was made. The handle itself is not logged.
func (s *service) CheckHandleAvailability(ctx context.Context, handle string) (bool, string, error) {
	logger.SetRequestField(ctx, "handle_op", "check")
	outcome := func(o string) { logger.SetRequestField(ctx, "outcome", o) }
	if reason := handleFormatIssue(handle); reason != "" {
		outcome("invalid:" + reason)
		return false, reason, nil
	}
	lower := strings.ToLower(handle)
	if _, ok := s.cache.GetHandleUID(lower); ok {
		logger.SetRequestField(ctx, "handle_check_cached", true)
		outcome("taken")
		return false, "", nil
	}
	if s.cache.GetHandleFree(lower) {
		logger.SetRequestField(ctx, "handle_check_cached", true)
		outcome("available")
		return true, "", nil
	}
	_, err := s.repo.ResolveHandle(ctx, lower)
	switch {
	case err == nil:
		outcome("taken")
		return false, "", nil
	case heldForCaller(ctx, err):
		// Available to this caller only, so it is not cached as free.
		outcome("held_own")
		return true, "", nil
	case errors.Is(err, ErrHandleHeld):
		// A handle in its release hold is not available to anyone else (handle_hold.go).
		outcome("held")
		return false, "", nil
	case errors.Is(err, ErrNotFound):
		outcome("available")
		s.cache.SetHandleFree(lower)
		return true, "", nil
	default:
		outcome("error")
		return false, "", fmt.Errorf("identity: check handle availability %q: %w", handle, err)
	}
}

// GetMe returns the caller's profile plus the unread notification count: on a 30 s cache miss, the NotificationBadge's
// count of the unseen rows the caller would see (see notifications.UnreadBadge for its reads), else the raw count(). A
// failed count is WARN unread_notifications_failed with the badge at 0, not cached (security audit M1).
// enabled_features comes from the FeatureFlags provider, with no extra read.
// pending_follow_request_count is one count() on followRequests, only for a caller whose isPrivate is true and whose
// 30 s cached count is gone; every other caller (a public caller never reaches the counter) and every hit reads
// nothing. A failed count is WARN pending_count_failed with the badge at 0.
// unread_conversation_count is a count on users/{uid}/dmInbox (Limit 100) on a cache miss for a caller with
// messaging on; every other caller and every hit (30 s) reads nothing. A failed count is WARN
// unread_conversations_failed with the badge at 0.
func (s *service) GetMe(ctx context.Context, uid string) (MeResult, error) {
	profile, err := s.loadProfile(ctx, uid, false)
	if err != nil {
		return MeResult{}, err
	}
	// Lazy public id mint (public_ids not globally off, ACTIVE, no id yet): one transaction, else nothing.
	profile = s.ensurePublicID(ctx, profile)
	// Warn-only: no result, no error, no read; it cannot change what GetMe answers.
	s.auditAuthIdentity(ctx, profile)
	var enabled []string
	if s.features != nil {
		enabled = s.features.EnabledFeatures(uid)
	}
	// The app version floor (plan 6 section 3.1): a build below it loses the messaging family here, before the badge reads.
	enabled, needingUpdate := s.applyClientFloor(ctx, enabled)
	res := MeResult{Profile: s.present(profile), EnabledFeatures: enabled,
		FeaturesNeedingUpdate:   needingUpdate,
		SignInMethodsNeedReview: signInMethodsNeedReview(ctx, profile, enabled),
	}
	s.showPublicID(&res.Profile, profile, uid)
	res.HomeTabs = visibleHomeTabs(profile.HomeTabs(), enabled)
	// Independent of each other, and none can fail the call: side by side, as the app waits for GetMe when it starts.
	s.together(ctx,
		func() { s.noteSession(ctx, profile) },
		func() { res.PendingFollowRequestCount = s.pendingRequests(ctx, profile) },
		func() { res.UnreadConversationCount = s.unreadConversations(ctx, uid, enabled) },
		func() { res.UnreadNotificationCount = s.unreadNotificationCount(ctx, uid, profile.NotificationsSeenAt) },
	)
	return res, nil
}

// together runs fns side by side and waits for all of them. One that panics is reported and leaves its result as it was.
func (s *service) together(ctx context.Context, fns ...func()) {
	var g errgroup.Group
	for _, fn := range fns {
		g.Go(mw.RecoverGo(ctx, s.auditLog(), "identity/get_me", func() error { fn(); return nil }))
	}
	_ = g.Wait() // a panic's error is already reported
}

// unreadNotificationCount is the notifications badge, cached for 30 s.
func (s *service) unreadNotificationCount(ctx context.Context, uid string, since time.Time) int64 {
	if n, ok := s.cache.GetUnreadCount(uid); ok {
		return n
	}
	n, err := s.unreadNotifications(ctx, uid, since)
	if err != nil {
		// M1: the badge must not fail the bootstrap call. 0, never the raw count (it counts hidden rows), never cached.
		orDefault(s.notifBadgeLog).WarnContext(ctx, "unread_notifications_failed", append([]any{"uid_hash", logger.HashUID(uid), "error", logger.CauseChain(logger.RedactErr(err, uid))}, logger.TraceAttrs(ctx)...)...)
		return 0
	}
	s.cache.SetUnreadCount(uid, n)
	return n
}

// unreadNotifications is the GetMe notifications badge before caching: the NotificationBadge when wired (the rows the
// caller would see), else the raw count.
func (s *service) unreadNotifications(ctx context.Context, uid string, since time.Time) (int64, error) {
	if s.notifBadge != nil {
		n, err := s.notifBadge.UnreadNotifications(ctx, uid, since)
		if err != nil {
			return 0, fmt.Errorf("notification badge: %w", err)
		}
		return n, nil
	}
	n, err := s.repo.UnreadNotificationCount(ctx, uid, since)
	if err != nil {
		return 0, fmt.Errorf("unread notification count: %w", err)
	}
	return n, nil
}

// unreadConversations is the GetMe messages badge: the caller's unread conversations when messaging is on for the caller
// (enabled holds "messaging"), else 0 with no read. Cached 30 s per uid (staleness bound: 30 s, shorter when this
// instance sees a send to or a mark-read by the user, which evict it through MessageBadgeCache). An error is logged and
// answers 0; it is never cached, so the next GetMe retries.
func (s *service) unreadConversations(ctx context.Context, uid string, enabled []string) int64 {
	if s.badge == nil || !slices.Contains(enabled, MessagingFlag) {
		return 0
	}
	if n, ok := s.cache.GetConversationBadge(uid); ok {
		logger.SetRequestField(ctx, "unread_conversations_cache_hit", true)
		return n
	}
	logger.SetRequestField(ctx, "unread_conversations_cache_hit", false)
	n, err := s.badge.UnreadConversations(ctx, uid)
	if err != nil {
		orDefault(s.badgeLog).WarnContext(ctx, "unread_conversations_failed", append([]any{"uid_hash", logger.HashUID(uid), "error", logger.CauseChain(logger.RedactErr(err, uid))}, logger.TraceAttrs(ctx)...)...)
		return 0
	}
	s.cache.SetConversationBadge(uid, n)
	return n
}

// MessageBadgeCache implements messaging.BadgeCache on identity's side: Forget evicts only the cached
// unread_conversation_count of these users on this instance, leaving the profile and the notification count cached.
// apiserver passes it as messaging.Deps.Badge.
type MessageBadgeCache struct{ c *Cache }

// NewMessageBadgeCache binds the eviction to identity's cache.
func NewMessageBadgeCache(c *Cache) *MessageBadgeCache { return &MessageBadgeCache{c: c} }

// Forget evicts the cached unread conversation count of each uid (a send evicts sender and recipient, a mark-read the caller).
func (m *MessageBadgeCache) Forget(uids ...string) {
	for _, uid := range uids {
		m.c.InvalidateConversationBadge(uid)
	}
}

// pendingRequests is the GetMe badge: the caller's pending follow requests when the caller is protected, else 0 with no
// read. Cached 30 s per uid (staleness bound: 30 s, shorter when this instance sees a follow_request notification or an
// accept, which evict it). An error is logged and answers 0; it is never cached, so the next GetMe retries.
func (s *service) pendingRequests(ctx context.Context, p Profile) int64 {
	if s.requests == nil || !p.IsPrivate {
		return 0
	}
	if n, ok := s.cache.GetPendingCount(p.UserID); ok {
		logger.SetRequestField(ctx, "follow_requests_count_cache_hit", true)
		return n
	}
	logger.SetRequestField(ctx, "follow_requests_count_cache_hit", false)
	n, err := s.requests.PendingFollowRequests(ctx, p.UserID)
	if err != nil {
		orDefault(s.reqLog).WarnContext(ctx, "pending_count_failed", append([]any{"uid_hash", logger.HashUID(p.UserID), "error", logger.CauseChain(logger.RedactErr(err, p.UserID))}, logger.TraceAttrs(ctx)...)...)
		return 0
	}
	s.cache.SetPendingCount(p.UserID, n)
	return n
}

// GetProfile resolves the handle and loads the profile (both cacheable), and consults BlockChecker when it is
// wired. If the
// target blocked the caller, returns the byte-identical NOT_FOUND used for a missing profile ("no existence leak")
// — the caller can still view a target they themselves blocked, so they can unblock.
//
// The public_id arm (a caller with public_ids on; for anyone else the target counts as empty) resolves the id to its
// uid (cache-first, then publicIds/{id}) and then runs exactly the shared path below, so an unknown, erased, blocked-by
// or non-ACTIVE target answers the same NOT_FOUND bytes as by handle. The response carries Profile.public_id only for a
// caller with public_ids on.
func (s *service) GetProfile(ctx context.Context, callerUID string, target ProfileTarget) (Profile, error) {
	uid := target.UserID
	byPublicID := uid == "" && target.Handle == "" && target.PublicID != "" && s.publicIDsShown(callerUID)
	if byPublicID {
		if !ValidPublicID(target.PublicID) {
			return Profile{}, apierr.Validation("public_id", "public_id must be a valid public id")
		}
		resolved, err := s.UIDForPublicID(ctx, target.PublicID)
		switch {
		case errors.Is(err, ErrNotFound):
			return Profile{}, notFoundErr()
		case err != nil:
			return Profile{}, logger.RedactErr(fmt.Errorf("identity: resolve public id: %w", err), callerUID, target.PublicID)
		case userIDIssue(resolved):
			// A corrupt lookup (empty or malformed uid) is the unknown-id NOT_FOUND, never VALIDATION or INTERNAL.
			return Profile{}, notFoundErr()
		}
		uid = resolved
	}
	if uid == "" {
		if target.Handle == "" {
			return Profile{}, apierr.Validation("target", "user_id or handle is required")
		}
		// L3: only a well-formed handle can exist; anything else (reserved doc-id shape, over-long) would
		// otherwise reach Firestore as an invalid document id and surface as INTERNAL.
		if !handle.ValidRun(target.Handle) || reservedDocID(target.Handle) {
			return Profile{}, apierr.Validation("handle", "handle must be 3-15 characters: letters, numbers, underscore")
		}
	} else if !byPublicID && userIDIssue(uid) {
		return Profile{}, apierr.Validation("user_id", "user_id must be 1-128 characters of [A-Za-z0-9_-]")
	}
	if uid == "" {
		lower := strings.ToLower(target.Handle)
		if cached, ok := s.cache.GetHandleUID(lower); ok {
			uid = cached
		} else if s.cache.GetHandleFree(lower) {
			return Profile{}, notFoundErr() // negative handle cache: no read
		} else {
			resolved, err := s.repo.ResolveHandle(ctx, lower)
			if err != nil {
				if errors.Is(err, ErrNotFound) {
					s.cache.SetHandleFree(lower)
					return Profile{}, notFoundErr()
				}
				if errors.Is(err, ErrHandleHeld) {
					// A released handle names nobody during its hold: the same NOT_FOUND, never cached as free.
					return Profile{}, notFoundErr()
				}
				return Profile{}, fmt.Errorf("identity: resolve handle %q: %w", target.Handle, err)
			}
			uid = resolved
		}
	}
	profile, err := s.getProfileCached(ctx, uid)
	if err != nil {
		return Profile{}, err
	}
	// Defensive: a lookup that names an account carrying a different id (corrupt data) is the same NOT_FOUND. A
	// profile cached before its lazy mint has no id yet and is not contradicted.
	if byPublicID && profile.PublicID != "" && profile.PublicID != target.PublicID {
		return Profile{}, notFoundErr()
	}
	// M3 (security review): a SUSPENDED or DELETING profile is invisible to everyone but its
	// owner, with the byte-identical NOT_FOUND a missing user gets, by id and by handle alike. 0 extra reads.
	// This is also what keeps "handle taken + NOT_FOUND" ambiguous between blocked-by, suspended and deleting.
	if profile.Status != AccountStatusActive && callerUID != uid {
		return Profile{}, notFoundErr()
	}
	if s.blockChecker != nil && callerUID != "" && callerUID != uid {
		blocked, err := s.blockChecker.IsBlockedBy(ctx, callerUID, uid)
		if err != nil {
			return Profile{}, logger.RedactErr(fmt.Errorf("identity: block check: %w", err), callerUID, uid)
		}
		if blocked {
			return Profile{}, notFoundErr()
		}
	}
	out := s.present(profile)
	s.showPublicID(&out, profile, callerUID)
	if callerUID != uid {
		out.ReadReceipts = false // the settings are the owner's alone
		out.GroupAddsOff = false
	}
	if out.PinnedPostID != "" && callerUID != uid {
		out.PinnedPostID = s.pinForViewer(ctx, callerUID, uid, out.PinnedPostID)
	}
	return out, nil
}

// present is the response view of a profile, the one place the profile_extras kill switch is applied:
// while the flag is globally off (Registry.GloballyOff: mode off; an allowlist or a percent, even an
// empty one or 0, is a rollout, not the switch; no flags wired counts as off) it omits pinned_post_id (so clients stop
// the GetPost call) and website (the one field that sends a viewer somewhere else, the phishing surface). It covers
// every Profile identity returns, the owner's own view included, without a read. Everything else is returned as stored;
// rendering of the location stays ungated (D9). The cache, the stored document and the export keep the stored
// values, so a flag that comes back shows both again without a write.
func (s *service) present(p Profile) Profile {
	// The public id is never in a response by default; GetMe and GetProfile put it back for a caller with public_ids on
	// (showPublicID), so every other RPC, and every caller while the flag is off, stays byte-identical.
	p.PublicID = ""
	if s.extras == nil || s.extras.GloballyOff(ProfileExtrasFlag) {
		p.PinnedPostID = ""
		p.Website = ""
		p.SocialLinksEnc = ""
	}
	// The same kill switch for the read-receipts setting (F3); the stored value comes back with the flag.
	if s.extras == nil || s.extras.GloballyOff(ReadReceiptsFlag) {
		p.ReadReceipts = false
	}
	// The same kill switch for the "who can message me" setting (F9): the stored value comes back with the flag.
	if s.extras == nil || s.extras.GloballyOff(DMPolicyFlag) {
		p.DMPolicy = DMPolicyEveryoneRequests
	}
	if s.extras == nil || s.extras.GloballyOff(TransparentRepliesFlag) {
		p.DefaultReplyPolicy = DefaultReplyPolicyEveryone
	}
	if s.extras == nil || s.extras.GloballyOff(AccountRiskFlag) {
		p.VerificationTier = VerificationTierUnspecified
	}
	return p
}

// pinRejected is the one answer for every pinned_post_id the caller may not pin (bad format, no checker, not theirs,
// not visible, a REPOST, unknown): VALIDATION field=pinned_post_id, so the call is no existence oracle. The request log
// gets pin_check=rejected and never the cause.
func pinRejected(ctx context.Context) error {
	logger.SetRequestField(ctx, "pin_check", "rejected")
	return apierr.Validation("pinned_post_id", "pinned_post_id must be one of your own posts")
}

// extrasDisabled is the profile_extras gate for UpdateProfile: nil when the flag is on for uid, otherwise
// FEATURE_DISABLED with metadata feature=profile_extras. No flags wired = off. It never reads Firestore.
func (s *service) extrasDisabled(ctx context.Context, uid string) error {
	var enabled func(uid, name string) bool
	if s.extras != nil {
		enabled = s.extras.Enabled
	}
	if flags.Guard(ctx, enabled, uid, ProfileExtrasFlag) != nil {
		return flags.DisabledError().WithMeta("feature", ProfileExtrasFlag)
	}
	return nil
}

// readReceiptsDisabled is the read_receipts gate for UpdateProfile: nil when FEATURE_READ_RECEIPTS is on for uid, otherwise
// FEATURE_DISABLED with metadata feature=read_receipts. No flags wired = off. It never reads Firestore.
func (s *service) readReceiptsDisabled(ctx context.Context, uid string) error {
	var enabled func(uid, name string) bool
	if s.extras != nil {
		enabled = s.extras.Enabled
	}
	if flags.Guard(ctx, enabled, uid, ReadReceiptsFlag) != nil {
		return flags.DisabledError().WithMeta("feature", ReadReceiptsFlag)
	}
	return nil
}

// dmPolicyDisabled is the dm_policy gate for UpdateProfile: nil when FEATURE_DM_POLICY is on for uid, otherwise
// FEATURE_DISABLED with metadata feature=dm_policy. No flags wired = off. It never reads Firestore.
func (s *service) dmPolicyDisabled(ctx context.Context, uid string) error {
	var enabled func(uid, name string) bool
	if s.extras != nil {
		enabled = s.extras.Enabled
	}
	if flags.Guard(ctx, enabled, uid, DMPolicyFlag) != nil {
		return flags.DisabledError().WithMeta("feature", DMPolicyFlag)
	}
	return nil
}

func (s *service) transparentRepliesDisabled(ctx context.Context, uid string) error {
	var enabled func(uid, name string) bool
	if s.extras != nil {
		enabled = s.extras.Enabled
	}
	if flags.Guard(ctx, enabled, uid, TransparentRepliesFlag) != nil {
		return flags.DisabledError().WithMeta("feature", TransparentRepliesFlag)
	}
	return nil
}

// setsExtra reports whether an optional profile-extras field sets a value: present and not exactly "". The exact empty
// string is a clear and is never gated; anything else, whitespace-only included, is a set.
func setsExtra(p *string) bool { return p != nil && *p != "" }

// UpdateProfile runs the users/{uid} transaction (L-4: it writes nothing when the request changes nothing,
// because UpdatedAt moves only on a real change and the repo then skips the write). Before the transaction it
// resolves a non-empty avatar_media_id against the media doc and a non-empty pinned_post_id
// against the post (cache-first). A media id that is not a READY, caller-owned AVATAR
// is ERROR_REASON_MEDIA_NOT_READY; any pinned_post_id the caller may not pin is VALIDATION
// field=pinned_post_id (one answer for every cause, so the call is no existence oracle).
// Setting location, website or pinned_post_id (any non-empty value, whitespace-only included) needs
// profile_extras on for the caller: otherwise FEATURE_DISABLED feature=profile_extras, checked before any validation or
// read, so nothing is written (D9), and a request that mixes a clear with a set is refused whole. The exact string "" (a clear) is
// accepted from any authenticated caller whatever the flag, globally off included
// (Amendment 1 A2: a rectification or erasure request must not wait for a flag). None of them bumps
// snapshotVersion, spends snapshotEdits or enqueues a snapshot job (not in AuthorSnapshot). The request log carries
// profile_fields_changed (names only, never values) and, for a non-empty pinned_post_id, pin_check=ok|rejected
// (never the cause).
//
// An is_private that differs from the stored value runs one transaction (repo_privacy_firestore.go):
// a protect reads users and the privacy/protectedAuthors doc for the cap, and writes isPrivate and the set doc
// with ArrayUnion; an unprotect reads users and writes the same two (ArrayRemove, no cap check). An is_private equal to
// the stored value is the plain update. A full set is LIMIT_REACHED limit=private_accounts, writing nothing. After the commit the committing instance updates its own copy of
// the set at once (Install on a protect, Apply on an unprotect; other instances within CACHE_TTL), and an unprotect calls
// PrivacyListener.BecamePublic (detached, short deadline; a failure is ERROR privacy_public_enqueue_failed and never fails the
// call). The cached profile is written from the committed data (SetProfile), so no Directory.Forget is needed. A toggle bumps
// no snapshotVersion and enqueues no snapshot job. is_private=true is gated by private_accounts; is_private=false never is.
//
// A4: a commit that replaced or removed the avatar hands the old image to the media
// module's retire step (WithMediaRetirer, after the commit, best effort): no extra Firestore read, since the old URLs are
// in the document the transaction read, and at most 1 Pub/Sub publish (under a 2 s deadline). The
// step deletes the old objects after a grace of at least 24 h, only while PROFILE_MEDIA_RETIRE allows it; a failed hand-over
// is logged at ERROR and the image stays until the account is deleted. A request that changes nothing hands over
// nothing.
func (s *service) UpdateProfile(ctx context.Context, uid string, params UpdateProfileParams) (Profile, error) {
	if idempotencyKeyIssue(params.IdempotencyKey) {
		return Profile{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	// Is_private=true needs private_accounts on for the caller, checked first so a caller outside the
	// cohort learns nothing about the other fields and nothing is read or written. A request that sets is_private=true
	// together with other fields is refused whole (the M-1 mixed rule). is_private=false is never gated (the undo rule).
	if params.IsPrivate != nil && *params.IsPrivate {
		if err := s.privateAccountsDisabled(ctx, uid); err != nil {
			return Profile{}, err
		}
	}
	// F3: only read_receipts=true is gated (false is the undo and never is), before any read.
	if params.ReadReceipts != nil && *params.ReadReceipts {
		if err := s.readReceiptsDisabled(ctx, uid); err != nil {
			return Profile{}, err
		}
	}
	if params.DisplayName != nil && displayNameIssue(*params.DisplayName) {
		return Profile{}, apierr.Validation("display_name", "display name must be 1-50 characters and contain a visible character")
	}
	if params.Bio != nil && bioIssue(*params.Bio) {
		return Profile{}, apierr.Validation("bio", "bio must be at most 160 characters")
	}
	var profileStatus string
	if params.ProfileStatus != nil {
		profileStatus = normalizeLocation(*params.ProfileStatus)
		if shortProfileTextIssue(profileStatus, 30) {
			return Profile{}, apierr.Validation("profile_status", "status must be at most 30 characters on one line, without invisible characters")
		}
	}
	// The flag gate comes before the field validation and before any read, so a
	// caller outside the cohort learns nothing about the fields and costs nothing. Only a SET is gated: the exact
	// string "" is a clear and always passes. The test is on the raw value, before normalisation, so "   " (which
	// would normalise to a clear) is still a set here.
	if setsExtra(params.LocationCityID) || setsExtra(params.Location) || setsExtra(params.Website) || setsExtra(params.PinnedPostID) || (params.UpdateSocialLinks && len(params.SocialLinks) > 0) {
		if err := s.extrasDisabled(ctx, uid); err != nil {
			return Profile{}, err
		}
	}
	// F9: only FOLLOWING_ONLY is gated (EVERYONE_REQUESTS is the undo and never is), before any read.
	if params.DMPolicy != nil && *params.DMPolicy == DMPolicyFollowingOnly {
		if err := s.dmPolicyDisabled(ctx, uid); err != nil {
			return Profile{}, err
		}
	}
	if params.DefaultReplyPolicy != nil && params.DefaultReplyPolicy.Restricted() {
		if err := s.transparentRepliesDisabled(ctx, uid); err != nil {
			return Profile{}, err
		}
	}
	// Public location is independently chosen. Never source it from the private nearby setting.
	if setsExtra(params.LocationCityID) {
		c, err := geo.DefaultCatalog()
		if err != nil {
			return Profile{}, err
		}
		city, ok := c.Lookup(*params.LocationCityID)
		if !ok || city.Retired || city.Kind != geo.KindCity || (params.Location != nil && normalizeLocation(*params.Location) != city.Name) {
			return Profile{}, apierr.Validation("location_city_id", "select an active city matching the location")
		}
		params.Location = &city.Name
	}
	var location, website, socialLinksEnc string
	if params.Location != nil {
		location = normalizeLocation(*params.Location)
		if locationIssue(location) {
			return Profile{}, apierr.Validation("location", "location must be at most 30 characters on one line, without invisible characters")
		}
	}
	// Older clients only send the public label. Preserve their spelling.
	if params.LocationCityID == nil && location != "" {
		c, err := geo.DefaultCatalog()
		if err != nil {
			return Profile{}, err
		}
		if city, ok := c.ExactCity(location); ok {
			params.LocationCityID = &city.ID
		}
	}
	if params.Website != nil {
		var ok bool
		if website, ok = normalizeWebsite(*params.Website); !ok {
			return Profile{}, apierr.Validation("website", "website must be an http or https address of at most 100 characters")
		}
	}
	if params.UpdateSocialLinks {
		normalizedLinks, err := validateAndNormalizeSocialLinks(params.SocialLinks)
		if err != nil {
			return Profile{}, err
		}
		socialLinksEnc = encodeSocialLinks(normalizedLinks)
	}
	if params.PinnedPostID != nil && *params.PinnedPostID != "" && !ids.ValidPostID(*params.PinnedPostID) {
		return Profile{}, pinRejected(ctx)
	}
	var avatar *AvatarRef
	if params.AvatarMediaID != nil && *params.AvatarMediaID != "" {
		notReady := apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY, "avatar is not ready; upload it again")
		if s.avatars == nil {
			return Profile{}, notReady
		}
		ref, err := s.avatars.ResolveAvatar(ctx, uid, *params.AvatarMediaID)
		switch {
		case errors.Is(err, ErrAvatarNotReady):
			return Profile{}, notReady
		case err != nil:
			return Profile{}, logger.RedactErr(fmt.Errorf("identity: resolve avatar: %w", err), uid)
		}
		avatar = &ref
	}
	if params.PinnedPostID != nil && *params.PinnedPostID != "" {
		if s.pins == nil {
			// No checker wired (apiserver always wires one): pinning is unavailable and answers like any other post the
			// caller may not pin.
			return Profile{}, pinRejected(ctx)
		}
		can, err := s.pins.CanPin(ctx, uid, *params.PinnedPostID)
		if err != nil {
			return Profile{}, logger.RedactErr(fmt.Errorf("identity: pin check: %w", err), uid)
		}
		if !can {
			return Profile{}, pinRejected(ctx)
		}
		logger.SetRequestField(ctx, "pin_check", "ok")
	}
	// Without the privacy wiring (unit tests) protecting stays refused before any read or write (behaviour).
	if s.privacy == nil && params.IsPrivate != nil && *params.IsPrivate {
		return Profile{}, apierr.Validation("is_private", "private accounts are coming soon")
	}

	// Display-name and avatar edits refresh recent posts while the snapshot feature is on.
	refresh := s.snapshotsOn(uid)

	now := s.now().UTC()
	snapshotChanged := false
	var changed []string
	var retired []retiredImage // the old avatar this commit replaced or removed (A4); 0 extra reads
	mutate := func(p *Profile) {
		changed, snapshotChanged, retired = changed[:0], false, retired[:0] // the transaction may run more than once
		// L-4: a request that changes nothing must leave the profile (UpdatedAt included) as it was, so the repo
		// skips the write; UpdatedAt moves only below, when something really changed.
		orig := *p
		// note records a field name for profile_fields_changed when the stored value really changes.
		note := func(name string, differs bool) {
			if differs {
				changed = append(changed, name)
			}
		}
		if params.DisplayName != nil {
			if name := normalizeDisplayName(*params.DisplayName); name != p.DisplayName {
				p.DisplayName = name
				snapshotChanged = true
				changed = append(changed, "display_name")
			}
		}
		if params.Bio != nil {
			bio := normalizeBio(*params.Bio) // trim + NFC, the form bioIssue counted (L-2c)
			note("bio", bio != p.Bio)
			p.Bio = bio
		}
		if params.ProfileStatus != nil {
			note("profile_status", profileStatus != p.ProfileStatus)
			p.ProfileStatus = profileStatus
		}
		if avatar != nil {
			note("avatar", avatar.URL != p.AvatarURL || avatar.ThumbURL != p.AvatarThumbURL)
			p.AvatarURL, p.AvatarThumbURL = avatar.URL, avatar.ThumbURL
		}
		if params.AvatarMediaID != nil && *params.AvatarMediaID == "" {
			note("avatar", p.AvatarURL != "" || p.AvatarThumbURL != "")
			p.AvatarURL = ""
			p.AvatarThumbURL = ""
		}
		if snapshotChanged || p.AvatarURL != orig.AvatarURL || p.AvatarThumbURL != orig.AvatarThumbURL {
			p.SnapshotVersion++
			snapshotChanged = true
		}
		// The extras are plain field writes. None of them touches snapshotVersion (not in AuthorSnapshot).
		if params.Location != nil {
			if params.LocationCityID == nil && location != p.Location {
				p.LocationCityID = ""
			}
			note("location", location != p.Location || (params.LocationCityID != nil && *params.LocationCityID != p.LocationCityID))
			p.Location = location
		} else if params.LocationCityID != nil {
			note("location", p.LocationCityID != *params.LocationCityID)
		}
		if params.LocationCityID != nil {
			p.LocationCityID = *params.LocationCityID
		}
		if params.Website != nil {
			note("website", website != p.Website)
			p.Website = website
		}
		if params.UpdateSocialLinks {
			note("social_links", socialLinksEnc != p.SocialLinksEnc)
			p.SocialLinksEnc = socialLinksEnc
		}
		if params.PinnedPostID != nil {
			note("pinned_post", *params.PinnedPostID != p.PinnedPostID)
			p.PinnedPostID = *params.PinnedPostID
		}
		if params.IsPrivate != nil {
			p.IsPrivate = *params.IsPrivate
		}
		if params.ReadReceipts != nil {
			note("read_receipts", *params.ReadReceipts != p.ReadReceipts)
			p.ReadReceipts = *params.ReadReceipts
		}
		if params.GroupAddsOff != nil {
			note("group_adds", *params.GroupAddsOff != p.GroupAddsOff)
			p.GroupAddsOff = *params.GroupAddsOff
		}
		if params.DMPolicy != nil {
			note("dm_policy", *params.DMPolicy != p.DMPolicy)
			p.DMPolicy = *params.DMPolicy
		}
		if params.DefaultReplyPolicy != nil {
			note("default_reply_policy", *params.DefaultReplyPolicy != p.DefaultReplyPolicy)
			p.DefaultReplyPolicy = *params.DefaultReplyPolicy
		}
		if *p != orig {
			p.UpdatedAt = now
			// Compared against the document this transaction read, so the old URLs cost no read of their own, and a
			// request that changed nothing (no write) retires nothing.
			retired = retiredImages(orig, *p)
		}
	}
	var (
		profile Profile
		err     error
		toggle  PrivacyUpdate
	)
	if s.privacy != nil && params.IsPrivate != nil {
		// An is_private request runs the toggle transaction. Equal to the stored value it behaves like the plain
		// update.
		toggle, err = s.privacy.repo.UpdateProfileWithPrivacy(ctx, uid, mutate, s.privacy.limits)
		profile = toggle.Profile
		logger.SetRequestField(ctx, fieldPrivacyToggleAttempts, toggle.Attempts)
		if err != nil {
			if refusal := privacyRefusal(ctx, err); refusal != nil {
				return Profile{}, refusal
			}
		}
	} else {
		profile, err = s.repo.UpdateProfile(ctx, uid, mutate)
	}
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return Profile{}, notFoundErr()
		}
		return Profile{}, logger.RedactErr(fmt.Errorf("identity: update profile: %w", err), uid)
	}
	// The written profile is the cache entry (read-your-writes, no read); Directory.Forget would only evict it.
	s.cache.SetProfile(profile)
	if s.privacy != nil && params.IsPrivate != nil {
		s.afterPrivacyCommit(ctx, uid, toggle, now)
	}
	if refresh && snapshotChanged {
		s.enqueueSnapshotRefresh(ctx, uid, profile.SnapshotVersion)
	}
	if len(changed) > 0 {
		logger.SetRequestField(ctx, "profile_fields_changed", strings.Join(changed, ",")) // names only, never values
	}
	s.retireImages(ctx, uid, retired, now)
	return s.present(profile), nil
}

// ChangeHandle: M4 fix: the no-op, case-only
// rename, cooldown and handle-uniqueness checks all run inside FirestoreRepo.ChangeHandle's own
// transaction, against the doc read fresh there — never against this instance's cache, which could be
// stale relative to a change committed on another Cloud Run instance. That also means this service method
// no longer needs its own pre-transaction read to decide those, whether or not the caller's profile was already
// cached.
func (s *service) ChangeHandle(ctx context.Context, uid, idempotencyKey, newHandle string) (Profile, error) {
	if idempotencyKeyIssue(idempotencyKey) {
		return Profile{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if reason := handleFormatIssue(newHandle); reason != "" {
		return Profile{}, apierr.Validation("new_handle", "handle must be 3-15 characters: letters, numbers, underscore, and not reserved").WithMeta("reason", reason)
	}
	newLower := strings.ToLower(newHandle)
	// Whether this rename changed the snapshot is decided by the version the repo's transaction writes; the
	// version known before the call (cache, no read) is the baseline. No cached baseline means "assume changed":
	// the job is replay-safe and a no-op write is rare.
	before, haveBefore := s.cache.GetProfile(uid)

	profile, oldHandleLower, err := s.repo.ChangeHandle(ctx, uid, newHandle, newLower, s.now().UTC(), s.handleChangeCooldown)
	if err != nil {
		var cooldown *ErrHandleChangeCooldown
		switch {
		case errors.As(err, &cooldown):
			return Profile{}, apierr.New(
				connect.CodeFailedPrecondition,
				commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED,
				"you can only change your handle once every "+cooldownText(s.handleChangeCooldown),
			).WithMeta("quota", "handle_change").WithRetryAfter(cooldown.RetryAfter)
		case errors.Is(err, ErrHandleTaken):
			s.cache.InvalidateHandleFree(newLower)
			return Profile{}, apierr.New(connect.CodeAlreadyExists, commonv1.ErrorReason_ERROR_REASON_HANDLE_TAKEN, "handle is taken")
		case errors.Is(err, ErrNotFound):
			return Profile{}, notFoundErr()
		case errors.Is(err, ErrAccountDeleting):
			// The same answer the account status gate gives a DELETING caller.
			return Profile{}, apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_ACCOUNT_RESTRICTED, "account is restricted")
		default:
			return Profile{}, logger.RedactErr(fmt.Errorf("identity: change handle: %w", err), uid)
		}
	}
	s.cache.SetProfile(profile)
	if oldHandleLower != "" {
		s.cache.InvalidateHandle(oldHandleLower)
	}
	// Handle changes are bounded by the 7-day cooldown.
	if s.snapshotsOn(uid) && (!haveBefore || before.SnapshotVersion != profile.SnapshotVersion) {
		s.enqueueSnapshotRefresh(ctx, uid, profile.SnapshotVersion)
	}
	return s.present(profile), nil
}

// GetProfiles implements Directory: cache-first, then one GetAll for misses. Ids with no
// ACTIVE profile (missing, or a status other than ACTIVE) are simply absent from the result.
func (s *service) GetProfiles(ctx context.Context, uids []string) (map[string]Profile, error) {
	found, _, err := s.LookupProfiles(ctx, uids)
	return found, err
}

// LookupProfiles implements Directory: GetProfiles plus the uids CONFIRMED to have no
// users/{uid} document by the GetAll issued in this call. Same cost as GetProfiles (cache-first, one GetAll
// for misses, 0 extra reads). Non-ACTIVE users are in neither result. A uid known missing only from the
// short negative cache is also in neither: a clean-up must rest on a fresh read, so a re-created profile
// can't be mistaken for a deleted one.
func (s *service) LookupProfiles(ctx context.Context, uids []string) (map[string]Profile, []string, error) {
	out := make(map[string]Profile, len(uids))
	var misses []string
	for _, uid := range uids {
		if p, ok := s.cache.GetProfile(uid); ok {
			if p.Status == AccountStatusActive {
				out[uid] = p
			}
			continue
		}
		if s.cache.GetNotFound(uid) {
			continue
		}
		misses = append(misses, uid)
	}
	if len(misses) == 0 {
		return out, nil, nil
	}
	fetched, err := s.repo.GetProfiles(ctx, misses)
	if err != nil {
		return nil, nil, fmt.Errorf("identity: get profiles: %w", err)
	}
	for uid, p := range fetched {
		s.cache.SetProfile(p)
		if p.Status == AccountStatusActive {
			out[uid] = p
		}
	}
	var missing []string
	for _, uid := range misses {
		if _, ok := fetched[uid]; !ok {
			s.cache.SetNotFound(uid)
			missing = append(missing, uid)
		}
	}
	return out, missing, nil
}

// ResolveHandles implements Directory: cache-first (handle->uid hits, then the negative handle
// cache), then one GetAll for the remaining handles. Malformed and reserved handles are skipped without a read
// (they can never own a handle doc); more than MaxResolveHandles distinct candidates is a caller bug.
// A positive cache entry older than notFoundTTL (10 s), or contradicted by a cached profile, is a miss.
// Residual, accepted: a rename plus a reclaim within 10 s observed on another instance.
// It never writes.
func (s *service) ResolveHandles(ctx context.Context, lowers []string) (map[string]string, error) {
	out := make(map[string]string, len(lowers))
	var misses []string
	seen := make(map[string]struct{}, len(lowers))
	for _, h := range lowers {
		h = strings.ToLower(h)
		if _, dup := seen[h]; dup {
			continue
		}
		seen[h] = struct{}{}
		if handleFormatIssue(h) != "" {
			continue
		}
		// D21 G5: mentions are stored permanently, so a positive entry only counts while it is at most
		// notFoundTTL old (GetProfile by handle keeps the 60 s TTL), and not when a cached profile of that uid
		// shows another handle (a rename seen through a fresher profile). Both only turn a hit into a miss in
		// the same single GetAll below.
		if uid, ok := s.cache.GetHandleUIDFresh(h, notFoundTTL); ok {
			if p, cached := s.cache.GetProfile(uid); !cached || p.HandleLower == h {
				out[h] = uid
				continue
			}
			s.cache.InvalidateHandle(h)
		}
		if s.cache.GetHandleFree(h) {
			continue
		}
		misses = append(misses, h)
	}
	if len(seen) > MaxResolveHandles {
		return nil, fmt.Errorf("identity: ResolveHandles of %d handles exceeds the limit of %d", len(seen), MaxResolveHandles)
	}
	if len(misses) == 0 {
		return out, nil
	}
	found, err := s.repo.ResolveHandles(ctx, misses)
	if err != nil {
		return nil, fmt.Errorf("identity: resolve handles: %w", err)
	}
	for _, h := range misses {
		if uid, ok := found[h]; ok {
			if uid == HeldHandleOwner {
				continue // held after a rename: resolves to nobody, and is not free either
			}
			s.cache.SetHandleUID(h, uid)
			out[h] = uid
			continue
		}
		s.cache.SetHandleFree(h)
	}
	return out, nil
}

// Forget implements Directory: evicts uid's cached profile and unread count on this instance (project rule:
// "update the instance cache from written data instead of re-reading" — this is the eviction half, called
// by another module right after its own commit changed users/{uid} through Counters).
func (s *service) Forget(uids ...string) {
	for _, uid := range uids {
		s.cache.InvalidateProfile(uid)
		s.cache.InvalidateUnreadCount(uid)
	}
}

// ForgetUnread implements Directory: evicts only the cached unread count, unless it is already at UnreadBadgeCap
// (Cache.InvalidateUnreadBelowCap), and the pending follow request count.
func (s *service) ForgetUnread(uids ...string) {
	for _, uid := range uids {
		s.cache.InvalidateUnreadBelowCap(uid)
	}
}

// AccountStatus backs pkg/platform/authn.AccountStatusProvider; reuses the same 60s cache as every
// other RPC, so it adds no Firestore read once a user's first request has warmed the cache.
func (s *service) AccountStatus(ctx context.Context, uid string) (bool, AccountStatus, error) {
	return s.accountStatus(ctx, uid, true)
}

// AccountStatusFresh: see Service. Same as GetMe's own lookup (loadProfile with useNegative=false), so the GetMe that
// follows hits the profile this read cached and adds no read.
func (s *service) AccountStatusFresh(ctx context.Context, uid string) (bool, AccountStatus, error) {
	return s.accountStatus(ctx, uid, false)
}

func (s *service) accountStatus(ctx context.Context, uid string, useNegative bool) (bool, AccountStatus, error) {
	p, err := s.loadProfile(ctx, uid, useNegative)
	if err != nil {
		var ae *apierr.Error
		if errors.As(err, &ae) && ae.Code == connect.CodeNotFound {
			return false, AccountStatusUnspecified, nil
		}
		return false, AccountStatusUnspecified, err
	}
	return true, p.Status, nil
}

// PrivateAccountsFlag is the wire name of FEATURE_PRIVATE_ACCOUNTS: it gates setting is_private=true
// through UpdateProfile (and, in later tickets, nothing that enforces an existing protection). is_private=false is
// accepted from any caller whatever the flag (the undo rule).
const PrivateAccountsFlag = "private_accounts"

// privateAccountsDisabled is the private_accounts gate for UpdateProfile: nil when the flag is on for uid, otherwise
// FEATURE_DISABLED with metadata feature=private_accounts. No flags wired = off. It never reads Firestore. It shares the
// ExtrasFlags seam (WithExtrasFlags), which *flags.Registry satisfies for every flag name.
func (s *service) privateAccountsDisabled(ctx context.Context, uid string) error {
	var enabled func(uid, name string) bool
	if s.extras != nil {
		enabled = s.extras.Enabled
	}
	if flags.Guard(ctx, enabled, uid, PrivateAccountsFlag) != nil {
		return flags.DisabledError().WithMeta("feature", PrivateAccountsFlag)
	}
	return nil
}

// pinForViewer is the pin rule for GetProfile: the pin of a protected account is shown to the account
// itself (the caller never gets here), to its followers and to nobody else; every other header field is public. Order, so
// that the common cases cost nothing (AQ6): a follower keeps the pin on the viewer's cached snapshot alone, without the set;
// anyone else needs the set (a detached instance cache, not read on the caller's behalf), and a set that cannot be loaded
// omits the pin (fail closed) with WARN pin_omitted=set_unavailable while the rest of the profile is returned. The snapshot was loaded by the block check just before.
// A failed follow check also omits the pin.
func (s *service) pinForViewer(ctx context.Context, viewerUID, targetUID, pin string) string {
	if s.protected == nil {
		return pin
	}
	following := false
	if s.blockChecker != nil && viewerUID != "" {
		f, err := s.blockChecker.IsFollowing(ctx, viewerUID, targetUID)
		if err != nil {
			s.warnPinOmitted(ctx, "follow_check_failed", viewerUID)
			return ""
		}
		following = f
	}
	if following {
		return pin
	}
	set, err := s.protected.Current(ctx)
	if err != nil {
		s.warnPinOmitted(ctx, "set_unavailable", viewerUID)
		return ""
	}
	if set.CanSee(viewerUID, targetUID, false) { // not a follower here: visible only when the account is public
		return pin
	}
	logger.SetRequestField(ctx, "pin_omitted", "protected")
	return ""
}

func (s *service) warnPinOmitted(ctx context.Context, reason, viewerUID string) {
	logger.SetRequestField(ctx, "pin_omitted", reason)
	orDefault(s.pinLog).WarnContext(ctx, "pin_omitted", append([]any{"pin_omitted", reason, "uid_hash", logger.HashUID(viewerUID)}, logger.TraceAttrs(ctx)...)...)
}

func orDefault(l *slog.Logger) *slog.Logger {
	if l == nil {
		return slog.Default()
	}
	return l
}
