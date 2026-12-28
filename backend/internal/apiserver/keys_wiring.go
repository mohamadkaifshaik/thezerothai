// keys_wiring.go builds the key directory (internal/keys): the service on the one repository Build also registers the
// lifecycle with, the messaging send rules behind keys.Permission, and the KeyService handler. FEATURE_E2EE_DM is checked
// by the handler per RPC class (keys/server.go); the target's own flag by the service.
package apiserver

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"connectrpc.com/connect"
	keysv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1/keysv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// The push seam is filled by the notifications repository, and its stage errors give keys' WARN a fixed reason
// (matched by shape: neither module imports the other).
var (
	_ keys.PushRegistrations = (*notifications.FirestoreRepo)(nil)
	_ keys.PushDropReasoner  = (*notifications.DropError)(nil)
)

// freshSessionCuts answers notifications.FreshSessionCuts from an uncached read of users/{uid} (identity's repository,
// never the 60 s profile cache): RegisterPushDevice's session-cut check, once per app start per device. A missing
// profile is no cut. A session that was ended on its own (identity.EndSession) is before a cut one second after it, so an
// ended phone cannot register for push again while another instance still serves it from the cache.
type freshSessionCuts struct {
	repo interface {
		GetProfile(ctx context.Context, uid string) (identity.Profile, error)
	}
}

var _ notifications.FreshSessionCuts = freshSessionCuts{}

func (f freshSessionCuts) FreshSessionsValidAfter(ctx context.Context, uid string) (time.Time, error) {
	p, err := f.repo.GetProfile(ctx, uid)
	switch {
	case errors.Is(err, identity.ErrNotFound):
		return time.Time{}, nil
	case err != nil:
		return time.Time{}, fmt.Errorf("session cut: %w", err)
	}
	if claims, ok := authn.ClaimsFromContext(ctx); ok && p.SessionEnded(claims.AuthTime) {
		return claims.AuthTime.Add(time.Second), nil
	}
	return p.SessionsValidAfter, nil
}

// keysModule is what Build needs of keys: the service and the handler (the lifecycle uses the repository directly).
type keysModule struct {
	svc    keys.Service
	server *keys.Server
}

// newKeysModule wires keys on the given repository (the same instance lifecycle.RegisterKeysLifecycle received, never a second
// one), the flag registry (handler gates and the target's flag), the messaging permission and the per-(caller, target)
// claim cap (KEYS_CLAIMS_PER_TARGET_PER_DAY, drawn on by the service; required, so a missed wire-up fails Build).
//
// convID is messaging.ConversationID, injected so keys never imports messaging (ClaimKeyPackagesResponse.conversation_id);
// required, like the cap.
//
// reauthMaxAge is config.AccountDeleteReauthMaxAge (ACCOUNT_DELETE_REAUTH_MAX_AGE, validated in (0, 10m]): the recent
// sign-in a REMOTE RemoveKeyDevice of an id not yet marked needs. Required: zero would refuse every REMOTE removal.
//
// push is notifications' push registrations (keys.PushRegistrations, the notifications repository), dropped by a REMOTE
// removal that carries a session cut (lane D PR 5); required, like the session cutter.
//
// groups is messaging's group devices (keys.GroupDevices, the messaging repository): every removal takes the device out
// of the caller's encrypted groups before deleting it (audit P0, PR 1.2); required, like push.
//
// sessions is identity's session cut and its refresh-token revoke (security audit H1), one value (Build passes
// newIdentityKeysSessions): a REMOTE removal writes the cut, then revokes. One value, so the revoke can never be wired
// to a different identity than the cut.
//
// revokeCap is the per-uid daily backstop on that revoke (KEYS_SESSION_REVOKES_PER_DAY, default 50; H1 review L6, fix
// round 2; Build passes keysRevokeCap). Nil turns the backstop off (the env var at 0; keys' per-(uid, cut) cap of 3
// always applies), so unlike the claim cap it is not required.
//
// serverOpts configure the handler (Build passes the app version floor, keys.WithClientFloor).
func newKeysModule(repo keys.Repo, fc keys.FlagChecker, perm messaging.Permission, convID func(a, b string) string, claimCaps keys.ClaimCaps, chargeLookups func(context.Context, string, int) error, reauthMaxAge time.Duration, sessions sessionCutRevoker, revokeCap *ratelimit.DailyCap, push keys.PushRegistrations, groups keys.GroupDevices, log *slog.Logger, serverOpts ...keys.ServerOption) (keysModule, error) {
	if repo == nil || perm == nil || convID == nil || claimCaps.Others == nil || claimCaps.Own == nil || chargeLookups == nil || sessions == nil || push == nil || groups == nil {
		return keysModule{}, errors.New("keys: missing repository, permission, conversation id function, claim cap, lookup cap, session cutter, push registrations or group devices")
	}
	if reauthMaxAge <= 0 {
		return keysModule{}, errors.New("keys: missing reauth max age")
	}
	svc := keys.New(keys.Deps{Repo: repo, Permission: keysPermission{m: perm}, Flags: fc, ClaimCaps: claimCaps, ChargeLookups: chargeLookups,
		ConversationID: convID, Log: log, ReauthMaxAge: reauthMaxAge, Sessions: sessions, Revoke: sessions, RevokeCap: revokeCap, Push: push, Groups: groups, SignInTrust: sessions})
	return keysModule{svc: svc, server: keys.NewServer(fc, svc, serverOpts...)}, nil
}

