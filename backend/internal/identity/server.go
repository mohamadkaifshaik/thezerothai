// server.go is the thin Connect handler: extract the caller's uid, do proto<->domain conversion, call
// Service, convert the result back. No business logic and no Firestore here (project rule: handlers stay
// thin; errors are mapped to Connect codes by pkg/platform/mw.ErrorMapping, the outermost-but-one
// interceptor — handlers just return the service error as-is).
package identity

import (
	"context"
	"errors"
	"slices"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// AccountLifecycleFlag is the wire name of FEATURE_ACCOUNT_LIFECYCLE, the flag guarding RequestAccountExport and
// GetAccountExport. DeleteAccount is not behind it: deleting one's own account must always be possible (store and
// privacy-law requirement), so turning the flag off pauses exports only.
const AccountLifecycleFlag = "account_lifecycle"

// AccountDeleteCapability is the name GetMe adds to enabled_features whenever DeleteAccount is served. It is not a
// flag (no FEATURE_ env, never off): clients show the Delete account entry when they see it, and older servers that
// still gate deletion behind account_lifecycle simply never send it.
const AccountDeleteCapability = "account_delete"

// HandleSuggestionsFlag is the wire name of FEATURE_HANDLE_SUGGESTIONS, the flag guarding SuggestHandles and the
// `feature` metadata of its FEATURE_DISABLED.
const HandleSuggestionsFlag = "handle_suggestions"

// ExportZipFlag gates the ZIP archive format of an export (FEATURE_EXPORT_ZIP). Off for the caller, a ZIP request is
// served as the JSON object: the format is additive and the response's format says which one came back.
const ExportZipFlag = "export_zip"

// FlagChecker is the minimal seam identity's server needs from pkg/platform/flags.Registry. It is
// separate from FeatureFlags (api.go, used by the service for GetMe.enabled_features): the handler guards RPCs
// before the service is called, and each consumer-side interface stays one method wide. *flags.Registry
// satisfies both.
type FlagChecker interface {
	Enabled(uid, name string) bool
}

// Server adapts Service to identityv1connect.IdentityServiceHandler.
type Server struct {
	svc            Service
	allowAnonymous bool
	flags          FlagChecker
	lifecycle      AccountLifecycle
	insights       CreatorInsightsService
	signInMethods  SignInMethodsService
	sessionEnder   SessionEnder
	reauthMaxAge   time.Duration
	now            func() time.Time
}

// WithLifecycle wires the account-lifecycle service behind DeleteAccount, RequestAccountExport and
// GetAccountExport. Without it (nil), a caller the flag is on for gets Unimplemented.
func WithLifecycle(l AccountLifecycle) ServerOption {
	return func(s *Server) { s.lifecycle = l }
}

// WithReauthMaxAge sets how recent the caller's sign-in (the ID token's auth_time) must be for DeleteAccount and
// RequestAccountExport: config.AccountDeleteReauthMaxAge, ACCOUNT_DELETE_REAUTH_MAX_AGE. GetAccountExport is not
// gated: the app polls it for longer than the window. It is deliberately not defaulted here: left
// zero, authn.RequireRecentSignIn rejects every token, so a wiring mistake fails closed.
func WithReauthMaxAge(d time.Duration) ServerOption {
	return func(s *Server) { s.reauthMaxAge = d }
}

// WithClock replaces time.Now for the recent-sign-in check (tests).
func WithClock(now func() time.Time) ServerOption {
	return func(s *Server) { s.now = now }
}

// WithFlagChecker wires the account_lifecycle flag check. Without it (nil) the flag is off for everyone.
func WithFlagChecker(fc FlagChecker) ServerOption {
	return func(s *Server) { s.flags = fc }
}

// ServerOption configures NewServer.
type ServerOption func(*Server)

// WithAllowAnonymous lets anonymous sign-ins create a profile. Wire it from config.AuthEmulator only:
// the e2e helpers mint anonymous users against the Auth emulator.
func WithAllowAnonymous(allow bool) ServerOption {
	return func(s *Server) { s.allowAnonymous = allow }
}

// NewServer builds the Connect handler. Use with identityv1connect.NewIdentityServiceHandler.
func NewServer(svc Service, opts ...ServerOption) *Server {
	s := &Server{svc: svc, now: time.Now}
	if sm, ok := svc.(SignInMethodsService); ok {
		s.signInMethods = sm
	}
	if se, ok := svc.(SessionEnder); ok {
		s.sessionEnder = se
	}
	for _, o := range opts {
		o(s)
	}
	return s
}

var _ identityv1connect.IdentityServiceHandler = (*Server)(nil)

func callerUID(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || uid == "" {
		// Should be unreachable: authn.IDTokenInterceptor runs before every handler.
		return "", apierr.New(connect.CodeUnauthenticated, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "unauthenticated")
	}
	return uid, nil
}

// CreateProfile: a replay writes nothing and makes no Auth call. One Firebase Auth
// users.get of the token's own uid, only on a real sign-up (amendment M2: a deleted or disabled Auth user is
// refused with PERMISSION_DENIED, an Auth outage with UNAVAILABLE; nothing is written).
func (s *Server) CreateProfile(ctx context.Context, req *connect.Request[identityv1.CreateProfileRequest]) (*connect.Response[identityv1.CreateProfileResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	if err := authn.RequireVerifiedEmail(ctx, s.allowAnonymous, "creating a profile"); err != nil {
		return nil, err
	}
	profile, err := s.svc.CreateProfile(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetHandle(), req.Msg.GetDisplayName())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.CreateProfileResponse{Profile: toProtoProfile(profile)}), nil
}

func (s *Server) CheckHandleAvailability(ctx context.Context, req *connect.Request[identityv1.CheckHandleAvailabilityRequest]) (*connect.Response[identityv1.CheckHandleAvailabilityResponse], error) {
	available, reason, err := s.svc.CheckHandleAvailability(ctx, req.Msg.GetHandle())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.CheckHandleAvailabilityResponse{Available: available, Reason: reason}), nil
}

