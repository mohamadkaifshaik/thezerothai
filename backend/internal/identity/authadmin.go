// authadmin.go is the one narrow Firebase Auth admin wrapper (IAM controls C1-C3). The runtime service
// account holds a custom role that can get, update (disable, revoke) and delete any Firebase Auth user, and IAM
// cannot scope that to one user. So the code confines it:
//
//   - C1: a mutation is only ever made for a uid whose own document, read fresh in this invocation, says it asked
//     for it. A deletionTarget exists only for a users/{uid} that is DELETING with deletionRequestedAt and job
//     state set (DeleteAccount, which acts on the caller's token uid and has no uid field, is the only writer of
//     that state); an exportTarget only for a PENDING exports doc (RequestAccountExport created it for the
//     caller). A message's uid is never trusted. Anything else is refused: no Auth call, ERROR auth_admin_refused.
//   - C1 amendment (M2, 2026-10-08): a signupTarget, built from the verified ID token's own uid only (never from
//     request data), authorizes one read-only `get` of the caller's own Auth record at the CreateProfile boundary,
//     and only when users/{uid} does not exist. It refuses a deleted or disabled Auth user.
//   - C1 amendment (H1, 2026-11-25): a sessionRevokeTarget authorizes one RevokeRefreshTokens of a uid whose
//     users/{uid}, read fresh in this invocation, carries a session cut (sessionsValidAfter) at or after the cut being
//     applied. Only SessionCuts.EndSessionsBefore writes that field (a REMOTE key-device removal of the caller's own
//     account, with a recent sign-in and device_sign_out on), so the document says the account asked for it. The
//     uid comes from the keys seam, which passes the caller's token uid, never request data. It never disables or
//     deletes: the deletion target is not widened.
//   - C2: this file is the only caller of AuthClient. Its five operations take only those target types, which
//     only this package can construct; no method takes a bare uid string. TestAuthAdminConfinement fails CI if
//     another package outside cmd/opsctl calls the Admin SDK's Auth methods.
//   - C3: one NOTICE line per operation (auth_admin_op, outcome, uid_hash, account_job, seq, actor, trace), never
//     a raw uid, email or provider data.
package identity

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	fbauth "firebase.google.com/go/v4/auth"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// Session-revoke C3 audit values (auth_admin_op, account_job, actor). Exported so apiserver can pin that keys'
// keys_session_revoke_capped WARN line stays in the same log-based metric family without keys importing identity.
const (
	AuditOpRevokeSessions = "revoke_sessions"
	AuditJobSessionCut    = "session_cut"
	AuditActorCaller      = "caller"
)

// Audit vocabulary (C3).
const (
	authOpDisableRevoke = "disable_revoke"
	authOpDelete        = "delete"
	authOpGet           = "get"
	// authOpRevokeSessions is the H1 revoke on a session cut (account_job session_cut, actor caller).
	authOpRevokeSessions = AuditOpRevokeSessions
	// authOpUnlinkMethod is the sign-in methods provider unlink (account_job sign_in_methods, actor caller).
	authOpUnlinkMethod = "unlink_method"
	jobSessionCut      = AuditJobSessionCut
	// jobSignInMethods is the C3 account_job value for ListSignInMethods, ConfirmSignInMethods, and RemoveSignInMethod.
	jobSignInMethods = "sign_in_methods"
	// jobRevocationCheck is the C3 job of the revocation check's Auth read (authn.RevocationInterceptor).
	jobRevocationCheck = "revocation_check"
	// jobBaselineBackfill and jobBaselineRebaseline are the C3 account_job values for sign-in baseline v2 ops.
	jobBaselineBackfill   = "baseline_backfill"
	jobBaselineRebaseline = "baseline_rebaseline"

	authOutcomeOK       = "ok"
	authOutcomeNotFound = "not_found"
	authOutcomeError    = "error"
	authOutcomeRefused  = "refused"
	// authOutcomeDisabled: the sign-up check found the Auth user present but disabled (suspended or mid-deletion).
	authOutcomeDisabled = "disabled"

	actorJob = "job"
	// actorCaller is the sign-up check: the authenticated caller's own request, not a job.
	actorCaller = AuditActorCaller
	// actorOperator is a founder-driven opsctl action (e.g., baseline rebaseline).
	actorOperator = "operator"

	// signupAuthTimeout bounds the one Auth lookup in CreateProfile (project rule: every outbound call has a deadline).
	signupAuthTimeout = 3 * time.Second
	// sessionRevokeTimeout bounds the one Auth call of a session revoke, inside the removal's RPC deadline.
	sessionRevokeTimeout = 3 * time.Second
	// signInMethodsAuthTimeout bounds each Auth Admin call in ListSignInMethods, ConfirmSignInMethods, and
	// RemoveSignInMethod (at most 3 calls x 2 s = 6 s, inside the 8 s RPC deadline).
	signInMethodsAuthTimeout = 2 * time.Second
	// deletionAuthCallTimeout bounds each Auth Admin call of the deletion chain (UpdateUser, RevokeRefreshTokens,
	// DeleteUser), so one hung call cannot eat a whole job slice (audit P1-3).
	deletionAuthCallTimeout = 5 * time.Second
	// revocationAuthTimeout bounds the one Auth read of a revocation check (sensitive procedures wait on it).
	revocationAuthTimeout = 2 * time.Second
	// deleteRequestAuthTimeout bounds the best-effort disable inside DeleteAccount (both calls together), so the RPC
	// stays inside its deadline when Auth is slow; the job's gated first delivery repeats the disable anyway.
	deleteRequestAuthTimeout = 3 * time.Second
	// baselineAuthTimeout bounds one Auth call in the baseline backfill (batch GetUsers) or operator rebaseline (GetUser).
	baselineAuthTimeout = 10 * time.Second
	// maxAuthGetUsersBatch is Firebase Admin SDK's GetUsers per-call limit.
	maxAuthGetUsersBatch = 100
)

