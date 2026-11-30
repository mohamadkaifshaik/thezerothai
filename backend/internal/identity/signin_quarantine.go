package identity

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// SignInQuarantineFlag is the wire name of FEATURE_SIGN_IN_QUARANTINE, gating SignInMethodInterceptor and the keys
// REMOTE-removal unconfirmed-caller refusal.
const SignInQuarantineFlag = "sign_in_quarantine"

// SignInQuarantineMode controls whether SignInMethodInterceptor logs and passes (monitor) or logs and refuses (enforce).
type SignInQuarantineMode string

const (
	SignInQuarantineMonitor SignInQuarantineMode = "monitor"
	SignInQuarantineEnforce SignInQuarantineMode = "enforce"
)

// fieldSignInMethodQuarantined is the request-line field set when SignInMethodInterceptor refuses a call in enforce mode.
// Never carries a uid, email, or subject.
const fieldSignInMethodQuarantined = "sign_in_method_quarantined"

// SignInBaselineProvider answers the account's cached session cut and auth baseline for SignInMethodInterceptor.
// Implementations must read the same 60 s profile cache as SessionCutInterceptor so the check adds 0 Firestore reads.
// *service implements it.
type SignInBaselineProvider interface {
	// SignInCutAndBaseline returns uid's session cut and decoded authBaseline from the cached profile.
	// When uid has no profile or no cut (zero), it returns (time.Time{}, nil, nil).
	SignInCutAndBaseline(ctx context.Context, uid string) (cut time.Time, baseline *AuthBaseline, err error)
}

// SignInTrust reports whether the authenticated caller in ctx signed in with a method trusted by the account's
// authBaseline (0 extra reads: uses the 60 s cached profile; an absent baseline fails open and returns true, nil).
//
// Deliberately NOT part of Service or SessionCuts: the only holder outside this package is apiserver/keys_wiring.go,
// which hands it to keys' REMOTE RemoveDevice (TestSignInTrust_OnlyKeysWiring enforces that). *service implements it.
type SignInTrust interface {
	SignInMethodTrusted(ctx context.Context) (bool, error)
}

var (
	_ SignInBaselineProvider = (*service)(nil)
	_ SignInTrust            = (*service)(nil)
)

// SignInCutAndBaseline implements SignInBaselineProvider from the cached profile (0 extra reads after SessionCutInterceptor).
func (s *service) SignInCutAndBaseline(ctx context.Context, uid string) (time.Time, *AuthBaseline, error) {
	p, err := s.getProfileCached(ctx, uid)
	if err != nil {
		var ae *apierr.Error
		if errors.As(err, &ae) && ae.Code == connect.CodeNotFound {
			return time.Time{}, nil, nil
		}
		return time.Time{}, nil, err
	}
	if p.SessionsValidAfter.IsZero() {
		return time.Time{}, nil, nil
	}
	return p.SessionsValidAfter, p.AuthBaseline(), nil
}

// SignInMethodTrusted implements SignInTrust from the cached profile (0 extra reads; absent profile or nil baseline fails open).
func (s *service) SignInMethodTrusted(ctx context.Context) (bool, error) {
	claims, ok := authn.ClaimsFromContext(ctx)
	if !ok || claims.UID == "" {
		return false, nil
	}
	p, err := s.getProfileCached(ctx, claims.UID)
	if err != nil {
		var ae *apierr.Error
		if errors.As(err, &ae) && ae.Code == connect.CodeNotFound {
			return true, nil
		}
		return false, err
	}
	b := p.AuthBaseline()
	if b == nil {
		return true, nil
	}
	return b.TrustsMethod(claims.SignInProvider, claims.Identities[claims.SignInProvider]), nil
}

// SignInMethodInterceptor quarantines sessions that signed in with an unconfirmed sign-in method after an account
// session cut (pre-removal sign-in methods design §3(b'), §4.4, §4.6). Wired in apiserver/chain.go right after
// SessionCutInterceptor and BEFORE the rate limiter so a refused call spends no per-minute bucket or daily cap.
//
//   - provider == nil, enabled == nil, no claims, or !enabled(claims.UID): pass immediately (0 reads, 0 hashes).
//   - no cut (cut.IsZero()) or auth_time < cut (or zero): pass.
//   - baseline == nil (pre-#700 account not yet backfilled): fail open + DEBUG sign_in_baseline_absent (uid_hash).
//   - baseline.TrustsMethod(provider, subjects): pass.
//   - untrusted:
//   - monitor: WARN sign_in_method_unconfirmed (uid_hash, provider, mode="monitor") and pass;
//   - enforce: WARN sign_in_method_unconfirmed (uid_hash, provider, mode="enforce"), set request field
//     sign_in_method_quarantined=true, and refuse with FAILED_PRECONDITION + ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED.
func SignInMethodInterceptor(provider SignInBaselineProvider, enabled func(uid string) bool, mode SignInQuarantineMode, log *slog.Logger) connect.UnaryInterceptorFunc {
	effectiveMode := SignInQuarantineMonitor
	if mode == SignInQuarantineEnforce {
		effectiveMode = SignInQuarantineEnforce
	}
	interceptor := func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			if provider == nil || enabled == nil {
				return next(ctx, req)
			}
			claims, ok := authn.ClaimsFromContext(ctx)
			if !ok || claims.UID == "" || !enabled(claims.UID) {
				return next(ctx, req)
			}
			cut, base, err := provider.SignInCutAndBaseline(ctx, claims.UID)
			if err != nil {
				return nil, apierr.New(connect.CodeInternal, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "internal error").WithCause(err)
			}
			if cut.IsZero() || claims.AuthTime.IsZero() || claims.AuthTime.Before(cut) {
				return next(ctx, req)
			}
			l := orDefault(log)
			if base == nil {
				l.DebugContext(ctx, "sign_in_baseline_absent", append([]any{
					"uid_hash", logger.HashUID(claims.UID),
				}, logger.TraceAttrs(ctx)...)...)
				return next(ctx, req)
			}
			if base.TrustsMethod(claims.SignInProvider, claims.Identities[claims.SignInProvider]) {
				return next(ctx, req)
			}
			l.WarnContext(ctx, "sign_in_method_unconfirmed", append([]any{
				"uid_hash", logger.HashUID(claims.UID),
				"provider", claims.SignInProvider,
				"mode", string(effectiveMode),
			}, logger.TraceAttrs(ctx)...)...)
			if effectiveMode == SignInQuarantineEnforce {
				logger.SetRequestField(ctx, fieldSignInMethodQuarantined, true)
				return nil, apierr.ToConnect(apierr.New(
					connect.CodeFailedPrecondition,
					commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
					"sign in with a confirmed method to continue",
				))
			}
			return next(ctx, req)
		}
	}
	return connect.UnaryInterceptorFunc(interceptor)
}
