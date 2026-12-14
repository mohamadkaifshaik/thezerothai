package identity

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// fakeLifecycle is an AccountLifecycle that records the uid and key it was called with.
type fakeLifecycle struct {
	calls   int
	lastUID string
	lastKey string
	lastID  string
	// lastFormat is the format RequestAccountExportFormat was last called with.
	lastFormat ExportFormat
	// lastWithURL is the withURL GetAccountExport was last called with.
	lastWithURL bool
	at          time.Time
	view        ExportView
	err         error
}

func (f *fakeLifecycle) DeleteAccount(_ context.Context, uid, key string) (time.Time, error) {
	f.calls++
	f.lastUID, f.lastKey = uid, key
	return f.at, f.err
}

func (f *fakeLifecycle) RequestAccountExport(_ context.Context, uid, key string) (ExportView, error) {
	f.calls++
	f.lastUID, f.lastKey = uid, key
	return f.view, f.err
}

func (f *fakeLifecycle) RequestAccountExportFormat(_ context.Context, uid, key string, format ExportFormat) (ExportView, error) {
	f.calls++
	f.lastUID, f.lastKey, f.lastFormat = uid, key, format
	return f.view, f.err
}

func (f *fakeLifecycle) GetAccountExport(_ context.Context, uid, id string, withURL bool) (ExportView, error) {
	f.calls++
	f.lastUID, f.lastID, f.lastWithURL = uid, id, withURL
	return f.view, f.err
}

var serverNow = time.Date(2026, 10, 7, 12, 0, 0, 0, time.UTC)

func lifecycleServer(t *testing.T, claims authn.Claims, lc AccountLifecycle, maxAge time.Duration) (*Server, context.Context) {
	t.Helper()
	fc := fakeFlagChecker{claims.UID + "/" + AccountLifecycleFlag: true}
	s := NewServer(&fakeService{}, WithFlagChecker(fc), WithLifecycle(lc), WithReauthMaxAge(maxAge), WithClock(func() time.Time { return serverNow }))
	return s, authn.WithClaims(context.Background(), claims)
}

// TestServer_DeleteAccount_RecentSignIn: the window is the configured one (ACCOUNT_DELETE_REAUTH_MAX_AGE), not a
// hard-coded 5 minutes; a missing or stale auth_time is REAUTH_REQUIRED before the service is reached, on a replay too.
func TestServer_DeleteAccount_RecentSignIn(t *testing.T) {
	tests := []struct {
		name     string
		authTime time.Time
		maxAge   time.Duration
		wantOK   bool
	}{
		{"fresh sign-in", serverNow.Add(-time.Minute), 5 * time.Minute, true},
		{"4m59s with the 5m default", serverNow.Add(-4*time.Minute - 59*time.Second), 5 * time.Minute, true},
		{"5m01s with the 5m default", serverNow.Add(-5*time.Minute - time.Second), 5 * time.Minute, false},
		{"6 minutes passes when the config says 10m", serverNow.Add(-6 * time.Minute), 10 * time.Minute, true},
		{"6 minutes fails when the config says 2m", serverNow.Add(-6 * time.Minute), 2 * time.Minute, false},
		{"missing auth_time", time.Time{}, 5 * time.Minute, false},
		{"auth_time in the future beyond skew", serverNow.Add(time.Hour), 5 * time.Minute, false},
		{"max age left unset fails closed", serverNow.Add(-time.Second), 0, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			lc := &fakeLifecycle{at: serverNow}
			s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: tt.authTime}, lc, tt.maxAge)
			resp, err := s.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{IdempotencyKey: "k-0123456789abcdef"}))
			if tt.wantOK {
				if err != nil || !resp.Msg.GetDeletionRequestedAt().AsTime().Equal(serverNow) {
					t.Fatalf("resp = %v, err = %v", resp, err)
				}
				if lc.calls != 1 || lc.lastUID != "uid-1" || lc.lastKey != "k-0123456789abcdef" {
					t.Errorf("lifecycle call = %+v", lc)
				}
				return
			}
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED {
				t.Fatalf("err = %v, want FAILED_PRECONDITION + REAUTH_REQUIRED", err)
			}
			if lc.calls != 0 {
				t.Error("the service was reached with a stale sign-in")
			}
		})
	}
}