// Sentinels of the sign-up check; the service maps them to Connect codes.
var (
	// errSignupRefused: the caller's Auth user is deleted or disabled, so no profile may be created.
	errSignupRefused = errors.New("identity: sign-up refused: auth user missing or disabled")
	// errSignupUnavailable: the Auth lookup failed (outage, timeout); fail closed, the client may retry.
	errSignupUnavailable = errors.New("identity: sign-up check unavailable")
)

// deletionTarget authorizes disableAndRevoke and deleteUser for one uid. Only newDeletionTarget builds it.
type deletionTarget struct {
	uid string
	seq int64
}

// exportTarget authorizes getUserRecord for one uid. Only newExportTarget builds it.
type exportTarget struct {
	uid string
}

// signupTarget authorizes checkSignup for one uid. Only newSignupTarget builds it, and its only caller passes the
// uid of the verified ID token (service.CreateProfile's uid argument comes from the token, never the request body).
type signupTarget struct {
	uid string
}

// sessionRevokeTarget authorizes revokeSessions for one uid. Only authAdmin.sessionRevokeTarget builds it.
type sessionRevokeTarget struct {
	uid string
}

// baselineBackfillTarget authorizes getUsersForBackfill for 1..100 uids whose users/{uid} exists and has no v2
// baseline. Only authAdmin.baselineBackfillTarget builds it (C1).
type baselineBackfillTarget struct {
	uids []string
}

// rebaselineTarget authorizes getUserForRebaseline for one uid whose users/{uid} exists. Only
// authAdmin.rebaselineTarget builds it (C1).
type rebaselineTarget struct {
	uid string
}

// signInMethodsTarget authorizes listMethods (read-only GetUser) for the authenticated caller's own token uid.
type signInMethodsTarget struct {
	uid string
}

// unlinkMethodTarget authorizes unlinkMethod (UpdateUser ProvidersToDelete) for the authenticated caller's own token uid
// and one specific provider id. Only authAdmin.unlinkMethodTarget builds it after all C1 checks pass.
type unlinkMethodTarget struct {
	uid        string
	providerID string
}

// revocationTarget authorizes tokenValidity (read-only GetUser) for the authenticated caller's own token uid. Only
// newRevocationTarget builds it.
type revocationTarget struct {
	uid string
}

// newRevocationTarget builds the target for the authenticated caller's own token uid (the revocation interceptor
// passes claims.UID, never a request field).
func newRevocationTarget(tokenUID string) revocationTarget { return revocationTarget{uid: tokenUID} }

// newSignInMethodsTarget builds the target for the authenticated caller's own token uid.
func newSignInMethodsTarget(tokenUID string) signInMethodsTarget {
	return signInMethodsTarget{uid: tokenUID}
}

// newSignupTarget builds the target for the authenticated caller's own token uid.
func newSignupTarget(tokenUID string) signupTarget { return signupTarget{uid: tokenUID} }

