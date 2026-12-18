package identity

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// fakeService is a fake Service for server.go (Connect handler) unit tests, isolating proto<->domain
// conversion from business logic (which is covered by service_test.go).
type fakeService struct {
	profile Profile
	err     error

	lastAvailable bool
	lastReason    string

	suggestions  []string
	suggestCalls int

	meResult   MeResult
	lastTarget ProfileTarget
	lastParams UpdateProfileParams
}

func (f *fakeService) CreateProfile(context.Context, string, string, string, string) (Profile, error) {
	return f.profile, f.err
}
func (f *fakeService) CheckHandleAvailability(context.Context, string) (bool, string, error) {
	return f.lastAvailable, f.lastReason, f.err
}
func (f *fakeService) SuggestHandles(context.Context, string) ([]string, error) {
	f.suggestCalls++
	return f.suggestions, f.err
}
func (f *fakeService) GetMe(context.Context, string) (MeResult, error) {
	return f.meResult, f.err
}
func (f *fakeService) GetProfile(_ context.Context, _ string, target ProfileTarget) (Profile, error) {
	f.lastTarget = target
	return f.profile, f.err
}
func (f *fakeService) UpdateProfile(_ context.Context, _ string, params UpdateProfileParams) (Profile, error) {
	f.lastParams = params
	return f.profile, f.err
}
func (f *fakeService) ChangeHandle(context.Context, string, string, string) (Profile, error) {
	return f.profile, f.err
}
func (f *fakeService) AccountStatus(context.Context, string) (bool, AccountStatus, error) {
	return true, AccountStatusActive, f.err
}
func (f *fakeService) AccountStatusFresh(context.Context, string) (bool, AccountStatus, error) {
	return true, AccountStatusActive, f.err
}
func (f *fakeService) EndSessionsBefore(context.Context, string, time.Time) error { return f.err }
func (f *fakeService) SessionsValidAfter(context.Context, string) (time.Time, error) {
	return time.Time{}, f.err
}

// authInjectClaims stands in for authn.IDTokenInterceptor for server.go tests, giving full control over
// every claim a handler might read (uid, email_verified, sign-in provider — the last needed by H1's
// authn.RequireVerifiedEmail).
func authInjectClaims(claims authn.Claims) connect.UnaryInterceptorFunc {
	return connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			return next(authn.WithClaims(ctx, claims), req)
		}
	})
}

func newTestServerHTTP(t *testing.T, svc Service, uid string) (identityv1connect.IdentityServiceClient, func()) {
	t.Helper()
	return newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: uid, EmailVerified: true, SignInProvider: "google.com"})
}

// discardLogger is a no-op *slog.Logger for tests that need mw.ErrorMapping wired but don't assert on
// its output (see mw's own package tests for that).
func discardLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func newTestServerHTTPWithClaims(t *testing.T, svc Service, claims authn.Claims, opts ...ServerOption) (identityv1connect.IdentityServiceClient, func()) {
	t.Helper()
	mux := http.NewServeMux()
	// mw.ErrorMapping is wired here to match the real chain (apiserver.Build, innermost before the
	// handler): a handler is free to return a raw *apierr.Error (project rule: "handlers just return the
	// service error as-is"; see authn.RequireVerifiedEmail) and rely on ErrorMapping to
	// shape it into a proper *connect.Error — without it here, connect-go has no idea how to encode an
	// unrecognized error type and falls back to CodeUnknown, which every real deployment never sees.
	path, handler := identityv1connect.NewIdentityServiceHandler(NewServer(svc, opts...), connect.WithInterceptors(authInjectClaims(claims), mw.ErrorMapping(discardLogger())))
	mux.Handle(path, handler)
	srv := httptest.NewServer(mux)
	client := identityv1connect.NewIdentityServiceClient(srv.Client(), srv.URL)
	return client, srv.Close
}