// TestServer_DeleteAccount_NotFlagGated: deleting one's own account works whatever account_lifecycle says (flag
// off, no checker wired, on for another uid only): the service is reached, and nothing logs a feature rejection.
// The recent sign-in is still required (TestServer_DeleteAccount_RecentSignIn).
func TestServer_DeleteAccount_NotFlagGated(t *testing.T) {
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
			lc := &fakeLifecycle{at: serverNow}
			opts := append([]ServerOption{WithLifecycle(lc), WithReauthMaxAge(5 * time.Minute), WithClock(func() time.Time { return serverNow })}, tc.opts...)
			s := NewServer(&fakeService{}, opts...)
			ctx, info := logger.WithRequestInfo(authn.WithClaims(context.Background(), authn.Claims{UID: "uid-1", AuthTime: serverNow}))
			res, err := s.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{IdempotencyKey: "k-0123456789abcdef"}))
			if err != nil {
				t.Fatalf("DeleteAccount: %v", err)
			}
			if lc.calls != 1 || lc.lastUID != "uid-1" {
				t.Errorf("service calls = %d for %q, want 1 for uid-1", lc.calls, lc.lastUID)
			}
			if !res.Msg.GetDeletionRequestedAt().AsTime().Equal(serverNow) {
				t.Errorf("deletion_requested_at = %v", res.Msg.GetDeletionRequestedAt().AsTime())
			}
			if v, ok := info.Get("feature_disabled"); ok {
				t.Errorf("feature_disabled = %v on a deletion", v)
			}
		})
	}
}

func TestServer_DeleteAccount_ServiceError(t *testing.T) {
	lc := &fakeLifecycle{err: errors.New("boom")}
	s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: serverNow}, lc, 5*time.Minute)
	if _, err := s.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{})); err == nil {
		t.Fatal("service error swallowed")
	}
}

// TestServer_DeleteAccount_UsesTheTokenUID (IAM control C1): there is no uid in the request, and whatever the
// handler does is for the token's own uid.
func TestServer_DeleteAccount_UsesTheTokenUID(t *testing.T) {
	var req identityv1.DeleteAccountRequest
	fields := req.ProtoReflect().Descriptor().Fields()
	if fields.Len() != 1 || fields.Get(0).Name() != "idempotency_key" {
		t.Fatalf("DeleteAccountRequest has fields %v; it must never carry a uid (ADR-0011 C1)", fields)
	}
	lc := &fakeLifecycle{at: serverNow}
	s, ctx := lifecycleServer(t, authn.Claims{UID: "token-uid", AuthTime: serverNow}, lc, 5*time.Minute)
	if _, err := s.DeleteAccount(ctx, connect.NewRequest(&identityv1.DeleteAccountRequest{IdempotencyKey: "k-0123456789abcdef"})); err != nil {
		t.Fatal(err)
	}
	if lc.lastUID != "token-uid" {
		t.Errorf("deleted %q", lc.lastUID)
	}
}