// accountRecord is the part of a Firebase Auth record the export's `account` section carries.
type accountRecord struct {
	Email                  string     `json:"email,omitempty"`
	EmailVerify            bool       `json:"emailVerified"`
	Providers              []string   `json:"providers"`
	SignInMethodsConfirmed []string   `json:"signInMethodsConfirmed,omitempty"`
	ConfirmedAt            *time.Time `json:"confirmedAt,omitempty"`
	CreatedAt              time.Time  `json:"createdAt,omitzero"`
	LastSignInAt           time.Time  `json:"lastSignInAt,omitzero"`
}

type authAdmin struct {
	client AuthClient
	batch  AuthBaselineClient
	log    *slog.Logger
	// notFound classifies "the Firebase Auth user does not exist"; fbauth.IsUserNotFound, replaced in tests (the
	// SDK's error type cannot be built outside the SDK).
	notFound func(error) bool
}

func newAuthAdmin(client AuthClient, log *slog.Logger) *authAdmin {
	return &authAdmin{client: client, log: orDefault(log), notFound: fbauth.IsUserNotFound}
}

func newBaselineAuthAdmin(client AuthBaselineClient, log *slog.Logger) *authAdmin {
	return &authAdmin{
		batch: client,
		log:   orDefault(log),
		notFound: func(err error) bool {
			return fbauth.IsUserNotFound(err) || errors.Is(err, ErrAuthUserNotFound)
		},
	}
}

// refuse logs the C1 refusal at ERROR (Error Reporting emails the founder at $0) and returns ErrAuthAdminRefused.
func (a *authAdmin) refuse(ctx context.Context, op, job, why, uid string, seq int64) error {
	return a.refuseAs(ctx, actorJob, op, job, why, uid, seq)
}

// refuseAs is refuse with the C3 actor named (the session revoke runs on the caller's own request, not a job).
func (a *authAdmin) refuseAs(ctx context.Context, actor, op, job, why, uid string, seq int64) error {
	err := fmt.Errorf("auth_admin_refused: %w: %s", ErrAuthAdminRefused, why)
	mw.ReportError(ctx, a.log.With(append([]any{
		"auth_admin_op", op, "outcome", authOutcomeRefused, "reason", why,
		"uid_hash", logger.HashUID(uid), "account_job", job, "seq", seq, "actor", actor,
	}, logger.TraceAttrs(ctx)...)...), "auth_admin_refused", err)
	return err
}

// sessionRevokeTarget applies C1 (H1 amendment) to a freshly read profile and the cut the caller is applying: the
// document must carry a session cut at or after it, and the cut asked must be at most MaxSessionRevokeCutAge old at now
// (a removal mark lives that long, so an older cut can only come from a bug). Zero state on any refusal. A document
// without a cut (cleared by `opsctl identity sessions clear-cut`) is still a refusal, logged at ERROR like every other,
// but also ErrNoSessionCut, so the removal can finish without the revoke.
func (a *authAdmin) sessionRevokeTarget(ctx context.Context, p Profile, cut, now time.Time) (sessionRevokeTarget, error) {
	refuse := func(why string) (sessionRevokeTarget, error) {
		return sessionRevokeTarget{}, a.refuseAs(ctx, actorCaller, authOpRevokeSessions, jobSessionCut, why, p.UserID, 0)
	}
	switch {
	case p.UserID == "":
		return refuse("no uid")
	case cut.IsZero():
		return refuse("no session cut asked")
	case cut.Before(now.Add(-MaxSessionRevokeCutAge)):
		return refuse("the session cut asked is older than a removal mark lives")
	case p.SessionsValidAfter.IsZero():
		_, err := refuse("the account has no session cut")
		return sessionRevokeTarget{}, fmt.Errorf("%w: %w", ErrNoSessionCut, err)
	case p.SessionsValidAfter.Before(cut):
		return refuse("the account's session cut is older than the one asked")
	}
	return sessionRevokeTarget{uid: p.UserID}, nil
}

// deletionTarget applies C1 to a freshly read profile. Zero state on any refusal.
func (a *authAdmin) deletionTarget(ctx context.Context, p Profile, seq int64) (deletionTarget, error) {
	switch {
	case p.UserID == "":
		return deletionTarget{}, a.refuse(ctx, authOpDisableRevoke, "delete", "no uid", "", seq)
	case p.Status != AccountStatusDeleting:
		return deletionTarget{}, a.refuse(ctx, authOpDisableRevoke, "delete", "account is not DELETING", p.UserID, seq)
	case p.DeletionRequestedAt.IsZero() || p.DeletionJob == nil:
		return deletionTarget{}, a.refuse(ctx, authOpDisableRevoke, "delete", "deletion was never requested through DeleteAccount", p.UserID, seq)
	}
	return deletionTarget{uid: p.UserID, seq: seq}, nil
}