func TestServer_CreateProfile(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-1", Handle: "Alice", FollowersCount: 5}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	resp, err := client.CreateProfile(context.Background(), connect.NewRequest(&identityv1.CreateProfileRequest{
		IdempotencyKey: validKey, Handle: "Alice", DisplayName: "Alice A.",
	}))
	if err != nil {
		t.Fatalf("CreateProfile() error = %v", err)
	}
	if resp.Msg.GetProfile().GetUserId() != "uid-1" || resp.Msg.GetProfile().GetFollowersCount() != 5 {
		t.Fatalf("unexpected response: %+v", resp.Msg)
	}
}

func TestServer_CreateProfile_ErrorPropagates(t *testing.T) {
	svc := &fakeService{err: connect.NewError(connect.CodeAlreadyExists, errors.New("taken"))}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	_, err := client.CreateProfile(context.Background(), connect.NewRequest(&identityv1.CreateProfileRequest{
		IdempotencyKey: validKey, Handle: "Alice", DisplayName: "Alice A.",
	}))
	var cerr *connect.Error
	if !errors.As(err, &cerr) || cerr.Code() != connect.CodeAlreadyExists {
		t.Fatalf("expected AlreadyExists, got %v", err)
	}
}

// TestServer_CreateProfile_PasswordProviderUnverified_Blocked (H1, 2026-09-27 security audit): a
// password-provider account with an unverified email must never reach the service layer.
func TestServer_CreateProfile_PasswordProviderUnverified_Blocked(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-1"}}
	client, closeFn := newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: "uid-1", EmailVerified: false, SignInProvider: "password"})
	defer closeFn()

	_, err := client.CreateProfile(context.Background(), connect.NewRequest(&identityv1.CreateProfileRequest{
		IdempotencyKey: validKey, Handle: "alice", DisplayName: "Alice A.",
	}))
	assertErrorReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_EMAIL_NOT_VERIFIED)
}

// assertErrorReason checks both the Connect code and the dzeroth.common.v1.ErrorDetail.Reason carried in
// the error's details (apierr.ToConnect's shape — see pkg/platform/apierr).
func assertErrorReason(t *testing.T, err error, wantCode connect.Code, wantReason commonv1.ErrorReason) {
	t.Helper()
	var cerr *connect.Error
	if !errors.As(err, &cerr) {
		t.Fatalf("error is %T, want *connect.Error", err)
	}
	if cerr.Code() != wantCode {
		t.Fatalf("Code() = %v, want %v", cerr.Code(), wantCode)
	}
	for _, d := range cerr.Details() {
		msg, derr := d.Value()
		if derr != nil {
			continue
		}
		if detail, ok := msg.(*commonv1.ErrorDetail); ok && detail.GetReason() == wantReason {
			return
		}
	}
	t.Fatalf("expected ErrorReason %v in details, got none matching (err: %v)", wantReason, err)
}

// TestServer_CreateProfile_PasswordProviderVerified_OK (H1): a verified password-provider account is
// never blocked.
func TestServer_CreateProfile_PasswordProviderVerified_OK(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-1", Handle: "alice"}}
	client, closeFn := newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: "uid-1", EmailVerified: true, SignInProvider: "password"})
	defer closeFn()

	resp, err := client.CreateProfile(context.Background(), connect.NewRequest(&identityv1.CreateProfileRequest{
		IdempotencyKey: validKey, Handle: "alice", DisplayName: "Alice A.",
	}))
	if err != nil {
		t.Fatalf("CreateProfile() error = %v", err)
	}
	if resp.Msg.GetProfile().GetHandle() != "alice" {
		t.Fatalf("unexpected response: %+v", resp.Msg)
	}
}

