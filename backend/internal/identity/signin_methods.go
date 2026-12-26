package identity

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"connectrpc.com/connect"
	fbauth "firebase.google.com/go/v4/auth"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// SignInMethodsFlag is the wire name of FEATURE_SIGN_IN_METHODS, gating ListSignInMethods, ConfirmSignInMethods,
// RemoveSignInMethod, and GetMe.sign_in_methods_need_review.
const SignInMethodsFlag = "sign_in_methods"

// DefaultSignInMethodRemovalsPerDay is the default daily cap for RemoveSignInMethod (10/day per user).
const DefaultSignInMethodRemovalsPerDay int64 = 10

const (
	rpcConfirmSignInMethods = "ConfirmSignInMethods"
	rpcRemoveSignInMethod   = "RemoveSignInMethod"
	// maxConfirmMethodRefs bounds ConfirmSignInMethodsRequest.method_refs (an account has at most 3 allowed providers).
	maxConfirmMethodRefs = 16

	removeIdemStateKey     = "state"
	removeIdemStateApplied = "applied"
	removeIdemStateDone    = "done"
)

// RemoveReplayState tracks progress of a RemoveSignInMethod idempotency key so retries
// skip already-completed steps and never re-unlink a re-linked provider or re-write Firestore.
type RemoveReplayState int

const (
	RemoveStateNew     RemoveReplayState = iota // key not seen yet
	RemoveStateApplied                          // ApplyRemove committed; only RevokeSessionsAt remains
	RemoveStateDone                             // fully completed including RevokeSessionsAt
)

// SignInMethodState mirrors identityv1.SignInMethodState without importing proto in the domain layer.
type SignInMethodState int

const (
	SignInMethodStateUnspecified SignInMethodState = iota
	SignInMethodStateConfirmed
	SignInMethodStateUnconfirmed
)

// SignInMethodView is the domain view of one sign-in method returned by List/Confirm/RemoveSignInMethod.
type SignInMethodView struct {
	ProviderID string
	Email      string
	State      SignInMethodState
	Current    bool
	MethodRef  string
}

// SignInMethodsService is the service seam for ListSignInMethods, ConfirmSignInMethods, and RemoveSignInMethod.
// *service implements it.
type SignInMethodsService interface {
	ListSignInMethods(ctx context.Context, uid string) ([]SignInMethodView, error)
	ConfirmSignInMethods(ctx context.Context, uid, idempotencyKey string, methodRefs []string) ([]SignInMethodView, error)
	RemoveSignInMethod(ctx context.Context, uid, idempotencyKey, methodRef string, reauthMaxAge time.Duration) ([]SignInMethodView, bool, error)
}

// SignInMethodsStore is the transactional storage seam for ConfirmSignInMethods and RemoveSignInMethod.
// FirestoreSignInMethodsStore implements it; unit tests use an in-memory fake.
type SignInMethodsStore interface {
	// ConfirmBaseline updates users/{uid}.authBaseline to v2 + confirmedAt atomically with idempotency/{key}.
	// Returns ErrKeyReused if idempotencyKey was used with a different reqHash, ErrNotFound if users/{uid} is absent.
	ConfirmBaseline(ctx context.Context, uid, idempotencyKey, reqHash string, now time.Time, update func(cur *AuthBaseline) *AuthBaseline) (Profile, error)
	// CheckRemoveQuotaAndKey performs a read-only pre-check before mutating Firebase Auth so an over-quota caller or a
	// reused idempotency key never unlinks a provider. Returns RemoveStateApplied or RemoveStateDone on a matching replay.
	CheckRemoveQuotaAndKey(ctx context.Context, uid, idempotencyKey, reqHash string, now time.Time, dailyLimit int64) (RemoveReplayState, error)
	// ApplyRemove atomically checks/reserves quota (skipped on replay), writes idempotency/{key} with state="applied",
	// advances users/{uid}.sessionsValidAfter to max(stored, cut), and prunes the removed method from authBaseline with confirmedAt.
	// On replay it returns the current profile and recorded state without rewriting users/{uid}.
	ApplyRemove(ctx context.Context, uid, idempotencyKey, reqHash string, cut, now time.Time, dailyLimit int64, prune func(cur *AuthBaseline) *AuthBaseline) (Profile, RemoveReplayState, error)
	// MarkRemoveDone transitions idempotency/{key} state from "applied" to "done" after RevokeSessionsAt succeeds.
	MarkRemoveDone(ctx context.Context, uid, idempotencyKey string) error
}