// exportTarget applies C1 to a freshly read exports doc: it must be PENDING with a uid.
func (a *authAdmin) exportTarget(ctx context.Context, e ExportDoc) (exportTarget, error) {
	if e.UID == "" || e.Status != ExportPending {
		return exportTarget{}, a.refuse(ctx, authOpGet, "export", "export is not PENDING for a user", e.UID, 0)
	}
	return exportTarget{uid: e.UID}, nil
}

// audit writes the C3 line. job is "delete" or "export".
func (a *authAdmin) audit(ctx context.Context, op, outcome, job, uid string, seq int64) {
	a.log.Log(ctx, logger.LevelNotice, "auth_admin_op", append([]any{
		"auth_admin_op", op, "outcome", outcome, "uid_hash", logger.HashUID(uid),
		"account_job", job, "seq", seq, "actor", actorJob,
	}, logger.TraceAttrs(ctx)...)...)
}

// outcomeOf classifies an Auth call result: a user that is already gone is success for disable and delete.
func (a *authAdmin) outcomeOf(err error) string {
	switch {
	case err == nil:
		return authOutcomeOK
	case a.notFound(err):
		return authOutcomeNotFound
	default:
		return authOutcomeError
	}
}

// disableAndRevoke disables the Firebase Auth user and revokes its refresh tokens (two SDK calls, one audit line).
// A user that no longer exists counts as done. Idempotent; touches no Firestore. Each SDK call has its own
// deletionAuthCallTimeout deadline.
func (a *authAdmin) disableAndRevoke(ctx context.Context, t deletionTarget) error {
	disabled := true
	cctx, cancel := context.WithTimeout(ctx, deletionAuthCallTimeout)
	_, err := a.client.UpdateUser(cctx, t.uid, (&fbauth.UserToUpdate{}).Disabled(disabled))
	cancel()
	if err == nil {
		cctx, cancel = context.WithTimeout(ctx, deletionAuthCallTimeout)
		err = a.client.RevokeRefreshTokens(cctx, t.uid)
		cancel()
	}
	outcome := a.outcomeOf(err)
	a.audit(ctx, authOpDisableRevoke, outcome, "delete", t.uid, t.seq)
	if outcome == authOutcomeNotFound {
		return nil
	}
	if err != nil {
		return logger.RedactErr(fmt.Errorf("identity: disable auth user: %w", err), t.uid)
	}
	return nil
}

// deleteUser deletes the Firebase Auth user; one that no longer exists counts as done.
func (a *authAdmin) deleteUser(ctx context.Context, t deletionTarget) error {
	cctx, cancel := context.WithTimeout(ctx, deletionAuthCallTimeout)
	err := a.client.DeleteUser(cctx, t.uid)
	cancel()
	outcome := a.outcomeOf(err)
	a.audit(ctx, authOpDelete, outcome, "delete", t.uid, t.seq)
	if outcome == authOutcomeNotFound {
		return nil
	}
	if err != nil {
		return logger.RedactErr(fmt.Errorf("identity: delete auth user: %w", err), t.uid)
	}
	return nil
}

// revokeSessions revokes every refresh token of the uid (H1): Firebase then refuses to mint new ID tokens from any
// session that signed in before now, the caller's own included, and Identity Toolkit refuses older ID tokens for
// account changes such as linking a provider. ID tokens already minted keep passing VerifyIDToken (no revocation check
// outside the emulator) until they expire, at most 1 h; the session cut covers that window for our API. One Auth call,
// no Firestore, one C3 NOTICE line (op revoke_sessions, job session_cut, actor caller). A user that no longer exists
// counts as done. Idempotent in effect: a repeat only moves validSince forward.
func (a *authAdmin) revokeSessions(ctx context.Context, t sessionRevokeTarget) error {
	cctx, cancel := context.WithTimeout(ctx, sessionRevokeTimeout)
	defer cancel()
	err := a.client.RevokeRefreshTokens(cctx, t.uid)
	outcome := a.outcomeOf(err)
	a.auditRevoke(ctx, outcome, t.uid)
	if outcome == authOutcomeNotFound {
		return nil
	}
	if err != nil {
		return logger.RedactErr(fmt.Errorf("identity: revoke refresh tokens: %w", err), t.uid)
	}
	return nil
}