// TestServer_RequestAccountExport_RecentSignIn: the export holds the whole account, so it needs the same recent
// sign-in as DeleteAccount, also on a replay (same key), and a rejection reaches no service call.
func TestServer_RequestAccountExport_RecentSignIn(t *testing.T) {
	tests := []struct {
		name     string
		authTime time.Time
		maxAge   time.Duration
		wantOK   bool
	}{
		{"fresh sign-in", serverNow.Add(-time.Minute), 5 * time.Minute, true},
		{"4m59s with the 5m default", serverNow.Add(-4*time.Minute - 59*time.Second), 5 * time.Minute, true},
		{"5m01s with the 5m default", serverNow.Add(-5*time.Minute - time.Second), 5 * time.Minute, false},
		{"6 minutes passes when the config says 10m", serverNow.Add(-6 * time.Minute), 10 * time.Minute, true},
		{"missing auth_time", time.Time{}, 5 * time.Minute, false},
		{"auth_time in the future beyond skew", serverNow.Add(time.Hour), 5 * time.Minute, false},
		{"max age left unset fails closed", serverNow.Add(-time.Second), 0, false},
	}
	for _, tt := range tests {
		// A second call with the same key is a replay: the gate applies to it as well.
		for _, call := range []string{"first call", "replay"} {
			t.Run(tt.name+"/"+call, func(t *testing.T) {
				lc := &fakeLifecycle{view: ExportView{ID: "exp-1", Status: ExportPending}}
				s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: tt.authTime}, lc, tt.maxAge)
				req := connect.NewRequest(&identityv1.RequestAccountExportRequest{IdempotencyKey: "k-0123456789abcdef"})
				if call == "replay" {
					if _, err := s.RequestAccountExport(ctx, req); (err == nil) != tt.wantOK {
						t.Fatalf("first call err = %v, wantOK %v", err, tt.wantOK)
					}
					lc.calls = 0
				}
				resp, err := s.RequestAccountExport(ctx, req)
				if tt.wantOK {
					if err != nil || resp.Msg.GetExportId() != "exp-1" || lc.calls != 1 || lc.lastUID != "uid-1" {
						t.Fatalf("resp = %v, err = %v, lifecycle = %+v", resp, err, lc)
					}
					return
				}
				var ae *apierr.Error
				if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED {
					t.Fatalf("err = %v, want FAILED_PRECONDITION + REAUTH_REQUIRED", err)
				}
				if lc.calls != 0 {
					t.Error("the service was reached with a stale sign-in")
				}
			})
		}
	}
}

// TestServer_GetAccountExport_StaleSignInStillWorks: the app polls GetAccountExport for longer than the sign-in
// window, so status polling must stay open (no error, no gate) even on a stale or missing auth_time.
func TestServer_GetAccountExport_StaleSignInStillWorks(t *testing.T) {
	lc := &fakeLifecycle{view: ExportView{ID: "exp-1", Status: ExportPending}}
	s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: serverNow.Add(-time.Hour)}, lc, 5*time.Minute)
	resp, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: "exp-1"}))
	if err != nil || resp.Msg.GetExportId() != "exp-1" || lc.calls != 1 {
		t.Fatalf("resp = %v, err = %v, lifecycle = %+v", resp, err, lc)
	}
	// No auth_time at all works too.
	ctx = authn.WithClaims(context.Background(), authn.Claims{UID: "uid-1"})
	if _, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: "exp-1"})); err != nil {
		t.Fatalf("missing auth_time: %v", err)
	}
}