// WithSignInMethodsStore wires the transactional store and daily removal cap for ConfirmSignInMethods and
// RemoveSignInMethod.
func WithSignInMethodsStore(st SignInMethodsStore, removalsPerDay int64) Option {
	return func(s *service) {
		s.signInMethodsStore = st
		s.signInMethodRemovalsPerDay = removalsPerDay
	}
}

var _ SignInMethodsService = (*service)(nil)

// signInMethodsNeedReview computes GetMeResponse.sign_in_methods_need_review from the verified ID token claims and the
// already-loaded profile (0 extra reads). Always false when FEATURE_SIGN_IN_METHODS is off for the caller or when the
// account has no baseline yet (pre-#700 fail-open).
func signInMethodsNeedReview(ctx context.Context, p Profile, enabledFeatures []string) bool {
	if !slices.Contains(enabledFeatures, SignInMethodsFlag) {
		return false
	}
	claims, ok := authn.ClaimsFromContext(ctx)
	if !ok || claims.UID != p.UserID {
		return false
	}
	b := p.AuthBaseline()
	if b == nil {
		return false
	}
	for _, provider := range []string{authn.SignInProviderGoogle, authn.SignInProviderApple} {
		for _, sub := range claims.Identities[provider] {
			if sub != "" && !b.TrustsFederatedSubject(provider, sub) {
				return true
			}
		}
	}
	if claims.SignInProvider == authn.SignInProviderPassword && !b.TrustsPassword() {
		return true
	}
	return false
}