// auditRevoke writes the C3 line of a session revoke: op revoke_sessions, job session_cut, actor caller. RevokeSessionsAt
// also writes it (outcome not_found, no Auth call) for a uid without users/{uid}, so every call has exactly one line.
func (a *authAdmin) auditRevoke(ctx context.Context, outcome, uid string) {
	a.log.Log(ctx, logger.LevelNotice, "auth_admin_op", append([]any{
		"auth_admin_op", authOpRevokeSessions, "outcome", outcome, "uid_hash", logger.HashUID(uid),
		"account_job", jobSessionCut, "seq", int64(0), "actor", actorCaller,
	}, logger.TraceAttrs(ctx)...)...)
}

// getUserRecord reads the export's `account` section. A user that no longer exists yields an empty record.
func (a *authAdmin) getUserRecord(ctx context.Context, t exportTarget) (accountRecord, error) {
	rec, err := a.client.GetUser(ctx, t.uid)
	outcome := a.outcomeOf(err)
	a.audit(ctx, authOpGet, outcome, "export", t.uid, 0)
	if outcome == authOutcomeNotFound {
		return accountRecord{Providers: []string{}}, nil
	}
	if err != nil {
		return accountRecord{}, logger.RedactErr(fmt.Errorf("identity: get auth user: %w", err), t.uid)
	}
	out := accountRecord{Email: rec.Email, EmailVerify: rec.EmailVerified, Providers: []string{}}
	for _, p := range rec.ProviderUserInfo {
		if p != nil {
			out.Providers = append(out.Providers, p.ProviderID)
		}
	}
	if rec.UserMetadata != nil {
		if rec.UserMetadata.CreationTimestamp > 0 {
			out.CreatedAt = time.UnixMilli(rec.UserMetadata.CreationTimestamp).UTC()
		}
		if rec.UserMetadata.LastLogInTimestamp > 0 {
			out.LastSignInAt = time.UnixMilli(rec.UserMetadata.LastLogInTimestamp).UTC()
		}
	}
	return out, nil
}

// tokenValidity reads the caller's own Auth record for the revocation check (authn.RevocationInterceptor): the
// account's tokensValidAfter and whether the user is disabled. A user that no longer exists reads as disabled. 1 Auth
// read (revocationAuthTimeout), 0 Firestore ops, one C3 NOTICE line (op get, job revocation_check, actor caller,
// outcome ok|not_found|disabled|error). Any other failure is returned; the interceptor decides fail open or closed.
func (a *authAdmin) tokenValidity(ctx context.Context, t revocationTarget) (validAfter time.Time, disabled bool, err error) {
	if t.uid == "" {
		return time.Time{}, false, a.refuseAs(ctx, actorCaller, authOpGet, jobRevocationCheck, "no uid", "", 0)
	}
	cctx, cancel := context.WithTimeout(ctx, revocationAuthTimeout)
	defer cancel()
	rec, err := a.client.GetUser(cctx, t.uid)
	outcome := a.outcomeOf(err)
	if outcome == authOutcomeOK && (rec == nil || rec.Disabled) {
		outcome = authOutcomeDisabled
	}
	a.auditAs(ctx, actorCaller, authOpGet, outcome, jobRevocationCheck, t.uid, 0)
	switch outcome {
	case authOutcomeOK:
		if rec.TokensValidAfterMillis > 0 {
			validAfter = time.UnixMilli(rec.TokensValidAfterMillis).UTC()
		}
		return validAfter, false, nil
	case authOutcomeNotFound, authOutcomeDisabled:
		return time.Time{}, true, nil
	default:
		return time.Time{}, false, logger.RedactErr(fmt.Errorf("identity: get auth user for revocation check: %w", err), t.uid)
	}
}