// TestServer_GetAccountExport_URLNeedsRecentSignIn: status polling stays open, but the signed download URL (and its
// expiry) is released only to a recent sign-in — the app re-authenticates up front on the Download tap. The view is
// identical in every case; only the token's auth_time differs.
func TestServer_GetAccountExport_URLNeedsRecentSignIn(t *testing.T) {
	exp := serverNow.Add(7 * 24 * time.Hour)
	urlExp := serverNow.Add(15 * time.Minute)
	ready := ExportView{ID: "exp-1", Status: ExportReady, DownloadURL: "https://signed", URLExpiresAt: urlExp, ExpiresAt: exp}
	tests := []struct {
		name     string
		authTime time.Time
		maxAge   time.Duration
		wantURL  bool
	}{
		{"fresh sign-in releases the URL", serverNow.Add(-time.Minute), 5 * time.Minute, true},
		{"stale sign-in withholds the URL", serverNow.Add(-time.Hour), 5 * time.Minute, false},
		{"missing auth_time withholds the URL", time.Time{}, 5 * time.Minute, false},
		{"max age left unset fails closed (no URL)", serverNow.Add(-time.Second), 0, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			lc := &fakeLifecycle{view: ready}
			s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: tt.authTime}, lc, tt.maxAge)
			resp, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: "exp-1"}))
			if err != nil {
				t.Fatalf("status polling must never fail: %v", err)
			}
			if lc.lastWithURL != tt.wantURL {
				t.Errorf("lifecycle asked for a URL = %v, want %v", lc.lastWithURL, tt.wantURL)
			}
			m := resp.Msg
			// Status and the export's own expiry are always present: the app needs them to show "ready".
			if m.GetStatus() != identityv1.ExportStatus_EXPORT_STATUS_READY || !m.GetExpiresAt().AsTime().Equal(exp) {
				t.Fatalf("status/expiry withheld: %v", m)
			}
			if tt.wantURL {
				if m.GetDownloadUrl() != "https://signed" || !m.GetDownloadUrlExpiresAt().AsTime().Equal(urlExp) {
					t.Errorf("recent sign-in should release the URL, got %v", m)
				}
			} else if m.GetDownloadUrl() != "" || m.GetDownloadUrlExpiresAt() != nil {
				t.Errorf("stale sign-in must withhold the URL, got url=%q exp=%v", m.GetDownloadUrl(), m.GetDownloadUrlExpiresAt())
			}
		})
	}
}

// TestServer_GetAccountExport_SignsOnlyForRecentSignIn (A17): over the real Lifecycle, a READY poll signs the export URL
// only when the sign-in is recent enough to receive it. A stale poll never reaches the signer, so a broken signer cannot fail
// it, while a recent poll still surfaces the signer's error (the client asked for the URL and cannot get it).
func TestServer_GetAccountExport_SignsOnlyForRecentSignIn(t *testing.T) {
	tests := []struct {
		name       string
		authTime   time.Time
		signErr    error
		wantErr    bool
		wantURL    bool
		wantSigned int
	}{
		{"stale sign-in: no signing, no URL", serverNow.Add(-time.Hour), nil, false, false, 0},
		{"stale sign-in with a failing signer still succeeds", serverNow.Add(-time.Hour), errors.New("no signer"), false, false, 0},
		{"missing auth_time: no signing", time.Time{}, errors.New("no signer"), false, false, 0},
		{"recent sign-in: signed once, URL released", serverNow.Add(-time.Minute), nil, false, true, 1},
		{"recent sign-in with a failing signer is an error", serverNow.Add(-time.Minute), errors.New("no signer"), true, false, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			h := newHarness(t)
			id := expID("uid-1", expKey1)
			now := h.clock.Now()
			h.repo.exports[id] = &ExportDoc{ID: id, UID: "uid-1", Status: ExportReady, ObjectPath: id + ".json", CreatedAt: now, ExpireAt: now.Add(7 * 24 * time.Hour), UpdateTime: utOf(1)}
			h.objs.signErr = tt.signErr
			s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: tt.authTime}, h.l, 5*time.Minute)
			resp, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: id}))
			if tt.wantErr {
				if err == nil {
					t.Fatal("a recent poll swallowed the signer error")
				}
				return
			}
			if err != nil {
				t.Fatalf("poll failed: %v", err)
			}
			if got := len(h.objs.signed); got != tt.wantSigned {
				t.Errorf("signer calls = %d, want %d", got, tt.wantSigned)
			}
			m := resp.Msg
			if m.GetStatus() != identityv1.ExportStatus_EXPORT_STATUS_READY {
				t.Errorf("status = %v, want READY", m.GetStatus())
			}
			if gotURL := m.GetDownloadUrl() != ""; gotURL != tt.wantURL || (m.GetDownloadUrlExpiresAt() != nil) != tt.wantURL {
				t.Errorf("url = %q exp = %v, want URL %v", m.GetDownloadUrl(), m.GetDownloadUrlExpiresAt(), tt.wantURL)
			}
		})
	}
}