// SuggestHandles answers up to 5 free handles derived from the one the caller tried. It sits behind
// FEATURE_HANDLE_SUGGESTIONS on for the caller: off is FAILED_PRECONDITION + FEATURE_DISABLED with metadata
// feature=handle_suggestions, before any Firestore access. It is profile-exempt and shares CheckHandleAvailability's
// limiter bucket and verified-identity gate (apiserver/ratelimit_config.go). It writes nothing.
func (s *Server) SuggestHandles(ctx context.Context, req *connect.Request[identityv1.SuggestHandlesRequest]) (*connect.Response[identityv1.SuggestHandlesResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	var enabled func(uid, name string) bool
	if s.flags != nil {
		enabled = s.flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, HandleSuggestionsFlag); err != nil {
		logger.SetRequestField(ctx, "feature", HandleSuggestionsFlag)
		return nil, flags.DisabledError().WithMeta("feature", HandleSuggestionsFlag)
	}
	handles, err := s.svc.SuggestHandles(ctx, req.Msg.GetHandle())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.SuggestHandlesResponse{Handles: handles}), nil
}

func (s *Server) GetMe(ctx context.Context, req *connect.Request[identityv1.GetMeRequest]) (*connect.Response[identityv1.GetMeResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	claims, _ := authn.ClaimsFromContext(ctx)
	result, err := s.svc.GetMe(WithSessionWas(ctx, req.Header().Get(SessionWasHeader)), uid)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.GetMeResponse{
		Profile:                   toProtoProfile(result.Profile),
		Status:                    toProtoStatus(result.Profile.Status),
		EmailVerified:             claims.EmailVerified,
		UnreadNotificationCount:   result.UnreadNotificationCount,
		EnabledFeatures:           s.withServerCapabilities(result.EnabledFeatures),
		PendingFollowRequestCount: result.PendingFollowRequestCount,
		UnreadConversationCount:   result.UnreadConversationCount,
		HomeTabs:                  toProtoHomeTabs(result.HomeTabs),
		FeaturesNeedingUpdate:     result.FeaturesNeedingUpdate,
		SignInMethodsNeedReview:   result.SignInMethodsNeedReview,
	}), nil
}

func (s *Server) GetProfile(ctx context.Context, req *connect.Request[identityv1.GetProfileRequest]) (*connect.Response[identityv1.GetProfileResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	target := ProfileTarget{UserID: req.Msg.GetUserId(), Handle: req.Msg.GetHandle(), PublicID: req.Msg.GetPublicId()}
	profile, err := s.svc.GetProfile(ctx, uid, target)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.GetProfileResponse{Profile: toProtoProfile(profile)}), nil
}

