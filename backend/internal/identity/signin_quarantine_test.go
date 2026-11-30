package identity

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type stubBaselineProvider struct {
	cut   time.Time
	base  *AuthBaseline
	err   error
	calls atomic.Int64
}

func (p *stubBaselineProvider) SignInCutAndBaseline(context.Context, string) (time.Time, *AuthBaseline, error) {
	p.calls.Add(1)
	return p.cut, p.base, p.err
}

func errorReasonFromConnect(err error) commonv1.ErrorReason {
	var ce *connect.Error
	if !errors.As(err, &ce) {
		return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
	}
	for _, d := range ce.Details() {
		if v, verr := d.Value(); verr == nil {
			if ed, ok := v.(*commonv1.ErrorDetail); ok {
				return ed.GetReason()
			}
		}
	}
	return commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED
}

func TestSignInMethodInterceptor_Table(t *testing.T) {
	const (
		uid      = "uid-quarantine-secret-123"
		knownSub = "google-sub-known-secret"
		thiefSub = "apple-sub-thief-secret"
		rawEmail = "victim@example.com"
	)
	cut := time.Date(2026, 11, 29, 10, 0, 0, 0, time.UTC)
	afterCut := cut.Add(time.Minute)
	beforeCut := cut.Add(-time.Minute)

	v2GoogleOnly := &AuthBaseline{
		V:        AuthBaselineVersionV2,
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex(knownSub)}},
		Password: false,
	}
	v2PasswordTrue := &AuthBaseline{
		V:        AuthBaselineVersionV2,
		Password: true,
	}
	v1Baseline := &AuthBaseline{
		V:        AuthBaselineVersionV1,
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex(knownSub)}},
	}

	cases := []struct {
		name           string
		flagOn         bool
		mode           SignInQuarantineMode
		cut            time.Time
		base           *AuthBaseline
		providerErr    error
		claims         authn.Claims
		wantCode       connect.Code // 0 = pass
		wantReason     commonv1.ErrorReason
		wantNextCalled bool
		wantProvCalls  int64
		wantLogLevel   string
		wantLogMsg     string
		wantLogMode    string
	}{
		{
			name:           "flag off skips provider and computes nothing",
			flagOn:         false,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}}},
			wantNextCalled: true,
			wantProvCalls:  0,
		},
		{
			name:           "no cut passes even with unconfirmed method",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            time.Time{},
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}}},
			wantNextCalled: true,
			wantProvCalls:  1,
		},
		{
			name:           "auth_time before cut passes (handled by SessionCutInterceptor)",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: beforeCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}}},
			wantNextCalled: true,
			wantProvCalls:  1,
		},
		{
			name:           "cut with known federated subject passes",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: cut, SignInProvider: authn.SignInProviderGoogle, Identities: map[string][]string{authn.SignInProviderGoogle: {knownSub}}},
			wantNextCalled: true,
			wantProvCalls:  1,
		},
		{
			name:           "cut with unknown federated subject in monitor mode warns and passes",
			flagOn:         true,
			mode:           SignInQuarantineMonitor,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}, "email": {rawEmail}}},
			wantNextCalled: true,
			wantProvCalls:  1,
			wantLogLevel:   "WARN",
			wantLogMsg:     "sign_in_method_unconfirmed",
			wantLogMode:    "monitor",
		},
		{
			name:           "cut with unknown federated subject in enforce mode warns and refuses",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}, "email": {rawEmail}}},
			wantCode:       connect.CodeFailedPrecondition,
			wantReason:     commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
			wantNextCalled: false,
			wantProvCalls:  1,
			wantLogLevel:   "WARN",
			wantLogMsg:     "sign_in_method_unconfirmed",
			wantLogMode:    "enforce",
		},
		{
			name:           "cut with password on v1 baseline passes",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v1Baseline,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderPassword},
			wantNextCalled: true,
			wantProvCalls:  1,
		},
		{
			name:           "cut with password on v2 baseline password=true passes",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2PasswordTrue,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderPassword},
			wantNextCalled: true,
			wantProvCalls:  1,
		},
		{
			name:           "cut with password on v2 baseline password=false refuses in enforce",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           v2GoogleOnly,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderPassword, Identities: map[string][]string{"email": {rawEmail}}},
			wantCode:       connect.CodeFailedPrecondition,
			wantReason:     commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
			wantNextCalled: false,
			wantProvCalls:  1,
			wantLogLevel:   "WARN",
			wantLogMsg:     "sign_in_method_unconfirmed",
			wantLogMode:    "enforce",
		},
		{
			name:           "cut with nil baseline fails open with DEBUG sign_in_baseline_absent",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			cut:            cut,
			base:           nil,
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderApple, Identities: map[string][]string{authn.SignInProviderApple: {thiefSub}}},
			wantNextCalled: true,
			wantProvCalls:  1,
			wantLogLevel:   "DEBUG",
			wantLogMsg:     "sign_in_baseline_absent",
		},
		{
			name:           "provider error returns internal",
			flagOn:         true,
			mode:           SignInQuarantineEnforce,
			providerErr:    errors.New("firestore down"),
			claims:         authn.Claims{UID: uid, AuthTime: afterCut, SignInProvider: authn.SignInProviderGoogle},
			wantCode:       connect.CodeInternal,
			wantNextCalled: false,
			wantProvCalls:  1,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var logs bytes.Buffer
			log := slog.New(slog.NewJSONHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
			prov := &stubBaselineProvider{cut: tc.cut, base: tc.base, err: tc.providerErr}
			ic := SignInMethodInterceptor(prov, func(string) bool { return tc.flagOn }, tc.mode, log)

			nextCalled := false
			next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
				nextCalled = true
				return connect.NewResponse(&commonv1.ErrorDetail{}), nil
			}
			ctx := authn.WithClaims(context.Background(), tc.claims)
			_, err := ic(next)(ctx, connect.NewRequest(&commonv1.ErrorDetail{}))

			if nextCalled != tc.wantNextCalled {
				t.Errorf("nextCalled = %v, want %v (err=%v)", nextCalled, tc.wantNextCalled, err)
			}
			if prov.calls.Load() != tc.wantProvCalls {
				t.Errorf("provider calls = %d, want %d", prov.calls.Load(), tc.wantProvCalls)
			}
			if tc.wantCode == 0 {
				if err != nil {
					t.Fatalf("unexpected error: %v", err)
				}
			} else {
				if err == nil {
					t.Fatalf("expected error with code %v, got nil", tc.wantCode)
				}
				got := connect.CodeOf(err)
				var ae *apierr.Error
				if errors.As(err, &ae) {
					got = ae.Code
				}
				if got != tc.wantCode {
					t.Errorf("code = %v, want %v (err=%v)", got, tc.wantCode, err)
				}
				if tc.wantReason != commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED {
					if got := errorReasonFromConnect(err); got != tc.wantReason {
						t.Errorf("reason = %v, want %v", got, tc.wantReason)
					}
				}
			}

			rawLogs := logs.String()
			for _, forbidden := range []string{uid, knownSub, thiefSub, rawEmail} {
				if strings.Contains(rawLogs, forbidden) {
					t.Errorf("log leaked sensitive value %q: %s", forbidden, rawLogs)
				}
			}
			if tc.wantLogMsg == "" {
				if strings.TrimSpace(rawLogs) != "" {
					t.Errorf("expected no logs, got %s", rawLogs)
				}
				return
			}
			var line map[string]any
			if jerr := json.Unmarshal(bytes.TrimSpace(logs.Bytes()), &line); jerr != nil {
				t.Fatalf("parse log %q: %v", rawLogs, jerr)
			}
			if line["level"] != tc.wantLogLevel || line["msg"] != tc.wantLogMsg {
				t.Errorf("log = %v, want level=%s msg=%s", line, tc.wantLogLevel, tc.wantLogMsg)
			}
			if line["uid_hash"] == "" || line["uid_hash"] == nil {
				t.Errorf("log missing uid_hash: %v", line)
			}
			if tc.wantLogMode != "" {
				if line["mode"] != tc.wantLogMode {
					t.Errorf("log mode = %v, want %q", line["mode"], tc.wantLogMode)
				}
				if line["provider"] != tc.claims.SignInProvider {
					t.Errorf("log provider = %v, want %q", line["provider"], tc.claims.SignInProvider)
				}
			}
		})
	}
}