func TestServer_Exports(t *testing.T) {
	exp := serverNow.Add(7 * 24 * time.Hour)
	urlExp := serverNow.Add(15 * time.Minute)
	lc := &fakeLifecycle{view: ExportView{ID: "exp-1", Status: ExportReady, DownloadURL: "https://signed", URLExpiresAt: urlExp, ExpiresAt: exp}}
	s, ctx := lifecycleServer(t, authn.Claims{UID: "uid-1", AuthTime: serverNow}, lc, 5*time.Minute)

	r1, err := s.RequestAccountExport(ctx, connect.NewRequest(&identityv1.RequestAccountExportRequest{IdempotencyKey: "k-0123456789abcdef"}))
	if err != nil || r1.Msg.GetExportId() != "exp-1" || r1.Msg.GetStatus() != identityv1.ExportStatus_EXPORT_STATUS_READY || lc.lastUID != "uid-1" {
		t.Fatalf("RequestAccountExport = %v, %v (%+v)", r1, err, lc)
	}
	r2, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: "exp-1"}))
	if err != nil {
		t.Fatal(err)
	}
	m := r2.Msg
	if m.GetDownloadUrl() != "https://signed" || !m.GetDownloadUrlExpiresAt().AsTime().Equal(urlExp) || !m.GetExpiresAt().AsTime().Equal(exp) || lc.lastID != "exp-1" || lc.lastUID != "uid-1" {
		t.Errorf("GetAccountExport = %v (%+v)", m, lc)
	}

	// PENDING carries no URL expiry.
	lc.view = ExportView{ID: "exp-1", Status: ExportPending, ExpiresAt: exp}
	r3, _ := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{ExportId: "exp-1"}))
	if r3.Msg.GetDownloadUrlExpiresAt() != nil || r3.Msg.GetDownloadUrl() != "" {
		t.Errorf("PENDING response = %v", r3.Msg)
	}

	lc.err = errors.New("boom")
	if _, err := s.RequestAccountExport(ctx, connect.NewRequest(&identityv1.RequestAccountExportRequest{})); err == nil {
		t.Error("RequestAccountExport swallowed the error")
	}
	if _, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{})); err == nil {
		t.Error("GetAccountExport swallowed the error")
	}
}

// TestServer_Lifecycle_FlagOffExportsNeverReachTheService: with account_lifecycle off, neither export RPC reaches the
// lifecycle service. DeleteAccount is not behind the flag (TestServer_DeleteAccount_NotFlagGated).
func TestServer_Lifecycle_FlagOffExportsNeverReachTheService(t *testing.T) {
	lc := &fakeLifecycle{}
	s := NewServer(&fakeService{}, WithFlagChecker(fakeFlagChecker{}), WithLifecycle(lc), WithReauthMaxAge(5*time.Minute))
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-1", AuthTime: time.Now()})
	if _, err := s.RequestAccountExport(ctx, connect.NewRequest(&identityv1.RequestAccountExportRequest{})); err == nil {
		t.Error("RequestAccountExport ran with the flag off")
	}
	if _, err := s.GetAccountExport(ctx, connect.NewRequest(&identityv1.GetAccountExportRequest{})); err == nil {
		t.Error("GetAccountExport ran with the flag off")
	}
	if lc.calls != 0 {
		t.Errorf("the service was called %d times with the flag off", lc.calls)
	}
}

func TestToProtoExportStatus(t *testing.T) {
	tests := map[ExportStatus]identityv1.ExportStatus{
		ExportPending: identityv1.ExportStatus_EXPORT_STATUS_PENDING,
		ExportReady:   identityv1.ExportStatus_EXPORT_STATUS_READY,
		ExportFailed:  identityv1.ExportStatus_EXPORT_STATUS_FAILED,
		"":            identityv1.ExportStatus_EXPORT_STATUS_UNSPECIFIED,
	}
	for in, want := range tests {
		if got := toProtoExportStatus(in); got != want {
			t.Errorf("toProtoExportStatus(%q) = %v, want %v", in, got, want)
		}
	}
}
