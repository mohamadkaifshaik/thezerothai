package identity

import (
	"context"
	"errors"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
)

// Token validity cache: one entry per uid, so the every-call revocation check costs at most one Auth read per active
// user per TTL on each instance. Sensitive procedures never use it.
const (
	tokenValidityCacheSize = 10_000
	tokenValidityCacheTTL  = 60 * time.Second
)

type cachedAuthValidity struct {
	validAfter time.Time
	disabled   bool
}

var _ authn.TokenValidityProvider = (*service)(nil)

// ErrNoRevocationAuth: TokenValidity was called on a service built without the Auth client (unit rigs). The
// revocation interceptor treats it like any Auth failure.
var ErrNoRevocationAuth = errors.New("identity: token validity: no auth admin wired")

// TokenValidity implements authn.TokenValidityProvider for the caller's own uid (the interceptor passes claims.UID).
// It reads Firebase Auth first and the session cut second, so a cut written before a revoke is always seen with it.
//
//   - fresh: one Auth read (authadmin.go, C3 line) and one uncached users/{uid} read. A missing profile is no cut.
//     The profile is read even for a disabled user, for DeletionPending (a DeleteAccount replay after the job began).
//   - cached: the Auth part from a 60 s per-instance cache (filled by any read), the cut from the 60 s profile cache.
func (s *service) TokenValidity(ctx context.Context, uid string, fresh bool) (authn.TokenValidity, error) {
	if s.signup == nil {
		return authn.TokenValidity{}, ErrNoRevocationAuth
	}
	auth, ok := cachedAuthValidity{}, false
	if !fresh {
		auth, ok = s.authValidity().Get(uid)
	}
	if !ok {
		validAfter, disabled, err := s.signup.tokenValidity(ctx, newRevocationTarget(uid))
		if err != nil {
			return authn.TokenValidity{}, err
		}
		auth = cachedAuthValidity{validAfter: validAfter, disabled: disabled}
		s.authValidity().Set(uid, auth)
	}
	out := authn.TokenValidity{ValidAfter: auth.validAfter, Disabled: auth.disabled}
	if out.Disabled && !fresh {
		// Disabled is revoked whatever the profile says; only a fresh (sensitive) read needs DeletionPending.
		return out, nil
	}
	var (
		p   Profile
		err error
	)
	if fresh {
		p, err = s.repo.GetProfile(ctx, uid)
	} else {
		p, err = s.getProfileCached(ctx, uid)
	}
	switch {
	case err == nil:
		out.SessionsValidAfter = p.SessionsValidAfter
		out.DeletionPending = p.Status == AccountStatusDeleting
	case errors.Is(err, ErrNotFound) || isProfileNotFound(err):
	default:
		return authn.TokenValidity{}, err
	}
	return out, nil
}

// authValidity returns the lazily built per-instance cache.
func (s *service) authValidity() *cache.LRU[string, cachedAuthValidity] {
	s.authValidityOnce.Do(func() {
		s.authValidityCache = cache.New[string, cachedAuthValidity](tokenValidityCacheSize, tokenValidityCacheTTL)
	})
	return s.authValidityCache
}

// isProfileNotFound matches the NOT_FOUND apierr getProfileCached answers for a missing (or negatively cached) profile.
func isProfileNotFound(err error) bool {
	var ae *apierr.Error
	return errors.As(err, &ae) && ae.Code == connect.CodeNotFound
}