// checkSignup is the M2 CreateProfile-boundary check : the caller's verified ID token
// can outlive its Auth user (VerifyIDToken does not check revocation or deletion outside the emulator), so before a
// first profile is created the Auth record of the token's own uid must exist and be enabled. 1 Auth read, 0
// Firestore ops. Returns errSignupRefused for a deleted or disabled user and errSignupUnavailable for any other
// failure (fail closed). On success it also returns the sign-up identity baseline built from that same record. One C3 NOTICE line per call (op `get`, job `signup`, outcome ok|not_found|disabled|error).
func (a *authAdmin) checkSignup(ctx context.Context, t signupTarget) (*AuthBaseline, error) {
	if t.uid == "" {
		return nil, a.refuse(ctx, authOpGet, "signup", "no uid", "", 0)
	}
	ctx, cancel := context.WithTimeout(ctx, signupAuthTimeout)
	defer cancel()
	rec, err := a.client.GetUser(ctx, t.uid)
	outcome := a.outcomeOf(err)
	if outcome == authOutcomeOK && (rec == nil || rec.Disabled) {
		outcome = authOutcomeDisabled
	}
	a.log.Log(ctx, logger.LevelNotice, "auth_admin_op", append([]any{
		"auth_admin_op", authOpGet, "outcome", outcome, "uid_hash", logger.HashUID(t.uid),
		"account_job", "signup", "seq", int64(0), "actor", actorCaller,
	}, logger.TraceAttrs(ctx)...)...)
	switch outcome {
	case authOutcomeOK:
		// The record is already in hand: its federated provider subjects and password bit become the account's v2
		// sign-up baseline (auth_baseline.go) with no further read. No email is baselined.
		b := baselineFromRecord(rec)
		if claims, ok := authn.ClaimsFromContext(ctx); ok && claims.UID == t.uid && claims.SignInProvider == authn.SignInProviderPassword {
			b.Password = true
		}
		return b, nil
	case authOutcomeNotFound, authOutcomeDisabled:
		return nil, errSignupRefused
	default:
		return nil, fmt.Errorf("%w: %w", errSignupUnavailable, logger.RedactErr(fmt.Errorf("identity: get auth user for sign-up: %w", err), t.uid))
	}
}

// baselineBackfillTarget applies C1 for the sign-in baseline v2 backfill: 1..100 freshly-read rows where every
// users/{uid} exists and has no v2 baseline (absent or v1). Any violation is refused at ERROR with no Auth call.
func (a *authAdmin) baselineBackfillTarget(ctx context.Context, rows []AuthBaselineScanRow) (baselineBackfillTarget, error) {
	if len(rows) == 0 {
		return baselineBackfillTarget{}, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "empty batch", "", 0)
	}
	if len(rows) > maxAuthGetUsersBatch {
		return baselineBackfillTarget{}, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "batch exceeds 100 users", "", 0)
	}
	uids := make([]string, 0, len(rows))
	for _, r := range rows {
		switch {
		case r.UID == "":
			return baselineBackfillTarget{}, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "no uid", "", 0)
		case !r.Exists:
			return baselineBackfillTarget{}, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "users document does not exist", r.UID, 0)
		case r.Baseline.IsV2():
			return baselineBackfillTarget{}, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "users document already has v2 baseline", r.UID, 0)
		}
		uids = append(uids, r.UID)
	}
	return baselineBackfillTarget{uids: uids}, nil
}

// getUsersForBackfill fetches Firebase Auth records for a C1-authorized backfill batch (up to 100 UIDs per call)
// and emits one C3 NOTICE audit line per uid (auth_admin_op=get, account_job=baseline_backfill, actor=job, uid_hash).
// Missing Auth users are omitted from the returned map and audited as not_found (not an error).
func (a *authAdmin) getUsersForBackfill(ctx context.Context, t baselineBackfillTarget) (map[string]*fbauth.UserRecord, error) {
	if a.batch == nil {
		return nil, errors.New("identity: baseline backfill: no auth client configured")
	}
	if len(t.uids) == 0 || len(t.uids) > maxAuthGetUsersBatch {
		return nil, a.refuseAs(ctx, actorJob, authOpGet, jobBaselineBackfill, "invalid backfill target", "", 0)
	}
	ids := make([]fbauth.UserIdentifier, len(t.uids))
	for i, uid := range t.uids {
		ids[i] = fbauth.UIDIdentifier{UID: uid}
	}
	cctx, cancel := context.WithTimeout(ctx, baselineAuthTimeout)
	defer cancel()
	res, err := a.batch.GetUsers(cctx, ids)
	if err != nil {
		for _, uid := range t.uids {
			a.auditAs(ctx, actorJob, authOpGet, authOutcomeError, jobBaselineBackfill, uid, 0)
		}
		return nil, logger.RedactErr(fmt.Errorf("identity: get auth users for backfill: %w", err), t.uids...)
	}
	found := make(map[string]*fbauth.UserRecord, len(t.uids))
	if res != nil {
		for _, u := range res.Users {
			if u != nil && u.UID != "" {
				found[u.UID] = u
			}
		}
	}
	for _, uid := range t.uids {
		outcome := authOutcomeNotFound
		if _, ok := found[uid]; ok {
			outcome = authOutcomeOK
		}
		a.auditAs(ctx, actorJob, authOpGet, outcome, jobBaselineBackfill, uid, 0)
	}
	return found, nil
}