// ListSignInMethods lists the allowed sign-in methods (google.com, apple.com, password) linked to uid with their
// confirmation state. 1 Auth GetUser (2 s), at most 1 Firestore read (profile cache), no writes.
func (s *service) ListSignInMethods(ctx context.Context, uid string) ([]SignInMethodView, error) {
	if s.signup == nil {
		return nil, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry")
	}
	profile, err := s.getProfileCached(ctx, uid)
	if err != nil {
		return nil, err
	}
	rec, err := s.signup.listMethods(ctx, newSignInMethodsTarget(uid))
	if err != nil {
		return nil, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry").WithCause(err)
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	return buildSignInMethodViews(rec, claims, profile.AuthBaseline()), nil
}

// ConfirmSignInMethods marks the requested linked methods as confirmed in users/{uid}.authBaseline (v2 + confirmedAt).
// Requires a confirmed caller signing method (recent sign-in is enforced by the handler and checked here when needed).
// Refs not currently linked to the account are ignored.
func (s *service) ConfirmSignInMethods(ctx context.Context, uid, idempotencyKey string, methodRefs []string) ([]SignInMethodView, error) {
	if idempotencyKeyIssue(idempotencyKey) {
		return nil, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if len(methodRefs) > maxConfirmMethodRefs {
		return nil, apierr.Validation("method_refs", "method_refs must contain at most 16 entries")
	}
	if s.signup == nil || s.signInMethodsStore == nil {
		return nil, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry")
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	profile, err := s.getProfileCached(ctx, uid)
	if err != nil {
		return nil, err
	}
	if !isCallerMethodConfirmed(profile.AuthBaseline(), claims) {
		return nil, unconfirmedSignInMethodErr()
	}
	rec, err := s.signup.listMethods(ctx, newSignInMethodsTarget(uid))
	if err != nil {
		return nil, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry").WithCause(err)
	}

	reqRefs := make([]string, 0, len(methodRefs))
	wantSet := make(map[string]struct{}, len(methodRefs))
	for _, r := range methodRefs {
		if _, dup := wantSet[r]; !dup {
			wantSet[r] = struct{}{}
			reqRefs = append(reqRefs, r)
		}
	}
	slices.Sort(reqRefs)
	reqHash := idempotency.HashRequest("refs=" + strings.Join(reqRefs, ","))

	allowed := allowedMethodsFromRecord(rec)
	hasLinkedPassword := false
	confirmPassword := false
	confirmFederated := map[string][]string{}
	for _, info := range allowed {
		if info.ProviderID == authn.SignInProviderPassword {
			hasLinkedPassword = true
		}
		ref := MethodRef(info.ProviderID, info.UID)
		if _, ok := wantSet[ref]; !ok {
			continue
		}
		if info.ProviderID == authn.SignInProviderPassword {
			confirmPassword = true
		} else if isFederatedProvider(info.ProviderID) && info.UID != "" {
			h := sha256Hex(info.UID)
			if !slices.Contains(confirmFederated[info.ProviderID], h) {
				confirmFederated[info.ProviderID] = append(confirmFederated[info.ProviderID], h)
			}
		}
	}

	now := s.now().UTC()
	updated, err := s.signInMethodsStore.ConfirmBaseline(ctx, uid, idempotencyKey, reqHash, now, func(cur *AuthBaseline) *AuthBaseline {
		return applyConfirmBaseline(cur, rec, confirmFederated, confirmPassword, hasLinkedPassword, now)
	})
	if err != nil {
		if errors.Is(err, ErrKeyReused) {
			return nil, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED, "idempotency_key was already used with a different request")
		}
		if errors.Is(err, ErrNotFound) {
			return nil, notFoundErr()
		}
		return nil, logger.RedactErr(fmt.Errorf("identity: confirm sign-in methods: %w", err), uid)
	}
	s.cache.SetProfile(updated)
	return buildSignInMethodViews(rec, claims, updated.AuthBaseline()), nil
}

// RemoveSignInMethod unlinks one method from Firebase Auth, advances users/{uid}.sessionsValidAfter to max(stored,
// auth_time), prunes the method from authBaseline with confirmedAt, revokes refresh tokens, and drops the push
// registrations of the sessions that ended. Retry-safe when the
// method is already gone: skips unlink, still cuts and revokes.
func (s *service) RemoveSignInMethod(ctx context.Context, uid, idempotencyKey, methodRef string, reauthMaxAge time.Duration) ([]SignInMethodView, bool, error) {
	if idempotencyKeyIssue(idempotencyKey) {
		return nil, false, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if !isValidMethodRef(methodRef) {
		return nil, false, apierr.Validation("method_ref", "method_ref is invalid")
	}
	now := s.now().UTC()
	if err := authn.RequireRecentSignIn(ctx, reauthMaxAge, now); err != nil {
		return nil, false, err
	}
	if s.signup == nil || s.sessionAuth == nil || s.signInMethodsStore == nil {
		return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry")
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	profile, err := s.getProfileCached(ctx, uid)
	if err != nil {
		return nil, false, err
	}
	if !isCallerMethodConfirmed(profile.AuthBaseline(), claims) {
		return nil, false, unconfirmedSignInMethodErr()
	}
	if isCurrentMethodRef(claims, methodRef) {
		return nil, false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "cannot remove the sign-in method used by this session").WithMeta("reason", "current_method")
	}

	dailyLimit := s.signInMethodRemovalsPerDay
	if dailyLimit <= 0 {
		dailyLimit = DefaultSignInMethodRemovalsPerDay
	}
	reqHash := idempotency.HashRequest("ref=" + methodRef)
	// Pre-check quota and idempotency key reuse before calling Firebase Auth.
	replayState, err := s.signInMethodsStore.CheckRemoveQuotaAndKey(ctx, uid, idempotencyKey, reqHash, now, dailyLimit)
	if err != nil {
		if errors.Is(err, ErrKeyReused) {
			return nil, false, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED, "idempotency_key was already used with a different request")
		}
		var ae *apierr.Error
		if errors.As(err, &ae) {
			return nil, false, ae
		}
		return nil, false, logger.RedactErr(fmt.Errorf("identity: check remove sign-in method: %w", err), uid)
	}

	if replayState == RemoveStateDone {
		rec, err := s.signup.listMethods(ctx, newSignInMethodsTarget(uid))
		if err != nil {
			return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry").WithCause(err)
		}
		return buildSignInMethodViews(rec, claims, profile.AuthBaseline()), true, nil
	}

	cut := claims.AuthTime.UTC()
	if replayState == RemoveStateApplied {
		if !profile.SessionsValidAfter.IsZero() && profile.SessionsValidAfter.After(cut) {
			cut = profile.SessionsValidAfter
		}
		revokeCtx, cancel := context.WithTimeout(ctx, signInMethodsAuthTimeout)
		defer cancel()
		if err := s.RevokeSessionsAt(revokeCtx, uid, cut); err != nil && !errors.Is(err, ErrNoSessionCut) {
			return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in method removal is temporarily unavailable, please retry").WithCause(err)
		}
		if err := s.dropPushBefore(ctx, uid, cut); err != nil {
			return nil, false, err
		}
		_ = s.signInMethodsStore.MarkRemoveDone(ctx, uid, idempotencyKey)
		rec, err := s.signup.listMethods(ctx, newSignInMethodsTarget(uid))
		if err != nil {
			return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry").WithCause(err)
		}
		return buildSignInMethodViews(rec, claims, profile.AuthBaseline()), true, nil
	}

	rec, err := s.signup.listMethods(ctx, newSignInMethodsTarget(uid))
	if err != nil {
		return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in methods are temporarily unavailable, please retry").WithCause(err)
	}

	allowed := allowedMethodsFromRecord(rec)
	var presentInfo *fbauth.UserInfo
	for _, info := range allowed {
		if MethodRef(info.ProviderID, info.UID) == methodRef {
			presentInfo = info
			break
		}
	}

	afterRec := rec
	if presentInfo != nil {
		// Enforce all C1 invariants through authadmin.go before any Auth mutation.
		target, cerr := s.signup.unlinkMethodTarget(ctx, uid, claims, profile, rec, methodRef, reauthMaxAge, now)
		if cerr != nil {
			if isCurrentProviderInfo(claims, presentInfo) {
				return nil, false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "cannot remove the sign-in method used by this session").WithMeta("reason", "current_method")
			}
			if len(allowed) <= 1 {
				return nil, false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "cannot remove your only sign-in method").WithMeta("reason", "only_method")
			}
			return nil, false, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in method cannot be removed").WithMeta("reason", "not_removable")
		}
		updatedRec, uerr := s.signup.unlinkMethod(ctx, target)
		if uerr != nil {
			return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in method removal is temporarily unavailable, please retry").WithCause(uerr)
		}
		if updatedRec != nil {
			afterRec = updatedRec
		} else {
			afterRec = recordWithoutProvider(rec, target.providerID)
		}
	}

	hasLinkedPassword := false
	for _, info := range allowedMethodsFromRecord(afterRec) {
		if info.ProviderID == authn.SignInProviderPassword {
			hasLinkedPassword = true
			break
		}
	}

	updated, state, err := s.signInMethodsStore.ApplyRemove(ctx, uid, idempotencyKey, reqHash, cut, now, dailyLimit, func(cur *AuthBaseline) *AuthBaseline {
		return applyPruneBaseline(cur, afterRec, methodRef, hasLinkedPassword, now)
	})
	if err != nil {
		s.cache.InvalidateProfile(uid)
		if errors.Is(err, ErrKeyReused) {
			return nil, false, apierr.New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED, "idempotency_key was already used with a different request")
		}
		if errors.Is(err, ErrNotFound) {
			return nil, false, notFoundErr()
		}
		var ae *apierr.Error
		if errors.As(err, &ae) {
			return nil, false, ae
		}
		return nil, false, logger.RedactErr(fmt.Errorf("identity: apply remove sign-in method: %w", err), uid)
	}
	s.cache.SetProfile(updated)

	if state != RemoveStateDone {
		revokeCtx, cancel := context.WithTimeout(ctx, signInMethodsAuthTimeout)
		defer cancel()
		if err := s.RevokeSessionsAt(revokeCtx, uid, cut); err != nil && !errors.Is(err, ErrNoSessionCut) {
			return nil, false, apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "sign-in method removal is temporarily unavailable, please retry").WithCause(err)
		}
		if err := s.dropPushBefore(ctx, uid, cut); err != nil {
			return nil, false, err
		}
		_ = s.signInMethodsStore.MarkRemoveDone(ctx, uid, idempotencyKey)
	}

	return buildSignInMethodViews(afterRec, claims, updated.AuthBaseline()), true, nil
}

