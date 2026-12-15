package authn

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

var (
	revT0  = time.Date(2026, 12, 15, 9, 0, 0, 0, time.UTC)
	revGap = 12 * time.Minute
)

func TestTokenValidityRevoked(t *testing.T) {
	signedIn := Claims{UID: "u1", AuthTime: revT0, IssuedAt: revT0.Add(10 * time.Minute)}
	for _, tc := range []struct {
		name   string
		v      TokenValidity
		claims Claims
		want   bool
	}{
		{"never revoked", TokenValidity{}, signedIn, false},
		{"disabled", TokenValidity{Disabled: true}, signedIn, true},
		{"no iat fails closed", TokenValidity{}, Claims{UID: "u1", AuthTime: revT0}, true},
		{"minted after the revoke", TokenValidity{ValidAfter: revT0.Add(5 * time.Minute)}, signedIn, false},
		{"minted in the same second as the revoke", TokenValidity{ValidAfter: signedIn.IssuedAt.Add(400 * time.Millisecond)}, signedIn, false},
		{"minted before a password change, no cut", TokenValidity{ValidAfter: revT0.Add(20 * time.Minute)}, signedIn, true},
		{
			"minted before the API's own revoke, on the kept side of its cut",
			TokenValidity{ValidAfter: revT0.Add(20 * time.Minute), SessionsValidAfter: revT0.Add(10 * time.Minute)},
			Claims{UID: "u1", AuthTime: revT0.Add(10 * time.Minute), IssuedAt: revT0.Add(15 * time.Minute)},
			false,
		},
		{
			"before the cut (the removed session)",
			TokenValidity{ValidAfter: revT0.Add(20 * time.Minute), SessionsValidAfter: revT0.Add(10 * time.Minute)},
			Claims{UID: "u1", AuthTime: revT0, IssuedAt: revT0.Add(15 * time.Minute)},
			true,
		},
		{
			"a revoke long after the last cut (password change later)",
			TokenValidity{ValidAfter: revT0.Add(2 * time.Hour), SessionsValidAfter: revT0.Add(10 * time.Minute)},
			Claims{UID: "u1", AuthTime: revT0.Add(10 * time.Minute), IssuedAt: revT0.Add(time.Hour)},
			true,
		},
		{
			"cut explains the revoke but there is no auth_time",
			TokenValidity{ValidAfter: revT0.Add(20 * time.Minute), SessionsValidAfter: revT0.Add(10 * time.Minute)},
			Claims{UID: "u1", IssuedAt: revT0.Add(15 * time.Minute)},
			true,
		},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.v.Revoked(tc.claims, revGap); got != tc.want {
				t.Errorf("Revoked = %v, want %v", got, tc.want)
			}
		})
	}
}

type fakeValidity struct {
	cached, fresh TokenValidity
	cachedErr     error
	freshErr      error
	calls         []bool // the fresh argument of each call
}

func (f *fakeValidity) TokenValidity(_ context.Context, _ string, fresh bool) (TokenValidity, error) {
	f.calls = append(f.calls, fresh)
	if fresh {
		return f.fresh, f.freshErr
	}
	return f.cached, f.cachedErr
}

// specRequest is a request whose Spec names a procedure (connect.NewRequest leaves it empty).
type specRequest struct {
	*connect.Request[commonv1.ErrorDetail]
	procedure string
}

func (r specRequest) Spec() connect.Spec { return connect.Spec{Procedure: r.procedure} }

func newSpecRequest(procedure string) connect.AnyRequest {
	return specRequest{Request: connect.NewRequest(&commonv1.ErrorDetail{}), procedure: procedure}
}

const (
	procSensitive = "/svc/Sensitive"
	procOther     = "/svc/Other"
)

func runRevocation(t *testing.T, p TokenValidityProvider, everyCall bool, proc string, claims *Claims) (bool, error) {
	t.Helper()
	ic, err := NewRevocationInterceptor(p, map[string]struct{}{procSensitive: {}}, func() bool { return everyCall }, revGap)
	if err != nil {
		t.Fatal(err)
	}
	reached := false
	next := connect.UnaryFunc(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		reached = true
		return nil, nil
	})
	ctx := context.Background()
	if claims != nil {
		ctx = WithClaims(ctx, *claims)
	}
	_, err = ic(next)(ctx, newSpecRequest(proc))
	return reached, err
}

func wantSessionEnded(t *testing.T, err error) {
	t.Helper()
	var ae *apierr.Error
	if connect.CodeOf(err) != connect.CodeUnauthenticated && !(errors.As(err, &ae) && ae.Code == connect.CodeUnauthenticated) {
		t.Fatalf("err = %v, want UNAUTHENTICATED", err)
	}
	if errors.As(err, &ae) && ae.Reason != commonv1.ErrorReason_ERROR_REASON_SESSION_ENDED {
		t.Fatalf("reason = %v, want SESSION_ENDED", ae.Reason)
	}
}