// rebaselineTarget applies C1 for an operator rebaseline: the freshly-read profile must exist (non-empty uid).
func (a *authAdmin) rebaselineTarget(ctx context.Context, p Profile) (rebaselineTarget, error) {
	if p.UserID == "" {
		return rebaselineTarget{}, a.refuseAs(ctx, actorOperator, authOpGet, jobBaselineRebaseline, "no uid", "", 0)
	}
	return rebaselineTarget{uid: p.UserID}, nil
}

// getUserForRebaseline fetches one Firebase Auth record for an operator rebaseline and emits one C3 NOTICE audit line
// (auth_admin_op=get, account_job=baseline_rebaseline, actor=operator, uid_hash).
func (a *authAdmin) getUserForRebaseline(ctx context.Context, t rebaselineTarget) (*fbauth.UserRecord, error) {
	if a.batch == nil {
		return nil, errors.New("identity: rebaseline: no auth client configured")
	}
	if t.uid == "" {
		return nil, a.refuseAs(ctx, actorOperator, authOpGet, jobBaselineRebaseline, "no uid", "", 0)
	}
	cctx, cancel := context.WithTimeout(ctx, baselineAuthTimeout)
	defer cancel()
	rec, err := a.batch.GetUser(cctx, t.uid)
	outcome := a.outcomeOf(err)
	a.auditAs(ctx, actorOperator, authOpGet, outcome, jobBaselineRebaseline, t.uid, 0)
	switch outcome {
	case authOutcomeOK:
		return rec, nil
	case authOutcomeNotFound:
		return nil, ErrAuthUserNotFound
	default:
		code := status.Code(err)
		if code == codes.Unknown {
			switch {
			case errors.Is(err, context.Canceled):
				code = codes.Canceled
			case errors.Is(err, context.DeadlineExceeded):
				code = codes.DeadlineExceeded
			default:
				code = codes.Unavailable
			}
		}
		return nil, status.Error(code, "identity: rebaseline auth get user")
	}
}

// auditAs writes the C3 NOTICE line with an explicit actor (job, caller, operator).
func (a *authAdmin) auditAs(ctx context.Context, actor, op, outcome, job, uid string, seq int64) {
	a.log.Log(ctx, logger.LevelNotice, "auth_admin_op", append([]any{
		"auth_admin_op", op, "outcome", outcome, "uid_hash", logger.HashUID(uid),
		"account_job", job, "seq", seq, "actor", actor,
	}, logger.TraceAttrs(ctx)...)...)
}

// listMethods fetches the authenticated caller's own Firebase Auth record (2 s timeout, actor caller, C3 NOTICE line,
// no raw uid/email/subject in logs). Used by ListSignInMethods, ConfirmSignInMethods, and RemoveSignInMethod.
func (a *authAdmin) listMethods(ctx context.Context, t signInMethodsTarget) (*fbauth.UserRecord, error) {
	if t.uid == "" {
		return nil, a.refuseAs(ctx, actorCaller, authOpGet, jobSignInMethods, "no uid", "", 0)
	}
	cctx, cancel := context.WithTimeout(ctx, signInMethodsAuthTimeout)
	defer cancel()
	rec, err := a.client.GetUser(cctx, t.uid)
	outcome := a.outcomeOf(err)
	a.auditAs(ctx, actorCaller, authOpGet, outcome, jobSignInMethods, t.uid, 0)
	switch outcome {
	case authOutcomeOK:
		return rec, nil
	case authOutcomeNotFound:
		return nil, ErrAuthUserNotFound
	default:
		return nil, logger.RedactErr(fmt.Errorf("identity: get auth user for sign-in methods: %w", err), t.uid)
	}
}

