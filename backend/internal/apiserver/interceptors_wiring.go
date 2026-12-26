package apiserver

import (
	"errors"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// interceptors_wiring.go builds the Connect interceptor chain every RPC runs (chain.go holds the order; chain_test.go
// pins it). Extracted from build (review 2026-12-09); the inputs and the order are unchanged.

// interceptorDeps is what the chain reads from the modules build has already wired.
type interceptorDeps struct {
	identitySvc      identity.Service
	identityCache    *identity.Cache
	actorAges        *accountAges
	featureFlags     *flags.Registry
	fsClient         *firestore.Client
	appCheckVerifier authn.AppCheckVerifier
	idVerifier       authn.IDTokenVerifier
	rlCfg            ratelimit.Config
	mediaMod         *mediaModule
}

// buildInterceptors returns the interceptor option for every Connect handler and bindDevPlus, which installs the dev
// Plus grant (BILLING_DEV_PLUS_UIDS) once billing is wired. Call bindDevPlus before serving, never while serving.
func buildInterceptors(cfg config.Config, log *slog.Logger, d interceptorDeps) (interceptors connect.Option, bindDevPlus func(func(uid string) bool), err error) {
	identitySvc, identityCache, actorAges, featureFlags := d.identitySvc, d.identityCache, d.actorAges, d.featureFlags
	fsClient, appCheckVerifier, idVerifier, rlCfg, mediaMod := d.fsClient, d.appCheckVerifier, d.idVerifier, d.rlCfg, d.mediaMod

	accountStatusProvider := accountStatusAdapter{svc: identitySvc, peek: identityCache.GetProfile, ages: actorAges}
	profileExempt := profileExemptProcedures()

	// M1: rate limit (and degraded mode, also a free in-memory check) now run *before* account status.
	// Previously account status ran first, so a caller who never completes sign-up (no users/{uid}) could
	// call any non-exempt RPC as many times as it wanted â€” each rejected with PROFILE_REQUIRED â€” without
	// ever tripping the per-uid/per-IP limiter, because AccountStatusInterceptor returned before
	// ratelimit.Interceptor got a chance to run at all. Moving the free checks first means every call is
	// rate-limited regardless of how it's ultimately rejected, and identity.Cache's ~10s negative "no
	// profile" cache (service.go getProfileCached) keeps the *cost* of the calls that do get through low.
	// N5: logging now runs *before* (outside) recover, not after, so a panicking request still gets its one
	// log line and trace field instead of the panic unwinding past Logging's post-call code entirely.
	// See pkg/platform/mw's package doc comment for the exact final order and the M3 fallback-reporting
	// rationale.
	// Public ids (FEATURE_PUBLIC_IDS): the edge translation runs innermost, after errorMapping, so its lookups sit
	// behind the rate limiter and account status and its errors are shaped and reported like a handler's. No
	// interceptor above it reads the request or response body. Plans are built on every start; a bad annotation
	// refuses to start.
	identityPublicIDs, ok := identitySvc.(identity.PublicIDs)
	if !ok {
		return nil, nil, errors.New("public ids: the identity service does not implement identity.PublicIDs")
	}
	publicIDs, err := publicIDsInterceptor(featureFlags, identityPublicIDs, time.Now)
	if err != nil {
		return nil, nil, err
	}
	// The session cut (security audit H2): identity's cached users/{uid}.sessionsValidAfter, enforced unless
	// device_sign_out is globally off (dropping one user from an allowlist must not reopen that user's thief).
	// identity.Service embeds SessionCuts, so this is checked at compile time (CR N4).
	var sessionCuts identity.SessionCuts = identitySvc
	signInBaselines, ok := identitySvc.(identity.SignInBaselineProvider)
	if !ok {
		return nil, nil, errors.New("sign-in quarantine: the identity service does not implement identity.SignInBaselineProvider")
	}
	// Revocation (auth audit P1-1/P1-2): VerifyIDToken never asks Firebase whether a token was revoked, so the
	// sensitive procedures re-check every call against Firebase Auth (fresh, fail closed), and AUTH_REVOCATION_CHECK=all
	// adds a cached check on every RPC. identity's service is the only holder of the Auth client (C2).
	tokenValidity, ok := identitySvc.(authn.TokenValidityProvider)
	if !ok {
		return nil, nil, errors.New("revocation check: the identity service does not implement authn.TokenValidityProvider")
	}
	revocation, err := authn.NewRevocationInterceptor(tokenValidity, revocationCheckedProcedures(),
		func() bool { return cfg.AuthRevocationCheck == config.AuthRevocationCheckAll }, maxCutToRevoke,
		revocationDeletionReplay())
	if err != nil {
		return nil, nil, err
	}
	// Verified ticks (FEATURE_VERIFIED_TICKS): identity's batched, 60 s cached users/{uid} read. The dev Plus grant
	// (BILLING_DEV_PLUS_UIDS) shows the blue tick too; billing is wired below, after the route table this chain feeds,
	// so the grant is bound late like subscriptionPostLimit (assigned before Build returns, never while serving).
	var devPlusGranted func(uid string) bool
	tickSource := identity.NewTickSource(identity.FirestoreTickGetter(fsClient), time.Now,
		func(uid string) bool { return devPlusGranted != nil && devPlusGranted(uid) })
	restrictionCache := moderation.NewRestrictionCache(moderation.NewFirestoreRepo(fsClient, nil), nil)
	chain := chainWithTicks(chainDeps{
		log: log, projectID: cfg.ProjectID,
		appCheck: appCheckVerifier, appCheckMode: authn.Mode(cfg.AppCheck),
		idVerifier:           idVerifier,
		profileExempt:        profileExempt,
		allowAnonymous:       cfg.AuthEmulator,
		sessionCuts:          sessionCuts,
		sessionCutOn:         sessionCutEnforced(featureFlags),
		signInBaselines:      signInBaselines,
		signInQuarantineOn:   func(uid string) bool { return featureFlags.Enabled(uid, identity.SignInQuarantineFlag) },
		signInQuarantineMode: identity.SignInQuarantineMode(cfg.SignInQuarantineMode),
		rateLimit:            rlCfg,
		degradedMode:         cfg.Degraded, media: mediaProcedures(), readonlyReads: readonlyReads(),
		accountStatus: accountStatusProvider, restricted: RestrictedAllowedProcedures(),
		suspended:      SuspendedAllowedProcedures(),
		recheckMissing: recheckMissingProcedures(),
		revocation:     revocation,
		restrictions:   restrictionsInterceptorWith(restrictionCache, time.Now, cfg.RestrictedBlocksEngagement),
		publicIDs:      publicIDs,
	}, ticksInterceptor(featureFlags, tickSource, log))
	if cfg.Env == "prod" || cfg.Env == "dev" {
		chain = append(chain, mediaMod.delivery.interceptor())
	}
	interceptors = connect.WithInterceptors(chain...)
	return interceptors, func(f func(uid string) bool) { devPlusGranted = f }, nil
}