func (s *Server) UpdateProfile(ctx context.Context, req *connect.Request[identityv1.UpdateProfileRequest]) (*connect.Response[identityv1.UpdateProfileResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	params := UpdateProfileParams{
		IdempotencyKey: req.Msg.GetIdempotencyKey(),
		DisplayName:    req.Msg.DisplayName,
		Bio:            req.Msg.Bio,
		AvatarMediaID:  req.Msg.AvatarMediaId,
		Location:       req.Msg.Location, LocationCityID: req.Msg.LocationCityId,
		Website:           req.Msg.Website,
		UpdateSocialLinks: req.Msg.GetUpdateSocialLinks(),
		ProfileStatus:     req.Msg.ProfileStatus,
		PinnedPostID:      req.Msg.PinnedPostId,
		IsPrivate:         req.Msg.IsPrivate,
		ReadReceipts:      req.Msg.ReadReceipts,
		GroupAddsOff:      req.Msg.GroupAddsOff,
	}
	if params.UpdateSocialLinks {
		links, err := socialLinksFromProto(req.Msg.GetSocialLinks())
		if err != nil {
			return nil, err
		}
		params.SocialLinks = links
	}
	if req.Msg.DmPolicy != nil {
		pol, ok := dmPolicyFromProto(req.Msg.GetDmPolicy())
		if !ok {
			return nil, apierr.Validation("dm_policy", "dm_policy must be EVERYONE_REQUESTS or FOLLOWING_ONLY")
		}
		params.DMPolicy = &pol
	}
	if req.Msg.DefaultReplyPolicy != nil {
		pol, ok := defaultReplyPolicyFromProto(req.Msg.GetDefaultReplyPolicy())
		if !ok {
			return nil, apierr.Validation("default_reply_policy", "default_reply_policy must be EVERYONE, FOLLOWING or MENTIONED_ONLY")
		}
		params.DefaultReplyPolicy = &pol
	}
	profile, err := s.svc.UpdateProfile(ctx, uid, params)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.UpdateProfileResponse{Profile: toProtoProfile(profile)}), nil
}

func (s *Server) ChangeHandle(ctx context.Context, req *connect.Request[identityv1.ChangeHandleRequest]) (*connect.Response[identityv1.ChangeHandleResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	profile, err := s.svc.ChangeHandle(ctx, uid, req.Msg.GetIdempotencyKey(), req.Msg.GetNewHandle())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.ChangeHandleResponse{Profile: toProtoProfile(profile)}), nil
}

// withServerCapabilities appends the always-on capabilities this server serves to the flag-derived feature list.
// The input is the service's slice and is never modified.
func (s *Server) withServerCapabilities(features []string) []string {
	if s.lifecycle == nil || slices.Contains(features, AccountDeleteCapability) {
		return features
	}
	out := make([]string, 0, len(features)+1)
	out = append(out, features...)
	return append(out, AccountDeleteCapability)
}

// RequestAccountExport and GetAccountExport sit behind FEATURE_ACCOUNT_LIFECYCLE. Flag off for the caller:
// FAILED_PRECONDITION + FEATURE_DISABLED before any Firestore access. DeleteAccount is never flag-gated (see
// AccountLifecycleFlag). The job handlers behind all three are never gated (Q9).

// guardAccountLifecycle returns the flag rejection (and the caller uid), or nil when the flag is on for the caller.
func (s *Server) guardAccountLifecycle(ctx context.Context) (string, error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return "", err
	}
	if s.flags == nil {
		return uid, flags.Guard(ctx, nil, uid, AccountLifecycleFlag)
	}
	return uid, flags.Guard(ctx, s.flags.Enabled, uid, AccountLifecycleFlag)
}

func (s *Server) DeleteAccount(ctx context.Context, req *connect.Request[identityv1.DeleteAccountRequest]) (*connect.Response[identityv1.DeleteAccountResponse], error) {
	uid, err := callerUID(ctx)
	if err != nil {
		return nil, err
	}
	if s.lifecycle == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errUnimplementedPhase1)
	}
	// Destructive and irreversible: the token's own sign-in must be recent (also on a replay). The uid is the
	// token's; DeleteAccountRequest has no uid field and must never get one (IAM control C1).
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	at, err := s.lifecycle.DeleteAccount(ctx, uid, req.Msg.GetIdempotencyKey())
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.DeleteAccountResponse{DeletionRequestedAt: timestamppb.New(at)}), nil
}

func (s *Server) RequestAccountExport(ctx context.Context, req *connect.Request[identityv1.RequestAccountExportRequest]) (*connect.Response[identityv1.RequestAccountExportResponse], error) {
	uid, err := s.guardAccountLifecycle(ctx)
	if err != nil {
		return nil, err
	}
	if s.lifecycle == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errUnimplementedPhase1)
	}
	// The export holds the account's whole data, so a stolen session must not be able to start one: the token's
	// own sign-in must be recent, also on a replay. GetAccountExport stays open because the app polls it for
	// longer than the window.
	if err := authn.RequireRecentSignIn(ctx, s.reauthMaxAge, s.now()); err != nil {
		return nil, err
	}
	format := exportFormatFromProto(req.Msg.GetFormat())
	if format == ExportFormatZIP && !s.flagOn(uid, ExportZipFlag) {
		format = ExportFormatJSON
	}
	view, err := s.lifecycle.RequestAccountExportFormat(ctx, uid, req.Msg.GetIdempotencyKey(), format)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&identityv1.RequestAccountExportResponse{ExportId: view.ID, Status: toProtoExportStatus(view.Status), Format: toProtoExportFormat(view.Format)}), nil
}