// TestServer_CreateProfile_GoogleOrAppleUnverified_OK (H1): "Google/Apple are inherently verified — don't
// block them" — even an (unusual) unverified email_verified claim must not block these providers.
func TestServer_CreateProfile_GoogleOrAppleUnverified_OK(t *testing.T) {
	for _, provider := range []string{"google.com", "apple.com"} {
		t.Run(provider, func(t *testing.T) {
			svc := &fakeService{profile: Profile{UserID: "uid-1", Handle: "alice"}}
			client, closeFn := newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: "uid-1", EmailVerified: false, SignInProvider: provider})
			defer closeFn()

			if _, err := client.CreateProfile(context.Background(), connect.NewRequest(&identityv1.CreateProfileRequest{
				IdempotencyKey: validKey, Handle: "alice", DisplayName: "Alice A.",
			})); err != nil {
				t.Fatalf("CreateProfile() error = %v, want nil for provider %q even when unverified", err, provider)
			}
		})
	}
}

func TestServer_GetMe_UsesTokenClaimsForEmailVerified(t *testing.T) {
	svc := &fakeService{meResult: MeResult{Profile: Profile{UserID: "uid-1"}, UnreadNotificationCount: 7}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	resp, err := client.GetMe(context.Background(), connect.NewRequest(&identityv1.GetMeRequest{}))
	if err != nil {
		t.Fatalf("GetMe() error = %v", err)
	}
	if !resp.Msg.GetEmailVerified() {
		t.Error("expected EmailVerified from token claims")
	}
	if resp.Msg.GetUnreadNotificationCount() != 7 {
		t.Errorf("UnreadNotificationCount = %d, want 7", resp.Msg.GetUnreadNotificationCount())
	}
}

func TestServer_GetProfile_PassesOneofTarget(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-2"}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	_, err := client.GetProfile(context.Background(), connect.NewRequest(&identityv1.GetProfileRequest{
		Target: &identityv1.GetProfileRequest_Handle{Handle: "bob"},
	}))
	if err != nil {
		t.Fatalf("GetProfile() error = %v", err)
	}
	if svc.lastTarget.Handle != "bob" || svc.lastTarget.UserID != "" {
		t.Fatalf("unexpected target passed to service: %+v", svc.lastTarget)
	}
}

func TestServer_UpdateProfile_PassesOptionalFields(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-1"}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	newBio := "hi"
	_, err := client.UpdateProfile(context.Background(), connect.NewRequest(&identityv1.UpdateProfileRequest{
		IdempotencyKey: validKey, Bio: &newBio,
	}))
	if err != nil {
		t.Fatalf("UpdateProfile() error = %v", err)
	}
	if svc.lastParams.Bio == nil || *svc.lastParams.Bio != "hi" {
		t.Fatalf("unexpected params passed to service: %+v", svc.lastParams)
	}
	if svc.lastParams.DisplayName != nil {
		t.Error("expected DisplayName to remain nil (not set in request)")
	}
}

func TestServer_ChangeHandle(t *testing.T) {
	svc := &fakeService{profile: Profile{UserID: "uid-1", Handle: "newname"}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	resp, err := client.ChangeHandle(context.Background(), connect.NewRequest(&identityv1.ChangeHandleRequest{
		IdempotencyKey: validKey, NewHandle: "newname",
	}))
	if err != nil {
		t.Fatalf("ChangeHandle() error = %v", err)
	}
	if resp.Msg.GetProfile().GetHandle() != "newname" {
		t.Fatalf("unexpected response: %+v", resp.Msg)
	}
}

func TestServer_CheckHandleAvailability(t *testing.T) {
	svc := &fakeService{lastAvailable: true}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	resp, err := client.CheckHandleAvailability(context.Background(), connect.NewRequest(&identityv1.CheckHandleAvailabilityRequest{Handle: "bob"}))
	if err != nil {
		t.Fatalf("CheckHandleAvailability() error = %v", err)
	}
	if !resp.Msg.GetAvailable() {
		t.Error("expected Available = true")
	}
}

// fakeFlagChecker answers Enabled from a fixed set of "uid/name" pairs.
type fakeFlagChecker map[string]bool

func (f fakeFlagChecker) Enabled(uid, name string) bool { return f[uid+"/"+name] }

// callAccountRPCs calls the three account-lifecycle RPCs and returns their errors by name.
func callAccountRPCs(client identityv1connect.IdentityServiceClient) map[string]error {
	ctx := context.Background()
	out := map[string]error{}
	_, out["DeleteAccount"] = client.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{}))
	_, out["RequestAccountExport"] = client.RequestAccountExport(ctx, connect.NewRequest(&identityv1.RequestAccountExportRequest{}))
	_, out["GetAccountExport"] = client.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{}))
	return out
}