func TestRevocationInterceptor(t *testing.T) {
	live := Claims{UID: "u1", AuthTime: revT0, IssuedAt: revT0.Add(time.Minute)}
	revoked := TokenValidity{ValidAfter: revT0.Add(time.Hour)}

	t.Run("needs a provider", func(t *testing.T) {
		if _, err := NewRevocationInterceptor(nil, nil, nil, revGap); !errors.Is(err, ErrNoTokenValidityProvider) {
			t.Fatalf("err = %v, want ErrNoTokenValidityProvider", err)
		}
	})

	t.Run("sensitive: fresh read, valid passes", func(t *testing.T) {
		p := &fakeValidity{}
		reached, err := runRevocation(t, p, false, procSensitive, &live)
		if err != nil || !reached {
			t.Fatalf("reached=%v err=%v", reached, err)
		}
		if len(p.calls) != 1 || !p.calls[0] {
			t.Fatalf("calls = %v, want one fresh read", p.calls)
		}
	})

	t.Run("sensitive: revoked is SESSION_ENDED", func(t *testing.T) {
		reached, err := runRevocation(t, &fakeValidity{fresh: revoked}, false, procSensitive, &live)
		if reached {
			t.Fatal("handler reached")
		}
		wantSessionEnded(t, err)
	})

	t.Run("sensitive: Auth error fails closed", func(t *testing.T) {
		reached, err := runRevocation(t, &fakeValidity{freshErr: errors.New("down")}, false, procSensitive, &live)
		if reached || connect.CodeOf(err) != connect.CodeUnavailable {
			t.Fatalf("reached=%v err=%v, want UNAVAILABLE", reached, err)
		}
	})

	t.Run("other procedure, every-call off: no read", func(t *testing.T) {
		p := &fakeValidity{cached: revoked, fresh: revoked}
		reached, err := runRevocation(t, p, false, procOther, &live)
		if err != nil || !reached || len(p.calls) != 0 {
			t.Fatalf("reached=%v err=%v calls=%v", reached, err, p.calls)
		}
	})

	t.Run("other procedure, every-call on: cached read passes", func(t *testing.T) {
		p := &fakeValidity{}
		reached, err := runRevocation(t, p, true, procOther, &live)
		if err != nil || !reached || len(p.calls) != 1 || p.calls[0] {
			t.Fatalf("reached=%v err=%v calls=%v", reached, err, p.calls)
		}
	})

	t.Run("every-call: a cached 'revoked' is confirmed fresh before refusing", func(t *testing.T) {
		p := &fakeValidity{cached: revoked, fresh: TokenValidity{}}
		reached, err := runRevocation(t, p, true, procOther, &live)
		if err != nil || !reached {
			t.Fatalf("stale cache refused: reached=%v err=%v", reached, err)
		}
		if len(p.calls) != 2 || p.calls[0] || !p.calls[1] {
			t.Fatalf("calls = %v, want cached then fresh", p.calls)
		}
		p = &fakeValidity{cached: revoked, fresh: revoked}
		reached, err = runRevocation(t, p, true, procOther, &live)
		if reached {
			t.Fatal("confirmed revoke reached the handler")
		}
		wantSessionEnded(t, err)
	})

	t.Run("deletion replay: only listed procedures, only while DELETING", func(t *testing.T) {
		run := func(v TokenValidity, proc string) (bool, error) {
			t.Helper()
			ic, err := NewRevocationInterceptor(&fakeValidity{fresh: v}, map[string]struct{}{procSensitive: {}, procOther: {}},
				nil, revGap, DeletionReplayProcedures(procSensitive))
			if err != nil {
				t.Fatal(err)
			}
			reached := false
			_, err = ic(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
				reached = true
				return nil, nil
			})(WithClaims(context.Background(), live), newSpecRequest(proc))
			return reached, err
		}
		deleting := TokenValidity{Disabled: true, ValidAfter: revT0.Add(time.Hour), DeletionPending: true}
		if reached, err := run(deleting, procSensitive); err != nil || !reached {
			t.Fatalf("replay while DELETING: reached=%v err=%v", reached, err)
		}
		reached, err := run(deleting, procOther)
		if reached {
			t.Fatal("unlisted procedure reached the handler while DELETING")
		}
		wantSessionEnded(t, err)
		reached, err = run(TokenValidity{Disabled: true}, procSensitive)
		if reached {
			t.Fatal("disabled account without a pending deletion reached the handler")
		}
		wantSessionEnded(t, err)
	})

	t.Run("every-call: Auth error fails open", func(t *testing.T) {
		reached, err := runRevocation(t, &fakeValidity{cachedErr: errors.New("down")}, true, procOther, &live)
		if err != nil || !reached {
			t.Fatalf("reached=%v err=%v, want pass", reached, err)
		}
		reached, err = runRevocation(t, &fakeValidity{cached: revoked, freshErr: errors.New("down")}, true, procOther, &live)
		if err != nil || !reached {
			t.Fatalf("confirm failed: reached=%v err=%v, want pass", reached, err)
		}
	})

	t.Run("no claims passes through", func(t *testing.T) {
		p := &fakeValidity{fresh: revoked}
		reached, err := runRevocation(t, p, true, procSensitive, nil)
		if err != nil || !reached || len(p.calls) != 0 {
			t.Fatalf("reached=%v err=%v calls=%v", reached, err, p.calls)
		}
	})
}