func TestService_SignInCutAndBaseline_ReusesProfileCache(t *testing.T) {
	repo := newFakeRepo()
	cut := time.Date(2026, 11, 29, 10, 0, 0, 0, time.UTC)
	base := &AuthBaseline{
		V:        AuthBaselineVersionV2,
		Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}},
	}
	repo.profiles["uid-cache"] = Profile{
		UserID:             "uid-cache",
		Handle:             "cacheuser",
		HandleLower:        "cacheuser",
		Status:             AccountStatusActive,
		SessionsValidAfter: cut,
		AuthBaselineEnc:    encodeAuthBaseline(base),
	}
	svc := New(repo, NewCache(time.Minute), time.Hour).(*service)

	// First call: SessionCutInterceptor warms the profile cache (1 repo read).
	gotCut, err := svc.SessionsValidAfter(context.Background(), "uid-cache")
	if err != nil || !gotCut.Equal(cut) {
		t.Fatalf("SessionsValidAfter = %v, %v", gotCut, err)
	}
	readsAfterCut := repo.getProfileCalls

	// Second call: SignInCutAndBaseline hits the cache (0 extra repo reads).
	c2, b2, err := svc.SignInCutAndBaseline(context.Background(), "uid-cache")
	if err != nil || !c2.Equal(cut) || b2 == nil || !b2.TrustsFederatedSubject(authn.SignInProviderGoogle, "g-sub-1") {
		t.Fatalf("SignInCutAndBaseline = %v, %+v, %v", c2, b2, err)
	}
	if repo.getProfileCalls != readsAfterCut {
		t.Errorf("SignInCutAndBaseline added %d repo reads, want 0", repo.getProfileCalls-readsAfterCut)
	}

	// Third call: SignInMethodTrusted hits the same cache (0 extra repo reads).
	trustedCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            "uid-cache",
		SignInProvider: authn.SignInProviderGoogle,
		Identities:     map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
	})
	if ok, err := svc.SignInMethodTrusted(trustedCtx); err != nil || !ok {
		t.Fatalf("SignInMethodTrusted(trusted) = %v, %v; want true, nil", ok, err)
	}
	untrustedCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            "uid-cache",
		SignInProvider: authn.SignInProviderApple,
		Identities:     map[string][]string{authn.SignInProviderApple: {"a-thief"}},
	})
	if ok, err := svc.SignInMethodTrusted(untrustedCtx); err != nil || ok {
		t.Fatalf("SignInMethodTrusted(untrusted) = %v, %v; want false, nil", ok, err)
	}
	if repo.getProfileCalls != readsAfterCut {
		t.Errorf("SignInMethodTrusted added %d repo reads, want 0", repo.getProfileCalls-readsAfterCut)
	}

	// Missing profile fails open (no error, trusted=true, zero cut).
	if c3, b3, err := svc.SignInCutAndBaseline(context.Background(), "uid-missing"); err != nil || !c3.IsZero() || b3 != nil {
		t.Fatalf("SignInCutAndBaseline(missing) = %v, %+v, %v; want zero, nil, nil", c3, b3, err)
	}
	missingCtx := authn.WithClaims(context.Background(), authn.Claims{
		UID:            "uid-missing",
		SignInProvider: authn.SignInProviderApple,
	})
	if ok, err := svc.SignInMethodTrusted(missingCtx); err != nil || !ok {
		t.Fatalf("SignInMethodTrusted(missing) = %v, %v; want true, nil", ok, err)
	}
}