// callExportRPCs calls the two export RPCs, the only ones still behind account_lifecycle, and returns their errors
// by name.
func callExportRPCs(client identityv1connect.IdentityServiceClient) map[string]error {
	out := callAccountRPCs(client)
	delete(out, "DeleteAccount")
	return out
}

// TestServer_AccountLifecycle_FlagOff: flag off (or no checker wired, or on for a different uid) gives
// FAILED_PRECONDITION + FEATURE_DISABLED from both export RPCs, before the Service is reached (the guard is in the
// handler, so no Firestore access). DeleteAccount is never flag-gated: TestServer_DeleteAccount_NotFlagGated.
func TestServer_AccountLifecycle_FlagOff(t *testing.T) {
	tests := []struct {
		name string
		opts []ServerOption
	}{
		{"no checker wired", nil},
		{"flag off", []ServerOption{WithFlagChecker(fakeFlagChecker{})}},
		{"on for another uid only", []ServerOption{WithFlagChecker(fakeFlagChecker{"other/" + AccountLifecycleFlag: true})}},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			svc := &fakeService{}
			client, closeFn := newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: "uid-1", EmailVerified: true, SignInProvider: "google.com"}, tc.opts...)
			defer closeFn()
			for rpc, err := range callExportRPCs(client) {
				var cerr *connect.Error
				if !errors.As(err, &cerr) || cerr.Code() != connect.CodeFailedPrecondition {
					t.Fatalf("%s: err = %v, want FAILED_PRECONDITION", rpc, err)
				}
				var found bool
				for _, d := range cerr.Details() {
					v, derr := d.Value()
					if derr != nil {
						continue
					}
					if info, ok := v.(*commonv1.ErrorDetail); ok && info.GetReason() == commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
						found = true
					}
				}
				if !found {
					t.Errorf("%s: no FEATURE_DISABLED detail in %v", rpc, cerr)
				}
			}
		})
	}
}

// TestServer_AccountLifecycle_FlagOffLogsTheRejection: each export RPC records feature_disabled=true and
// outcome=rejected:feature_disabled on the request line (called directly so the ctx carries RequestInfo).
func TestServer_AccountLifecycle_FlagOffLogsTheRejection(t *testing.T) {
	calls := map[string]func(*Server, context.Context) error{
		"RequestAccountExport": func(s *Server, ctx context.Context) error {
			_, err := s.RequestAccountExport(ctx, connect.NewRequest(&identityv1.RequestAccountExportRequest{}))
			return err
		},
		"GetAccountExport": func(s *Server, ctx context.Context) error {
			_, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{}))
			return err
		},
	}
	for name, call := range calls {
		t.Run(name, func(t *testing.T) {
			ctx, info := logger.WithRequestInfo(authn.WithClaims(context.Background(), authn.Claims{UID: "uid-1"}))
			if err := call(NewServer(&fakeService{}, WithFlagChecker(fakeFlagChecker{})), ctx); err == nil {
				t.Fatal("want FEATURE_DISABLED")
			}
			if v, ok := info.Get("feature_disabled"); !ok || v != true {
				t.Errorf("feature_disabled = %v, %v", v, ok)
			}
			if v, ok := info.Get("outcome"); !ok || v != "rejected:feature_disabled" {
				t.Errorf("outcome = %v, %v", v, ok)
			}
		})
	}
}

