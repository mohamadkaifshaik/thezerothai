package identity

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Reasons of EndOtherSessions, the `reason` field of its audit line.
const (
	EndSessionsReasonUnspecified     = "unspecified"
	EndSessionsReasonPasswordChanged = "password_changed"
	EndSessionsReasonUserRequested   = "user_requested"
)

// AuditEventSessionsEnded is the auth_event value of EndOtherSessions' audit line.
const AuditEventSessionsEnded = "sessions_ended"

// DeviceSignOutFlag is the wire name of FEATURE_DEVICE_SIGN_OUT (keys.DeviceSignOutFlag; identity cannot import keys).
// It gates EndOtherSessions.
const DeviceSignOutFlag = "device_sign_out"

// SessionEnder ends the caller's other sessions (EndOtherSessions). *service implements it.
type SessionEnder interface {
	// EndOtherSessions advances uid's session cut to max(stored, authTime) and returns the cut now stored. reason is
	// one of the EndSessionsReason* values and is only logged.
	EndOtherSessions(ctx context.Context, uid string, authTime time.Time, reason string) (time.Time, error)
}

var _ SessionEnder = (*service)(nil)

// EndOtherSessions implements SessionEnder: one EndSessionsBefore transaction, then one NOTICE audit line
// (auth_event=sessions_ended, uid_hash, reason, wrote), then the ended sessions' push registrations are dropped (again on
// a repeat: a failed drop answers an error the app sends again). No refresh-token revoke (see the RPC's contract). A missing
// profile is NOT_FOUND: there is no session cut to write and no API session to end.
func (s *service) EndOtherSessions(ctx context.Context, uid string, authTime time.Time, reason string) (time.Time, error) {
	if authTime.IsZero() {
		return time.Time{}, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED,
			"please sign in again to continue")
	}
	p, wrote, err := s.repo.EndSessionsBefore(ctx, uid, authTime.UTC())
	// Dropped whatever the outcome, as EndSessionsBefore does: never answer from a stale copy of the cut.
	s.cache.InvalidateProfile(uid)
	switch {
	case errors.Is(err, ErrNotFound):
		return time.Time{}, notFoundErr()
	case err != nil:
		return time.Time{}, logger.RedactErr(fmt.Errorf("identity: end other sessions: %w", err), uid)
	}
	s.auditLog().Log(ctx, logger.LevelNotice, "auth_event", append([]any{
		"auth_event", AuditEventSessionsEnded, "uid_hash", logger.HashUID(uid), "reason", reason, "wrote", wrote,
	}, logger.TraceAttrs(ctx)...)...)
	if err := s.dropPushBefore(ctx, uid, p.SessionsValidAfter); err != nil {
		return time.Time{}, err
	}
	return p.SessionsValidAfter, nil
}

func endSessionsReason(r identityv1.EndSessionsReason) string {
	switch r {
	case identityv1.EndSessionsReason_END_SESSIONS_REASON_PASSWORD_CHANGED:
		return EndSessionsReasonPasswordChanged
	case identityv1.EndSessionsReason_END_SESSIONS_REASON_USER_REQUESTED:
		return EndSessionsReasonUserRequested
	default:
		return EndSessionsReasonUnspecified
	}
}

// WithSessionEnder overrides the SessionEnder behind EndOtherSessions (tests). NewServer defaults it to the Service
// when that implements it.
func WithSessionEnder(e SessionEnder) ServerOption {
	return func(s *Server) { s.sessionEnder = e }
}

// EndOtherSessions ends every session of the caller's account that signed in before this one. The token's own
// auth_time is the cut, so this session is kept. Needs a recent sign-in; authn.RevocationInterceptor also checks
// (fresh) that this token was not revoked since it was minted.
func (s *Server) EndOtherSessions(ctx context.Context, req *connect.Request[identityv1.EndOtherSessionsRequest]) (*connect.Response[identityv1.EndOtherSessionsResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	// The cut it writes is enforced only under device_sign_out (SessionCutInterceptor), so the RPC rides that flag
	// rather than a new one: off, the app keeps its client-only sign-out.
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, DeviceSignOutFlag); err != nil {
		return nil, flags.DisabledError().WithMeta("feature", DeviceSignOutFlag)
	}
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	if s.sessionEnder == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errors.New("identity: EndOtherSessions is not wired"))
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	cut, err := s.sessionEnder.EndOtherSessions(ctx, uid, claims.AuthTime, endSessionsReason(req.Msg.GetReason()))
	if err != nil {
		return nil, err
	}
	resp := &identityv1.EndOtherSessionsResponse{}
	if !cut.IsZero() {
		resp.SessionsValidAfter = timestamppb.New(cut)
	}
	return connect.NewResponse(resp), nil
}

// auditLog is the logger of identity's auth audit lines: the Auth admin's (apiserver passes the request logger) or
// slog.Default in rigs without one.
func (s *service) auditLog() *slog.Logger {
	if s.signup != nil && s.signup.log != nil {
		return s.signup.log
	}
	return slog.Default()
}