// keysRevokeCap builds the per-uid daily backstop on a REMOTE removal's refresh-token revoke from
// KEYS_SESSION_REVOKES_PER_DAY (config.RateLimitConfig.KeysSessionRevokesPerDay): nil (backstop off) at 0, so the
// lever never becomes ratelimit.NewDailyCap's clamp to 1.
func keysRevokeCap(perDay int64) *ratelimit.DailyCap {
	if perDay <= 0 {
		return nil
	}
	return ratelimit.NewDailyCap(perDay)
}

// sessionCutRevoker is what keys needs from identity: the cut write, the H1 revoke, and the sign-in method trust check.
type sessionCutRevoker interface {
	keys.SessionCutter
	keys.SessionRevoker
	keys.SignInTrust
}

// identityKeysSessions is keys' view of identity's session cut (identity.SessionCuts), refresh-token revoke
// (identity.SessionRevokes), and sign-in method trust check (identity.SignInTrust). This file is the only place
// outside identity that holds an identity.SessionRevokes (TestSessionRevokes_OnlyKeysWiring) or identity.SignInTrust
// (TestSignInTrust_OnlyKeysWiring): neither is on identity.Service, so no other module can reach them.
// It maps identity.ErrNoSessionCut to keys.ErrNoCutToRevoke (the removal finishes without the revoke) and every other
// identity.ErrAuthAdminRefused to keys.ErrRevokeRefused (no inline retry, so one C1 ERROR line per attempt); keys never
// imports identity.
type identityKeysSessions struct {
	cuts           identity.SessionCuts
	revokes        identity.SessionRevokes
	trust          identity.SignInTrust
	quarantineOn   func(uid string) bool
	quarantineMode identity.SignInQuarantineMode
	log            *slog.Logger
}

var _ sessionCutRevoker = identityKeysSessions{}

// newIdentityKeysSessions builds the seam from the identity service; it fails when the service has no revoke or sign-in trust.
func newIdentityKeysSessions(svc identity.Service, fc interface{ Enabled(uid, name string) bool }, mode identity.SignInQuarantineMode, log *slog.Logger) (identityKeysSessions, error) {
	revokes, ok := svc.(identity.SessionRevokes)
	if svc == nil || !ok {
		return identityKeysSessions{}, errors.New("keys: the identity service does not implement identity.SessionRevokes")
	}
	trust, ok := svc.(identity.SignInTrust)
	if !ok {
		return identityKeysSessions{}, errors.New("keys: the identity service does not implement identity.SignInTrust")
	}
	var qOn func(string) bool
	if fc != nil {
		qOn = func(uid string) bool { return fc.Enabled(uid, identity.SignInQuarantineFlag) }
	}
	return identityKeysSessions{cuts: svc, revokes: revokes, trust: trust, quarantineOn: qOn, quarantineMode: mode, log: log}, nil
}

func (s identityKeysSessions) EndSessionsBefore(ctx context.Context, uid string, t time.Time) error {
	return s.cuts.EndSessionsBefore(ctx, uid, t)
}

