package authn

import (
	"context"
	"errors"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// TokenValidity is what Firebase Auth says about an account's tokens right now: ValidAfter is the account's
// tokensValidAfter (moved by a password change or reset, a refresh-token revoke, or an admin revoke), and Disabled is
// true when the Auth user is disabled or no longer exists.
type TokenValidity struct {
	ValidAfter time.Time
	Disabled   bool
	// SessionsValidAfter is the account's own session cut (users/{uid}.sessionsValidAfter), zero when none. The API's
	// own H1 revokes (RemoveSignInMethod, a REMOTE RemoveKeyDevice) write that cut at the caller's auth_time first and
	// then revoke every refresh token, the caller's own included; the cut tells such a revoke apart from one the session
	// is on the wrong side of. See Revoked.
	SessionsValidAfter time.Time
	// DeletionPending is true when the account's profile is DELETING (DeleteAccount was accepted). The deletion job
	// disables the Auth user and revokes every refresh token, so a retried DeleteAccount (a lost response, a
	// double-submit) arriving after the job started would otherwise be refused; see DeletionReplayProcedures.
	DeletionPending bool
}

// TokenValidityProvider reads TokenValidity for a uid. fresh asks for an uncached read (the sensitive procedures);
// otherwise a short-lived cached value may answer. Implemented by identity (the only package allowed an Auth read).
type TokenValidityProvider interface {
	TokenValidity(ctx context.Context, uid string, fresh bool) (TokenValidity, error)
}

// Revoked reports whether a token with these claims is no longer valid under v, by Firebase's own rule plus one
// exception:
//
//   - the user is disabled or gone, or IssuedAt is zero (fail closed): revoked;
//   - no tokensValidAfter, or the token was minted (iat) at or after it: valid. Both are compared at whole seconds,
//     as Firebase does (iat is in seconds);
//   - otherwise the token predates the revoke, which is still valid only when the account's own session cut explains
//     the revoke: a cut is set, this session signed in at or after it (auth_time, so it is the session that asked for
//     the cut or a later one), and the revoke came at most maxCutToRevoke after the cut (the cut is the asker's
//     auth_time, at most the reauth window before the revoke). A password change or reset, an admin revoke, or any
//     revoke long after the last cut stays revoked.
func (v TokenValidity) Revoked(c Claims, maxCutToRevoke time.Duration) bool {
	if v.Disabled || c.IssuedAt.IsZero() {
		return true
	}
	if v.ValidAfter.IsZero() || c.IssuedAt.Unix() >= v.ValidAfter.Unix() {
		return false
	}
	cut := v.SessionsValidAfter
	explained := !cut.IsZero() && !c.AuthTime.IsZero() && !c.AuthTime.Before(cut) &&
		!v.ValidAfter.After(cut.Add(maxCutToRevoke))
	return !explained
}

// Request-log fields of RevocationInterceptor.
const (
	fieldRevocationRefused = "revocation_refused"
	fieldRevocationError   = "revocation_check_error"
	// fieldRevocationDeletionReplay marks a revoked token let through to replay an accepted account deletion.
	fieldRevocationDeletionReplay = "revocation_deletion_replay"
)

// RevocationOption configures NewRevocationInterceptor.
type RevocationOption func(*revocationOptions)

type revocationOptions struct {
	deletionReplay map[string]struct{}
}

// DeletionReplayProcedures lets a revoked token through on these procedures (only DeleteAccount, whose handler answers
// a repeat with the original deletion_requested_at and starts nothing new) while the account is DELETING. A revoked
// token can then only re-ask for a deletion that is already under way, never start one.
func DeletionReplayProcedures(procedures ...string) RevocationOption {
	return func(o *revocationOptions) {
		if o.deletionReplay == nil {
			o.deletionReplay = make(map[string]struct{}, len(procedures))
		}
		for _, p := range procedures {
			o.deletionReplay[p] = struct{}{}
		}
	}
}

// ErrNoTokenValidityProvider is returned by NewRevocationInterceptor when it is built without a provider.
var ErrNoTokenValidityProvider = errors.New("authn: revocation interceptor needs a token validity provider")

// NewRevocationInterceptor checks that the caller's ID token has not been revoked since it was minted, closing the
// window VerifyIDToken leaves open (it never asks Firebase about revocation; see verify_revocation_guard_test.go).
//
//   - sensitive procedures (account deletion and export, handle and sign-in method changes, encryption devices
//     and keys, ending sessions, moderation decisions) always get a fresh read and fail closed: an Auth error is UNAVAILABLE.
//   - every other procedure is checked only while everyCall() is true, from a cached value (at most one Auth read per
//     uid per cache TTL), and fails open on an Auth error (the request-log field revocation_check_error=true), so an
//     Auth outage never takes the whole API down. ID token verification and the session cut still apply.
//
// A revoked token gets UNAUTHENTICATED + SESSION_ENDED: the app refreshes once (a live session gets a new token minted
// after the revoke and its retry passes; a revoked session's refresh fails and the app signs it out). Requests without
// claims pass through (IDTokenInterceptor runs first and refuses them). Place it after the rate limit, so a flood is
// limited before it can cause Auth reads.
func NewRevocationInterceptor(provider TokenValidityProvider, sensitive map[string]struct{}, everyCall func() bool, maxCutToRevoke time.Duration, opts ...RevocationOption) (connect.UnaryInterceptorFunc, error) {
	var o revocationOptions
	for _, opt := range opts {
		opt(&o)
	}
	if provider == nil {
		return nil, ErrNoTokenValidityProvider
	}
	if everyCall == nil {
		everyCall = func() bool { return false }
	}
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			claims, ok := ClaimsFromContext(ctx)
			if !ok {
				return next(ctx, req)
			}
			_, isSensitive := sensitive[req.Spec().Procedure]
			if !isSensitive && !everyCall() {
				return next(ctx, req)
			}
			v, err := provider.TokenValidity(ctx, claims.UID, isSensitive)
			if err != nil {
				logger.SetRequestField(ctx, fieldRevocationError, true)
				if !isSensitive {
					return next(ctx, req)
				}
				return nil, apierr.ToConnect(apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED,
					"sign-in check is temporarily unavailable, please retry").WithCause(err))
			}
			if v.Revoked(claims, maxCutToRevoke) && !isSensitive {
				// A cached answer never refuses on its own: confirm with a fresh read first (a cut written on another
				// instance may not be in this one's cache yet).
				v, err = provider.TokenValidity(ctx, claims.UID, true)
				if err != nil {
					logger.SetRequestField(ctx, fieldRevocationError, true)
					return next(ctx, req)
				}
			}
			if v.Revoked(claims, maxCutToRevoke) {
				if _, replay := o.deletionReplay[req.Spec().Procedure]; replay && v.DeletionPending {
					// The account is already being deleted: the handler answers this as an idempotent replay of the
					// accepted request and starts nothing new, so the revoke the deletion job made is not a reason to
					// refuse it.
					logger.SetRequestField(ctx, fieldRevocationDeletionReplay, true)
					return next(ctx, req)
				}
				logger.SetRequestField(ctx, fieldRevocationRefused, true)
				return nil, apierr.ToConnect(apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_SESSION_ENDED,
					"you were signed out on this device, please sign in again"))
			}
			return next(ctx, req)
		}
	}
	return connect.UnaryInterceptorFunc(interceptor), nil
}