// flagOn reports whether a flag is on for uid; no checker wired means off.
func (s *Server) flagOn(uid, name string) bool {
	return s.flags != nil && s.flags.Enabled(uid, name)
}

func (s *Server) GetAccountExport(ctx context.Context, req *connect.Request[identityv1.GetAccountExportRequest]) (*connect.Response[identityv1.GetAccountExportResponse], error) {
	uid, err := s.guardAccountLifecycle(ctx)
	if err != nil {
		return nil, err
	}
	if s.lifecycle == nil {
		return nil, connect.NewError(connect.CodeUnimplemented, errUnimplementedPhase1)
	}
	// The signed URL hands over the whole account, so it is released only to a recent sign-in, like
	// RequestAccountExport. Status polling itself stays open (no gate, no error) so the app can watch the job for
	// far longer than the sign-in window; the app re-authenticates up front on the Download tap and calls again to
	// receive the URL. A READY export with no URL therefore means "re-auth to download", not "not ready". This uses
	// the side-effect-free IsRecentSignIn, not RequireRecentSignIn: a stale poll here is a normal success, so it must
	// not log reauth_required. A wiring mistake (reauthMaxAge 0) fails closed: IsRecentSignIn is false, URL withheld.
	// The decision is made before the lifecycle call so a stale poll never signs a URL (A17): nothing is signed only to
	// be discarded, and a signer failure cannot fail a poll that would not have received the URL anyway.
	recent := authn.IsRecentSignIn(ctx, s.reauthMaxAge, s.now())
	view, err := s.lifecycle.GetAccountExport(ctx, uid, req.Msg.GetExportId(), recent)
	if err != nil {
		return nil, err
	}
	resp := &identityv1.GetAccountExportResponse{
		ExportId:  view.ID,
		Status:    toProtoExportStatus(view.Status),
		ExpiresAt: timestamppb.New(view.ExpiresAt),
		Format:    toProtoExportFormat(view.Format),
	}
	if recent {
		resp.DownloadUrl = view.DownloadURL
		if !view.URLExpiresAt.IsZero() {
			resp.DownloadUrlExpiresAt = timestamppb.New(view.URLExpiresAt)
		}
	}
	return connect.NewResponse(resp), nil
}

// exportFormatFromProto maps the request's format; UNSPECIFIED and anything unknown mean JSON.
func exportFormatFromProto(f identityv1.ExportFormat) ExportFormat {
	if f == identityv1.ExportFormat_EXPORT_FORMAT_ZIP {
		return ExportFormatZIP
	}
	return ExportFormatJSON
}

// toProtoExportFormat maps a stored format; an export written before the format existed is JSON.
func toProtoExportFormat(f ExportFormat) identityv1.ExportFormat {
	if f == ExportFormatZIP {
		return identityv1.ExportFormat_EXPORT_FORMAT_ZIP
	}
	return identityv1.ExportFormat_EXPORT_FORMAT_JSON
}

func toProtoExportStatus(s ExportStatus) identityv1.ExportStatus {
	switch s {
	case ExportPending:
		return identityv1.ExportStatus_EXPORT_STATUS_PENDING
	case ExportReady:
		return identityv1.ExportStatus_EXPORT_STATUS_READY
	case ExportFailed:
		return identityv1.ExportStatus_EXPORT_STATUS_FAILED
	default:
		return identityv1.ExportStatus_EXPORT_STATUS_UNSPECIFIED
	}
}

// errUnimplementedPhase1's message is deliberately generic (L10, 2026-09-27 security audit): it is sent
// verbatim to the client by connect.NewError, so the module roadmap must not appear in it. The real reason is
// that no lifecycle service is wired (apiserver.Build always wires one); it stays in source comments, not on the
// wire.
var errUnimplementedPhase1 = errors.New("not available yet")

func toProtoStatus(s AccountStatus) identityv1.AccountStatus {
	switch s {
	case AccountStatusActive:
		return identityv1.AccountStatus_ACCOUNT_STATUS_ACTIVE
	case AccountStatusSuspended:
		return identityv1.AccountStatus_ACCOUNT_STATUS_SUSPENDED
	case AccountStatusDeleting:
		return identityv1.AccountStatus_ACCOUNT_STATUS_DELETING
	default:
		return identityv1.AccountStatus_ACCOUNT_STATUS_UNSPECIFIED
	}
}