func (s identityKeysSessions) RevokeSessionsAt(ctx context.Context, uid string, cut time.Time) error {
	err := s.revokes.RevokeSessionsAt(ctx, uid, cut)
	switch {
	case errors.Is(err, identity.ErrNoSessionCut): // checked first: a cleared cut is also ErrAuthAdminRefused
		return fmt.Errorf("%w: %w", keys.ErrNoCutToRevoke, err)
	case errors.Is(err, identity.ErrAuthAdminRefused):
		return fmt.Errorf("%w: %w", keys.ErrRevokeRefused, err)
	}
	return err
}

func (s identityKeysSessions) SignInMethodTrusted(ctx context.Context) (bool, error) {
	if s.trust == nil || s.quarantineOn == nil {
		return true, nil
	}
	claims, ok := authn.ClaimsFromContext(ctx)
	if !ok || claims.UID == "" {
		return false, nil
	}
	if !s.quarantineOn(claims.UID) {
		return true, nil
	}
	trusted, err := s.trust.SignInMethodTrusted(ctx)
	if err != nil || trusted {
		return trusted, err
	}
	log := s.log
	if log == nil {
		log = slog.Default()
	}
	effectiveMode := identity.SignInQuarantineMonitor
	if s.quarantineMode == identity.SignInQuarantineEnforce {
		effectiveMode = identity.SignInQuarantineEnforce
	}
	log.WarnContext(ctx, "sign_in_method_unconfirmed", append([]any{
		"uid_hash", logger.HashUID(claims.UID),
		"provider", claims.SignInProvider,
		"mode", string(effectiveMode),
	}, logger.TraceAttrs(ctx)...)...)
	if effectiveMode == identity.SignInQuarantineEnforce {
		return false, nil
	}
	return true, nil
}

func keysLookupCap(established, newAccount int64, isNew func(string) bool) func(context.Context, string, int) error {
	cap := ratelimit.NewDailyCap(established)
	return func(ctx context.Context, uid string, targets int) error {
		limit := established
		if isNew(uid) {
			limit = newAccount
		}
		if !cap.AllowNUpTo(uid, int64(targets), limit) {
			return cap.ExceededError(ctx, "keys_device_lookups_daily")
		}
		return nil
	}
}

// keysPermission adapts messaging.Permission to keys.Permission: messaging's one refusal (messaging.ErrCannotMessage)
// becomes keys.ErrCannotMessage, which the keys service answers with its single CANNOT_MESSAGE. Every other error is a
// failure to decide and passes through as a plain wrapped error (keys seals it to a generic failure; messaging already
// hashed the uids out of its text).
type keysPermission struct{ m messaging.Permission }

var _ keys.Permission = keysPermission{}

func (p keysPermission) CanMessage(ctx context.Context, callerUID, targetUID string) error {
	err := p.m.CanMessage(ctx, callerUID, targetUID)
	switch {
	case err == nil:
		return nil
	case errors.Is(err, messaging.ErrCannotMessage):
		return keys.ErrCannotMessage
	}
	return fmt.Errorf("keys: messaging permission: %w", err)
}

// SharesEncryptedGroup forwards messaging's group rule (keys.GroupPermission): a messaging Permission without it
// shares no group.
func (p keysPermission) SharesEncryptedGroup(ctx context.Context, callerUID, targetUID, groupID string) (bool, error) {
	gp, ok := p.m.(messaging.GroupPermission)
	if !ok {
		return false, nil
	}
	shared, err := gp.SharesEncryptedGroup(ctx, callerUID, targetUID, groupID)
	if err != nil {
		return false, fmt.Errorf("keys: messaging shared group: %w", err)
	}
	return shared, nil
}

var _ keys.GroupPermission = keysPermission{}

// SharesEncryptedConversation (true only for an accepted MLS conversation) forwards unchanged; a failure is wrapped (messaging already hashed the uids and the
// conversation id out of its text), and is never turned into false.
func (p keysPermission) SharesEncryptedConversation(ctx context.Context, callerUID, targetUID string) (bool, error) {
	shared, err := p.m.SharesEncryptedConversation(ctx, callerUID, targetUID)
	if err != nil {
		return false, fmt.Errorf("keys: messaging shared conversation: %w", err)
	}
	return shared, nil
}