func unconfirmedSignInMethodErr() *apierr.Error {
	return apierr.New(
		connect.CodeFailedPrecondition,
		commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
		"sign in with a confirmed method to manage sign-in methods",
	)
}

func buildSignInMethodViews(rec *fbauth.UserRecord, claims authn.Claims, baseline *AuthBaseline) []SignInMethodView {
	allowed := allowedMethodsFromRecord(rec)
	out := make([]SignInMethodView, 0, len(allowed))
	for _, info := range allowed {
		email := info.Email
		if email == "" && info.ProviderID == authn.SignInProviderPassword && rec != nil {
			email = rec.Email
		}
		state := SignInMethodStateUnconfirmed
		if baseline == nil {
			state = SignInMethodStateConfirmed
		} else if info.ProviderID == authn.SignInProviderPassword {
			if baseline.TrustsPassword() {
				state = SignInMethodStateConfirmed
			}
		} else if baseline.TrustsFederatedSubject(info.ProviderID, info.UID) {
			state = SignInMethodStateConfirmed
		}
		out = append(out, SignInMethodView{
			ProviderID: info.ProviderID,
			Email:      email,
			State:      state,
			Current:    isCurrentProviderInfo(claims, info),
			MethodRef:  MethodRef(info.ProviderID, info.UID),
		})
	}
	return out
}