// TestGetMe_ReportsAccountLifecycleWhenFlagOn: wiring check with the real flags.Registry (as apiserver builds
// it): the wire name is in GetMe.enabled_features only for the uid the flag is on for.
func TestGetMe_ReportsAccountLifecycleWhenFlagOn(t *testing.T) {
	t.Setenv("FEATURE_ACCOUNT_LIFECYCLE", "allowlist")
	t.Setenv("FEATURE_ACCOUNT_LIFECYCLE_ALLOWLIST", "uid-1")
	spec, err := flags.LoadSpec("ACCOUNT_LIFECYCLE", AccountLifecycleFlag, flags.Off)
	if err != nil {
		t.Fatal(err)
	}
	reg := flags.NewRegistry(spec)
	repo := newFakeRepo()
	for _, uid := range []string{"uid-1", "uid-2"} {
		if _, _, err := repo.CreateProfile(context.Background(), uid, "H"+uid, "h"+uid, "N", "", time.Now(), nil); err != nil {
			t.Fatalf("seed: %v", err)
		}
	}
	svc := New(repo, NewCache(time.Minute), 7*24*time.Hour, WithFeatureFlags(reg))
	for uid, want := range map[string]bool{"uid-1": true, "uid-2": false} {
		res, err := svc.GetMe(context.Background(), uid)
		if err != nil {
			t.Fatalf("GetMe(%s): %v", uid, err)
		}
		if got := slices.Contains(res.EnabledFeatures, "account_lifecycle"); got != want {
			t.Errorf("%s: enabled_features = %v, want account_lifecycle=%v", uid, res.EnabledFeatures, want)
		}
	}
}

// TestServer_GetMe_ListsAccountDelete: GetMe adds account_delete to enabled_features whenever DeleteAccount is
// served (a lifecycle is wired), whatever account_lifecycle says, without touching the service's slice, and never
// twice. With no lifecycle wired (DeleteAccount answers Unimplemented) it is left out.
func TestServer_GetMe_ListsAccountDelete(t *testing.T) {
	tests := []struct {
		name     string
		features []string
		opts     []ServerOption
		want     []string
	}{
		{"flag off, lifecycle wired", []string{"graph"}, []ServerOption{WithFlagChecker(fakeFlagChecker{}), WithLifecycle(&fakeLifecycle{})}, []string{"graph", AccountDeleteCapability}},
		{"no flags at all, lifecycle wired", nil, []ServerOption{WithLifecycle(&fakeLifecycle{})}, []string{AccountDeleteCapability}},
		{"flag on, lifecycle wired", []string{AccountLifecycleFlag}, []ServerOption{WithLifecycle(&fakeLifecycle{})}, []string{AccountLifecycleFlag, AccountDeleteCapability}},
		{"already listed", []string{AccountDeleteCapability}, []ServerOption{WithLifecycle(&fakeLifecycle{})}, []string{AccountDeleteCapability}},
		{"no lifecycle wired", []string{"graph"}, nil, []string{"graph"}},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			in := slices.Clone(tc.features)
			svc := &fakeService{meResult: MeResult{Profile: Profile{UserID: "uid-1"}, EnabledFeatures: in}}
			client, closeFn := newTestServerHTTPWithClaims(t, svc, authn.Claims{UID: "uid-1", EmailVerified: true, SignInProvider: "google.com"}, tc.opts...)
			defer closeFn()
			res, err := client.GetMe(context.Background(), connect.NewRequest(&identityv1.GetMeRequest{}))
			if err != nil {
				t.Fatal(err)
			}
			if got := res.Msg.GetEnabledFeatures(); !slices.Equal(got, tc.want) {
				t.Errorf("enabled_features = %v, want %v", got, tc.want)
			}
			if !slices.Equal(in, tc.features) {
				t.Errorf("the service's slice was changed to %v", in)
			}
		})
	}
}