// dmPolicyToProto maps the stored policy to the wire enum; the default is UNSPECIFIED (which clients read as
// EVERYONE_REQUESTS), so an account that never set it, and every profile while the flag is globally off, carry 0.
func dmPolicyToProto(p DMPolicy) identityv1.DmPolicy {
	if p == DMPolicyFollowingOnly {
		return identityv1.DmPolicy_DM_POLICY_FOLLOWING_ONLY
	}
	return identityv1.DmPolicy_DM_POLICY_UNSPECIFIED
}

// dmPolicyFromProto maps a requested policy; UNSPECIFIED and unknown values are not valid requests (ok=false).
func dmPolicyFromProto(p identityv1.DmPolicy) (DMPolicy, bool) {
	switch p {
	case identityv1.DmPolicy_DM_POLICY_EVERYONE_REQUESTS:
		return DMPolicyEveryoneRequests, true
	case identityv1.DmPolicy_DM_POLICY_FOLLOWING_ONLY:
		return DMPolicyFollowingOnly, true
	}
	return "", false
}

func defaultReplyPolicyToProto(p DefaultReplyPolicy) identityv1.DefaultReplyPolicy {
	switch p {
	case DefaultReplyPolicyFollowing:
		return identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_FOLLOWING
	case DefaultReplyPolicyMentionedOnly:
		return identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_MENTIONED_ONLY
	default:
		return identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_UNSPECIFIED
	}
}

func defaultReplyPolicyFromProto(p identityv1.DefaultReplyPolicy) (DefaultReplyPolicy, bool) {
	switch p {
	case identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_EVERYONE:
		return DefaultReplyPolicyEveryone, true
	case identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_FOLLOWING:
		return DefaultReplyPolicyFollowing, true
	case identityv1.DefaultReplyPolicy_DEFAULT_REPLY_POLICY_MENTIONED_ONLY:
		return DefaultReplyPolicyMentionedOnly, true
	default:
		return "", false
	}
}

func toProtoProfile(p Profile) *identityv1.Profile {
	return &identityv1.Profile{
		UserId:               p.UserID,
		PublicId:             p.PublicID,
		Handle:               p.Handle,
		DisplayName:          p.DisplayName,
		Bio:                  p.Bio,
		AvatarUrl:            p.AvatarURL,
		AvatarThumbUrl:       p.AvatarThumbURL,
		Location:             p.Location,
		LocationCityId:       p.LocationCityID,
		Website:              p.Website,
		SocialLinks:          socialLinksToProto(p.SocialLinks()),
		ProfileStatus:        p.ProfileStatus,
		PinnedPostId:         p.PinnedPostID,
		ReadReceipts:         p.ReadReceipts,
		GroupAddsOff:         p.GroupAddsOff,
		DmPolicy:             dmPolicyToProto(p.DMPolicy),
		LimitsReplies:        p.DefaultReplyPolicy.Restricted(),
		DefaultReplyPolicy:   defaultReplyPolicyToProto(p.DefaultReplyPolicy),
		VerificationTier:     verificationTierToProto(p.VerificationTier),
		IsPrivate:            p.IsPrivate,
		Verified:             p.Verified,
		SubscriptionVerified: p.SubscriptionVerified,
		// Clamped at 0 on the way out (Graph audit M2): a drifted counter never renders negative; `opsctl graph-verify`
		// repairs the stored value.
		FollowersCount: max(p.FollowersCount, 0),
		FollowingCount: max(p.FollowingCount, 0),
		PostsCount:     p.PostsCount,
		CreatedAt:      timestamppb.New(p.CreatedAt),
	}
}

// toProtoHomeTabs converts GetMe's visible tabs. A kind this build cannot name is skipped.
func toProtoHomeTabs(tabs []HomeTab) []*commonv1.HomeTab {
	var out []*commonv1.HomeTab
	for _, t := range tabs {
		var k commonv1.HomeTabKind
		switch t.Kind {
		case HomeTabKindList:
			k = commonv1.HomeTabKind_HOME_TAB_KIND_LIST
		case HomeTabKindCommunity:
			k = commonv1.HomeTabKind_HOME_TAB_KIND_COMMUNITY
		default:
			continue
		}
		out = append(out, &commonv1.HomeTab{Kind: k, Id: t.ID, Title: t.Title})
	}
	return out
}