// unlinkMethodTarget applies C1 for RemoveSignInMethod before any Auth mutation:
//   - non-empty token uid matching claims.UID;
//   - recent sign-in (reauthMaxAge at now);
//   - caller's signing method is confirmed in profile.AuthBaseline() (nil baseline fails open);
//   - methodRef is present among the account's allowed sign-in methods (google.com, apple.com, password);
//   - methodRef is not the method this session signed in with;
//   - at least one other allowed sign-in method remains after removing it.
//
// Any violation emits one C1/C3 refusal line (ERROR auth_admin_refused, no raw uid/email/subject) and returns
// ErrAuthAdminRefused.
func (a *authAdmin) unlinkMethodTarget(
	ctx context.Context,
	tokenUID string,
	claims authn.Claims,
	profile Profile,
	rec *fbauth.UserRecord,
	methodRef string,
	reauthMaxAge time.Duration,
	now time.Time,
) (unlinkMethodTarget, error) {
	refuse := func(why string) (unlinkMethodTarget, error) {
		return unlinkMethodTarget{}, a.refuseAs(ctx, actorCaller, authOpUnlinkMethod, jobSignInMethods, why, tokenUID, 0)
	}
	if tokenUID == "" || claims.UID != tokenUID {
		return refuse("token uid mismatch")
	}
	if !authn.IsRecentSignIn(ctx, reauthMaxAge, now) {
		return refuse("sign-in is not recent")
	}
	if !isCallerMethodConfirmed(profile.AuthBaseline(), claims) {
		return refuse("caller sign-in method is not confirmed")
	}
	if rec == nil || methodRef == "" {
		return refuse("missing auth record or method_ref")
	}
	allowed := allowedMethodsFromRecord(rec)
	var target *fbauth.UserInfo
	for _, info := range allowed {
		if MethodRef(info.ProviderID, info.UID) == methodRef {
			target = info
			break
		}
	}
	if target == nil {
		return refuse("method_ref is not linked to account")
	}
	if isCurrentProviderInfo(claims, target) {
		return refuse("cannot remove current session sign-in method")
	}
	if len(allowed) <= 1 {
		return refuse("cannot remove last allowed sign-in method")
	}
	return unlinkMethodTarget{uid: tokenUID, providerID: target.ProviderID}, nil
}

// unlinkMethod removes one provider from the caller's Firebase Auth record via UpdateUser(ProvidersToDelete) (2 s
// timeout, actor caller, one C3 NOTICE line, no raw uid/email/subject in logs).
func (a *authAdmin) unlinkMethod(ctx context.Context, t unlinkMethodTarget) (*fbauth.UserRecord, error) {
	if t.uid == "" || !isAllowedSignInProvider(t.providerID) {
		return nil, a.refuseAs(ctx, actorCaller, authOpUnlinkMethod, jobSignInMethods, "invalid unlink target", t.uid, 0)
	}
	cctx, cancel := context.WithTimeout(ctx, signInMethodsAuthTimeout)
	defer cancel()
	rec, err := a.client.UpdateUser(cctx, t.uid, (&fbauth.UserToUpdate{}).ProvidersToDelete([]string{t.providerID}))
	outcome := a.outcomeOf(err)
	a.auditAs(ctx, actorCaller, authOpUnlinkMethod, outcome, jobSignInMethods, t.uid, 0)
	switch outcome {
	case authOutcomeOK:
		return rec, nil
	case authOutcomeNotFound:
		return nil, ErrAuthUserNotFound
	default:
		return nil, logger.RedactErr(fmt.Errorf("identity: unlink sign-in method: %w", err), t.uid)
	}
}

// isAllowedSignInProvider reports whether provider is one of the three sign-in methods Dzeroth's IdentityGate accepts.
func isAllowedSignInProvider(provider string) bool {
	return provider == authn.SignInProviderGoogle ||
		provider == authn.SignInProviderApple ||
		provider == authn.SignInProviderPassword
}

// allowedMethodsFromRecord extracts the allowed sign-in methods (google.com, apple.com, password) from rec,
// deduplicated by MethodRef in record order.
func allowedMethodsFromRecord(rec *fbauth.UserRecord) []*fbauth.UserInfo {
	if rec == nil {
		return nil
	}
	out := make([]*fbauth.UserInfo, 0, 3)
	seen := make([]string, 0, 3)
	for _, p := range rec.ProviderUserInfo {
		if p == nil || !isAllowedSignInProvider(p.ProviderID) {
			continue
		}
		ref := MethodRef(p.ProviderID, p.UID)
		if ref == "" || slices.Contains(seen, ref) {
			continue
		}
		seen = append(seen, ref)
		out = append(out, p)
	}
	return out
}

// isCurrentProviderInfo reports whether info is the sign-in method that authenticated claims.
func isCurrentProviderInfo(claims authn.Claims, info *fbauth.UserInfo) bool {
	if info == nil || info.ProviderID == "" || info.ProviderID != claims.SignInProvider {
		return false
	}
	if info.ProviderID == authn.SignInProviderPassword {
		return true
	}
	subs := claims.Identities[info.ProviderID]
	if len(subs) == 0 {
		return true
	}
	return slices.Contains(subs, info.UID)
}

// isCallerMethodConfirmed reports whether the session's signing method is trusted by baseline.
// An absent (nil) baseline fails open (pre-#700 account not yet backfilled).
func isCallerMethodConfirmed(b *AuthBaseline, claims authn.Claims) bool {
	if b == nil {
		return true
	}
	return b.TrustsMethod(claims.SignInProvider, claims.Identities[claims.SignInProvider])
}