// keysDeps is what the KeyService reads from the modules build has already wired.
type keysDeps struct {
	keysRepo     *keys.FirestoreRepo
	messagingSvc messaging.Service
	identitySvc  identity.Service
	featureFlags *flags.Registry
	sharedCaps   ratelimit.SharedCounter
	isNewActor   func(uid string) bool
	notifRepo    *notifications.FirestoreRepo
	groupDevices keys.GroupDevices
	floors       clientinfo.Floors
	keyDevices   *lateKeyDevices
}

// registerKeys builds the keys module, binds messaging's late key-directory seam and mounts the KeyService.
// Extracted from build (review 2026-12-09); the caps and dependencies are unchanged.
func registerKeys(routes *routeTable, cfg config.Config, log *slog.Logger, d keysDeps) error {
	keysRepo, messagingSvc, identitySvc, featureFlags, sharedCaps := d.keysRepo, d.messagingSvc, d.identitySvc, d.featureFlags, d.sharedCaps
	isNewActor, notifRepo, floors, keyDevices := d.isNewActor, d.notifRepo, d.floors, d.keyDevices
	groupDevices := d.groupDevices

	// messaging.Permission). All six routes are mounted behind FEATURE_E2EE_DM (default off), so the interceptor chain
	// covers them; the handler runs the flag class per RPC.
	messagingPermission, ok := messagingSvc.(messaging.Permission)
	if !ok {
		return errors.New("messaging service does not implement Permission")
	}
	// ClaimKeyPackages is also capped per (caller, target) by the service itself (KEYS_CLAIMS_PER_TARGET_PER_DAY for another
	// person's devices, KEYS_OWN_CLAIMS_PER_DAY for the caller's own; one limit_name, keys_claims_per_target_daily): the
	// interceptor cannot see the target.
	keysClaimCaps := keys.ClaimCaps{
		Others: ratelimit.NewDailyCap(cfg.RateLimit.KeysClaimsPerTargetPerDay).WithShared(sharedCaps, keys.LimitClaimsPerTargetDaily),
		Own:    ratelimit.NewDailyCap(cfg.RateLimit.KeysOwnClaimsPerDay).WithShared(sharedCaps, keys.LimitClaimsPerTargetDaily),
	}
	lookupCap := keysLookupCap(cfg.RateLimit.KeysDeviceLookupsPerDay, cfg.RateLimit.KeysNewAccountDeviceLookupsPerDay, isNewActor)
	// A REMOTE removal with device_sign_out on for the remover writes the session cut through identity (keys.SessionCutter,
	// the same identity.SessionCuts the cut interceptor reads), then revokes the account's refresh tokens (security audit H1,
	// identity's revoke seam, reachable only through keys_wiring.go). With the cut done, it drops the account's push
	// registrations through the notifications repository (keys.PushRegistrations; keys never imports notifications).
	keysSessions, err := newIdentityKeysSessions(identitySvc, featureFlags, identity.SignInQuarantineMode(cfg.SignInQuarantineMode), log)
	if err != nil {
		return err
	}
	// The revoke is capped per (uid, cut) at keys.RevokesPerCutPerDay (3) and backed by a per-uid IST-day backstop
	// (KEYS_SESSION_REVOKES_PER_DAY, default 50, 0 = backstop off; H1 review L6, fix round 2). Over either cap the removal
	// succeeds, sweeps the device and is never replayed; the cut still guards our API, while pre-cut refresh tokens stay
	// valid at Firebase until an operator runs the manual revoke follow-up (WARN keys_session_revoke_capped).
	keysMod, err := newKeysModule(keysRepo, featureFlags, messagingPermission, messaging.ConversationID, keysClaimCaps, lookupCap, cfg.AccountDeleteReauthMaxAge, keysSessions, keysRevokeCap(cfg.RateLimit.KeysSessionRevokesPerDay), notifRepo, groupDevices, log, keys.WithClientFloor(floors))
	if err != nil {
		return err
	}
	keyDir, ok := keysMod.svc.(keys.DeviceDirectory)
	if !ok {
		return errors.New("keys service does not implement DeviceDirectory")
	}
	keyDevices.dir = keyDir
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return keysv1connect.NewKeyServiceHandler(keysMod.server, o...)
	})
	return nil
}