// TestServer_AccountLifecycle_FlagOn: with the flag on for the caller the RPCs pass the guard and reach the
// Unimplemented placeholder (replace it), whose message stays generic (L10).
func TestServer_AccountLifecycle_FlagOn(t *testing.T) {
	fc := fakeFlagChecker{"uid-1/" + AccountLifecycleFlag: true}
	client, closeFn := newTestServerHTTPWithClaims(t, &fakeService{}, authn.Claims{UID: "uid-1", EmailVerified: true, SignInProvider: "google.com"}, WithFlagChecker(fc))
	defer closeFn()
	for rpc, err := range callAccountRPCs(client) {
		var cerr *connect.Error
		if !errors.As(err, &cerr) || cerr.Code() != connect.CodeUnimplemented {
			t.Fatalf("%s: err = %v, want Unimplemented", rpc, err)
		}
		if cerr.Message() != "not available yet" {
			t.Errorf("%s: message = %q, want the generic \"not available yet\"", rpc, cerr.Message())
		}
		for _, term := range []string{"graph", "posts", "engagement", "media", "notifications", "ADR", "Phase"} {
			if strings.Contains(cerr.Error(), term) {
				t.Errorf("%s: error leaks internal roadmap term %q: %v", rpc, term, cerr)
			}
		}
	}
}

func TestToProtoStatus(t *testing.T) {
	tests := map[AccountStatus]identityv1.AccountStatus{
		AccountStatusActive:      identityv1.AccountStatus_ACCOUNT_STATUS_ACTIVE,
		AccountStatusSuspended:   identityv1.AccountStatus_ACCOUNT_STATUS_SUSPENDED,
		AccountStatusDeleting:    identityv1.AccountStatus_ACCOUNT_STATUS_DELETING,
		AccountStatusUnspecified: identityv1.AccountStatus_ACCOUNT_STATUS_UNSPECIFIED,
	}
	for in, want := range tests {
		if got := toProtoStatus(in); got != want {
			t.Errorf("toProtoStatus(%v) = %v, want %v", in, got, want)
		}
	}
}

func TestServer_UpdateProfile_PassesTheProfileExtras(t *testing.T) {
	svc := &fakeService{profile: Profile{
		UserID: "uid-1", Location: "Pune",
		Website: "https://example.com", PinnedPostID: "0000000000000000301",
	}}
	client, closeFn := newTestServerHTTP(t, svc, "uid-1")
	defer closeFn()

	location, website, pin := "Pune", "https://example.com", "0000000000000000301"
	resp, err := client.UpdateProfile(context.Background(), connect.NewRequest(&identityv1.UpdateProfileRequest{
		IdempotencyKey: validKey, Location: &location, Website: &website, PinnedPostId: &pin,
	}))
	if err != nil {
		t.Fatalf("UpdateProfile() error = %v", err)
	}
	p := svc.lastParams
	if p.Location == nil || *p.Location != location ||
		p.Website == nil || *p.Website != website || p.PinnedPostID == nil || *p.PinnedPostID != pin {
		t.Fatalf("unexpected params passed to service: %+v", p)
	}
	got := resp.Msg.GetProfile()
	if got.GetLocation() != "Pune" ||
		got.GetWebsite() != "https://example.com" || got.GetPinnedPostId() != "0000000000000000301" {
		t.Fatalf("response profile = %+v", got)
	}

	// An explicit empty string reaches the service as a pointer to "" (a clear), an absent field as nil (unchanged).
	empty := ""
	if _, err := client.UpdateProfile(context.Background(), connect.NewRequest(&identityv1.UpdateProfileRequest{
		IdempotencyKey: validKey, PinnedPostId: &empty,
	})); err != nil {
		t.Fatal(err)
	}
	if svc.lastParams.PinnedPostID == nil || *svc.lastParams.PinnedPostID != "" {
		t.Fatalf("pinned_post_id = %v, want a pointer to the empty string", svc.lastParams.PinnedPostID)
	}
	if svc.lastParams.Location != nil || svc.lastParams.Website != nil {
		t.Fatalf("absent fields must stay nil: %+v", svc.lastParams)
	}
}
