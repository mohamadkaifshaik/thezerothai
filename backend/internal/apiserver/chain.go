package apiserver

import (
	"log/slog"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// chainDeps is everything the Connect interceptor chain is built from (chainInterceptors).
type chainDeps struct {
	log            *slog.Logger
	projectID      string
	appCheck       authn.AppCheckVerifier
	appCheckMode   authn.Mode
	idVerifier     authn.IDTokenVerifier
	profileExempt  map[string]struct{}
	allowAnonymous bool
	// sessionCuts and sessionCutOn feed authn.SessionCutInterceptor: identity's cached cut and "device_sign_out is not
	// globally off" (asked per request).
	sessionCuts  authn.SessionCutProvider
	sessionCutOn func() bool
	// signInBaselines, signInQuarantineOn, and signInQuarantineMode feed identity.SignInMethodInterceptor right after
	// SessionCutInterceptor and before the rate limiter (0 extra reads: reuses the cached profile).
	signInBaselines      identity.SignInBaselineProvider
	signInQuarantineOn   func(uid string) bool
	signInQuarantineMode identity.SignInQuarantineMode
	rateLimit            ratelimit.Config
	degradedMode         config.DegradedMode
	media                degraded.ProcedureSet
	readonlyReads        []string
	accountStatus        authn.AccountStatusProvider
	restricted           []string
	suspended            []string
	// recheckMissing names the procedures that look again, without the short negative cache, before answering
	// PROFILE_REQUIRED (authn.RecheckWhenMissing; GetMe, onboarding audit P1-1).
	recheckMissing []string
	// restrictions is the moderation restriction check (restrictions_interceptor.go), right after account status.
	// revocation is authn.NewRevocationInterceptor over identity's TokenValidity (revocationCheckedProcedures always,
	// every RPC when AUTH_REVOCATION_CHECK=all). After the rate limit, so a flood is limited before it can cause Auth
	// reads; before account status, so a revoked session learns SESSION_ENDED rather than a status answer.
	revocation   connect.Interceptor
	restrictions connect.Interceptor
	publicIDs    connect.Interceptor
}

// sessionCutEnforced is the enforcement switch of the session cut: on unless device_sign_out is GLOBALLY off. Never "on
// for the caller": dropping a user from the allowlist (or a percent change) must not reopen that user's cut thief, and
// globally off is the emergency lever if the check locks people out.
func sessionCutEnforced(fl interface{ GloballyOff(name string) bool }) func() bool {
	return func() bool { return !fl.GloballyOff(keys.DeviceSignOutFlag) }
}

// rpcDeadline bounds every RPC: as long as the longest handler deadline, and inside Cloud Run's 30 s request timeout and
// the app's own 30 s for reads.
const rpcDeadline = 25 * time.Second

// chainInterceptors is the Connect interceptor chain in order (outermost first). It is a function of its inputs alone so
// the chain-order test (chain_test.go) runs exactly what Build wires.
//
// The session cut (authn.SessionCutInterceptor, security audit H2) runs after the 0-read verified-identity gate and
// BEFORE the rate limiter: a session refused with SESSION_ENDED draws on no per-minute bucket and no daily cap (notably
// messages_commits_daily), so a cut thief cannot keep using up the honest user's caps. Its lookup is the identity profile
// cache account status uses (60 s, 10 s negative), so the read only moves earlier in the chain; it is not added. While
// device_sign_out is globally off it reads nothing.
func chainInterceptors(d chainDeps) []connect.Interceptor {
	return []connect.Interceptor{
		mw.Logging(d.log, d.projectID),
		mw.Recover(d.log),
		mw.Deadline(rpcDeadline),
		// The app version floor's stamp (plan 6 section 3.1): parses x-dz-client into the context for GetMe and the
		// messaging and keys guards. One header read, no I/O, never refuses; not a security control. A call the floor
		// refuses (in the handler) has already been charged by the rate limiter, like a flag-off refusal; no idempotency
		// record is taken.
		clientinfo.Interceptor(),
		authn.AppCheckInterceptor(d.appCheck, d.appCheckMode),
		authn.IDTokenInterceptor(d.idVerifier),
		// 0-read verified-identity gate (sign-in provider allowlist). Callers outside it never
		// reach the rate limiter, so a minted uid creates no limiter key and no Firestore read. Anonymous passes
		// only against the Auth emulator.
		authn.VerifiedIdentityInterceptor(d.profileExempt, d.allowAnonymous),
		authn.SessionCutInterceptor(d.sessionCuts, d.sessionCutOn),
		identity.SignInMethodInterceptor(d.signInBaselines, d.signInQuarantineOn, d.signInQuarantineMode, d.log),
		ratelimit.Interceptor(d.rateLimit),
		d.revocation,
		// One PII-safe auth_event=session_started line per new sign-in per instance (auth audit P2-5), after every check
		// that can refuse the session.
		authn.SessionAuditInterceptor(d.log),
		degraded.Interceptor(d.degradedMode, d.media, d.readonlyReads...),
		authn.AccountStatusInterceptor(d.accountStatus, d.profileExempt, authn.AllowRestricted(d.restricted...),
			authn.AllowSuspended(d.suspended...),
			authn.RecheckWhenMissing(d.recheckMissing...)),
		d.restrictions,
		mw.ErrorMapping(d.log),
		d.publicIDs,
	}
}
