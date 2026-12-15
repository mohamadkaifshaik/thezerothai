package authn_test

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// errVerifier refuses every token with err.
type errVerifier struct{ err error }

func (v errVerifier) VerifyIDToken(context.Context, string) (authn.Claims, error) {
	return authn.Claims{}, v.err
}

// TestIDTokenInterceptor_LogsWhyATokenFailed: audit P2-8, every refusal names its reason on the request line.
func TestIDTokenInterceptor_LogsWhyATokenFailed(t *testing.T) {
	cases := []struct {
		name     string
		verifier authn.IDTokenVerifier
		headers  map[string]string
		want     string
	}{
		{"missing", fakeIDTokenVerifier{}, nil, "missing"},
		{"plain error is invalid", fakeIDTokenVerifier{}, map[string]string{"Authorization": "Bearer garbage"}, "invalid"},
		{"expired", errVerifier{&authn.TokenFailure{Reason: "expired", Err: errors.New("exp")}}, map[string]string{"Authorization": "Bearer x"}, "expired"},
		{"revoked", errVerifier{&authn.TokenFailure{Reason: "revoked", Err: errors.New("rev")}}, map[string]string{"Authorization": "Bearer x"}, "revoked"},
		{"empty reason is invalid", errVerifier{&authn.TokenFailure{Err: errors.New("x")}}, map[string]string{"Authorization": "Bearer x"}, "invalid"},
		{"uid format", fakeIDTokenVerifier{tokens: map[string]authn.Claims{"good": {UID: "a_b"}}}, map[string]string{"Authorization": "Bearer good"}, "uid_format"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var info *logger.RequestInfo
			srv := newServer(t, seedRequestInfo(&info), authn.IDTokenInterceptor(tc.verifier))
			if err := call(t, srv, tc.headers); err == nil {
				t.Fatal("expected a refusal")
			}
			if info == nil {
				t.Fatal("no RequestInfo")
			}
			if got, _ := info.Get("auth_fail"); got != tc.want {
				t.Errorf("auth_fail = %v, want %q", got, tc.want)
			}
		})
	}
}

// TestIDTokenInterceptor_NoAuthFailOnSuccess: a good token leaves the field unset, so the counter only sees refusals.
func TestIDTokenInterceptor_NoAuthFailOnSuccess(t *testing.T) {
	var info *logger.RequestInfo
	v := fakeIDTokenVerifier{tokens: map[string]authn.Claims{"good": {UID: "uid-1"}}}
	srv := newServer(t, seedRequestInfo(&info), authn.IDTokenInterceptor(v))
	if err := call(t, srv, map[string]string{"Authorization": "Bearer good"}); err != nil {
		t.Fatal(err)
	}
	if got, ok := info.Get("auth_fail"); ok {
		t.Errorf("auth_fail = %v on success, want unset", got)
	}
}
