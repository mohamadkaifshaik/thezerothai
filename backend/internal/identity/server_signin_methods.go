// server_signin_methods.go is the Connect handler for ListSignInMethods, ConfirmSignInMethods, and RemoveSignInMethod
// (behind FEATURE_SIGN_IN_METHODS).
package identity

import (
	"context"
	"errors"
	"strings"
	"unicode/utf8"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// WithSignInMethods overrides the SignInMethodsService used by the Connect handler (tests).
func WithSignInMethods(sm SignInMethodsService) ServerOption {
	return func(s *Server) { s.signInMethods = sm }
}

func (s *Server) guardSignInMethods(ctx context.Context) (string, error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return "", err
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, SignInMethodsFlag); err != nil {
		logger.SetRequestField(ctx, "feature", SignInMethodsFlag)
		return "", flags.DisabledError().WithMeta("feature", SignInMethodsFlag)
	}
	return uid, nil
}

// ListSignInMethods lists the caller's linked allowed sign-in methods and their confirmation state.
func (s *Server) ListSignInMethods(ctx context.Context, _ *connect.Request[identityv1.ListSignInMethodsRequest]) (*connect.Response[identityv1.ListSignInMethodsResponse], error) {
	uid, err := s.guardSignInMethods(ctx)
	if err != nil {
		return nil, err
	}
	if s.signInMethods == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errors.New("identity: ListSignInMethods is not wired"))
	}
	methods, err := s.signInMethods.ListSignInMethods(ctx, uid)
	if err != nil {
		return nil, err
	}
	// Linked emails are shown in full only after a recent sign-in (audit P3-4); otherwise they are masked, so a
	// stolen or long-lived token cannot read which addresses are linked. Confirm and Remove already need a recent
	// sign-in and return full emails.
	if !authn.IsRecentSignIn(ctx, s.reauthMaxAge, s.now()) {
		for i := range methods {
			methods[i].Email = maskEmail(methods[i].Email)
		}
	}
	return connect.NewResponse(&identityv1.ListSignInMethodsResponse{
		Methods:    toProtoSignInMethods(methods),
		NextCursor: "",
	}), nil
}

// ConfirmSignInMethods confirms the given linked methods in users/{uid}.authBaseline.
func (s *Server) ConfirmSignInMethods(ctx context.Context, req *connect.Request[identityv1.ConfirmSignInMethodsRequest]) (*connect.Response[identityv1.ConfirmSignInMethodsResponse], error) {
	uid, err := s.guardSignInMethods(ctx)
	if err != nil {
		return nil, err
	}
	if s.signInMethods == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errors.New("identity: ConfirmSignInMethods is not wired"))
	}
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	methods, err := s.signInMethods.ConfirmSignInMethods(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetMethodRefs())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.ConfirmSignInMethodsResponse{
		Methods: toProtoSignInMethods(methods),
	}), nil
}

// RemoveSignInMethod unlinks one sign-in method from Firebase Auth, writes a new session cut, and revokes refresh tokens.
func (s *Server) RemoveSignInMethod(ctx context.Context, req *connect.Request[identityv1.RemoveSignInMethodRequest]) (*connect.Response[identityv1.RemoveSignInMethodResponse], error) {
	uid, err := s.guardSignInMethods(ctx)
	if err != nil {
		return nil, err
	}
	if s.signInMethods == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errors.New("identity: RemoveSignInMethod is not wired"))
	}
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	methods, ended, err := s.signInMethods.RemoveSignInMethod(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetMethodRef(), s.reauthMaxAge)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.RemoveSignInMethodResponse{
		Methods:            toProtoSignInMethods(methods),
		OtherSessionsEnded: ended,
	}), nil
}

func toProtoSignInMethods(in []SignInMethodView) []*identityv1.SignInMethod {
	if len(in) == 0 {
		return nil
	}
	out := make([]*identityv1.SignInMethod, len(in))
	for i, m := range in {
		out[i] = &identityv1.SignInMethod{
			ProviderId: m.ProviderID,
			Email:      m.Email,
			State:      toProtoSignInMethodState(m.State),
			Current:    m.Current,
			MethodRef:  m.MethodRef,
		}
	}
	return out
}

func toProtoSignInMethodState(s SignInMethodState) identityv1.SignInMethodState {
	switch s {
	case SignInMethodStateConfirmed:
		return identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED
	case SignInMethodStateUnconfirmed:
		return identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNCONFIRMED
	default:
		return identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNSPECIFIED
	}
}

// maskEmail keeps the first character of the local part and the whole domain: "alice@gmail.com" becomes
// "a***@gmail.com". An address without an "@" becomes "***"; an empty one stays empty.
func maskEmail(email string) string {
	if email == "" {
		return ""
	}
	at := strings.LastIndex(email, "@")
	if at <= 0 {
		return "***"
	}
	first, _ := utf8.DecodeRuneInString(email)
	return string(first) + "***" + email[at:]
}