func cloneBaselineForV2(cur *AuthBaseline, rec *fbauth.UserRecord, hasLinkedPassword bool, now time.Time) *AuthBaseline {
	if cur == nil {
		// Pre-#700 accounts have no baseline yet; seed from the current Auth record (matching ListSignInMethods,
		// which treats a nil baseline as all linked methods confirmed) so confirm/remove never drops the caller's own
		// signing method.
		cur = baselineFromRecord(rec)
	}
	confirmedAt := now.UTC()
	next := &AuthBaseline{
		V:           AuthBaselineVersionV2,
		ConfirmedAt: &confirmedAt,
	}
	if len(cur.Subjects) > 0 {
		next.Subjects = make(map[string][]string, len(cur.Subjects))
		for k, v := range cur.Subjects {
			if len(v) > 0 {
				next.Subjects[k] = append([]string(nil), v...)
			}
		}
	}
	if cur.IsV2() {
		next.Password = cur.Password
	} else {
		// v1 baselines did not record Password; preserve trust only if password is linked.
		next.Password = hasLinkedPassword
	}
	return next
}

func applyConfirmBaseline(cur *AuthBaseline, rec *fbauth.UserRecord, confirmFederated map[string][]string, confirmPassword, hasLinkedPassword bool, now time.Time) *AuthBaseline {
	next := cloneBaselineForV2(cur, rec, hasLinkedPassword, now)
	if confirmPassword {
		next.Password = true
	}
	for provider, hashes := range confirmFederated {
		if next.Subjects == nil {
			next.Subjects = map[string][]string{}
		}
		for _, h := range hashes {
			if !slices.Contains(next.Subjects[provider], h) {
				next.Subjects[provider] = append(next.Subjects[provider], h)
			}
		}
	}
	return next
}

func applyPruneBaseline(cur *AuthBaseline, afterRec *fbauth.UserRecord, methodRef string, hasLinkedPassword bool, now time.Time) *AuthBaseline {
	next := cloneBaselineForV2(cur, afterRec, hasLinkedPassword, now)
	if methodRef == authn.SignInProviderPassword {
		next.Password = false
		return next
	}
	if provider, prefix, ok := parseFederatedMethodRef(methodRef); ok && len(next.Subjects[provider]) > 0 {
		kept := make([]string, 0, len(next.Subjects[provider]))
		for _, h := range next.Subjects[provider] {
			if !strings.HasPrefix(h, prefix) {
				kept = append(kept, h)
			}
		}
		if len(kept) == 0 {
			delete(next.Subjects, provider)
		} else {
			next.Subjects[provider] = kept
		}
		if len(next.Subjects) == 0 {
			next.Subjects = nil
		}
	}
	return next
}

func isValidMethodRef(ref string) bool {
	if ref == authn.SignInProviderPassword {
		return true
	}
	_, _, ok := parseFederatedMethodRef(ref)
	return ok
}

func parseFederatedMethodRef(ref string) (provider, hexPrefix string, ok bool) {
	provider, hexPrefix, found := strings.Cut(ref, ":")
	if !found || !isFederatedProvider(provider) || len(hexPrefix) != 16 {
		return "", "", false
	}
	for _, r := range hexPrefix {
		if (r < '0' || r > '9') && (r < 'a' || r > 'f') {
			return "", "", false
		}
	}
	return provider, hexPrefix, true
}

func isCurrentMethodRef(claims authn.Claims, methodRef string) bool {
	if claims.SignInProvider == "" || methodRef == "" {
		return false
	}
	if claims.SignInProvider == authn.SignInProviderPassword {
		return methodRef == authn.SignInProviderPassword
	}
	if !isFederatedProvider(claims.SignInProvider) {
		return false
	}
	subs := claims.Identities[claims.SignInProvider]
	for _, sub := range subs {
		if MethodRef(claims.SignInProvider, sub) == methodRef {
			return true
		}
	}
	return false
}

func recordWithoutProvider(rec *fbauth.UserRecord, providerID string) *fbauth.UserRecord {
	if rec == nil {
		return nil
	}
	cp := *rec
	filtered := make([]*fbauth.UserInfo, 0, len(rec.ProviderUserInfo))
	for _, p := range rec.ProviderUserInfo {
		if p != nil && p.ProviderID != providerID {
			filtered = append(filtered, p)
		}
	}
	cp.ProviderUserInfo = filtered
	return &cp
}
