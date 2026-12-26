package identity

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type recordingEnder struct {
	uid      string
	authTime time.Time
	reason   string
	cut      time.Time
	err      error
	calls    int
}

func (r *recordingEnder) EndOtherSessions(_ context.Context, uid string, authTime time.Time, reason string) (time.Time, error) {
	r.calls++
	r.uid, r.authTime, r.reason = uid, authTime, reason
	return r.cut, r.err
}

func endSessionsCtx(authTime time.Time) context.Context {
	return authn.WithClaims(context.Background(), authn.Claims{UID: "u1", SignInProvider: authn.SignInProviderPassword,
		EmailVerified: true, AuthTime: authTime, IssuedAt: authTime})
}

func TestServerEndOtherSessions(t *testing.T) {
	now := cutT1
	clock := func() time.Time { return now }
	req := connect.NewRequest(&identityv1.EndOtherSessionsRequest{Reason: identityv1.EndSessionsReason_END_SESSIONS_REASON_PASSWORD_CHANGED})

	t.Run("recent sign-in: the token's auth_time is the cut", func(t *testing.T) {
		e := &recordingEnder{cut: now.Add(-time.Minute)}
		s := NewServer(nil, WithFlagChecker(signOutOn{}), WithSessionEnder(e), WithReauthMaxAge(5*time.Minute), WithClock(clock))
		resp, err := s.EndOtherSessions(endSessionsCtx(now.Add(-time.Minute)), req)
		if err != nil {
			t.Fatal(err)
		}
		if e.uid != "u1" || !e.authTime.Equal(now.Add(-time.Minute)) || e.reason != EndSessionsReasonPasswordChanged {
			t.Fatalf("ender got uid=%q authTime=%v reason=%q", e.uid, e.authTime, e.reason)
		}
		if !resp.Msg.GetSessionsValidAfter().AsTime().Equal(e.cut) {
			t.Fatalf("sessions_valid_after = %v, want %v", resp.Msg.GetSessionsValidAfter().AsTime(), e.cut)
		}
	})

	t.Run("stale sign-in: REAUTH_REQUIRED, nothing written", func(t *testing.T) {
		e := &recordingEnder{}
		s := NewServer(nil, WithFlagChecker(signOutOn{}), WithSessionEnder(e), WithReauthMaxAge(5*time.Minute), WithClock(clock))
		_, err := s.EndOtherSessions(endSessionsCtx(now.Add(-time.Hour)), req)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_REAUTH_REQUIRED {
			t.Fatalf("err = %v, want REAUTH_REQUIRED", err)
		}
		if e.calls != 0 {
			t.Fatalf("ender calls = %d, want 0", e.calls)
		}
	})

	t.Run("unwired: Unimplemented", func(t *testing.T) {
		s := NewServer(nil, WithFlagChecker(signOutOn{}), WithReauthMaxAge(5*time.Minute), WithClock(clock))
		_, err := s.EndOtherSessions(endSessionsCtx(now), req)
		if connect.CodeOf(err) != connect.CodeUnimplemented {
			t.Fatalf("err = %v, want Unimplemented", err)
		}
	})

	t.Run("no claims: Unauthenticated", func(t *testing.T) {
		s := NewServer(nil, WithFlagChecker(signOutOn{}), WithSessionEnder(&recordingEnder{}), WithReauthMaxAge(5*time.Minute), WithClock(clock))
		_, err := s.EndOtherSessions(context.Background(), req)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeUnauthenticated {
			t.Fatalf("err = %v, want Unauthenticated", err)
		}
	})
}

// signOutOn turns device_sign_out on for everyone.
type signOutOn struct{}

func (signOutOn) Enabled(_, name string) bool { return name == DeviceSignOutFlag }

// TestServerEndOtherSessions_FlagOff: with device_sign_out off (or no flag checker) the RPC is FEATURE_DISABLED and
// writes nothing.
func TestServerEndOtherSessions_FlagOff(t *testing.T) {
	now := cutT1
	req := connect.NewRequest(&identityv1.EndOtherSessionsRequest{})
	for name, fc := range map[string]FlagChecker{"no checker": nil, "off": &flipFlags{off: true}} {
		t.Run(name, func(t *testing.T) {
			e := &recordingEnder{}
			opts := []ServerOption{WithSessionEnder(e), WithReauthMaxAge(5 * time.Minute), WithClock(func() time.Time { return now })}
			if fc != nil {
				opts = append(opts, WithFlagChecker(fc))
			}
			_, err := NewServer(nil, opts...).EndOtherSessions(endSessionsCtx(now), req)
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
				t.Fatalf("err = %v, want FEATURE_DISABLED", err)
			}
			if e.calls != 0 {
				t.Fatalf("ender calls = %d, want 0", e.calls)
			}
		})
	}
}

func TestEndSessionsReason(t *testing.T) {
	for in, want := range map[identityv1.EndSessionsReason]string{
		identityv1.EndSessionsReason_END_SESSIONS_REASON_UNSPECIFIED:      EndSessionsReasonUnspecified,
		identityv1.EndSessionsReason_END_SESSIONS_REASON_PASSWORD_CHANGED: EndSessionsReasonPasswordChanged,
		identityv1.EndSessionsReason_END_SESSIONS_REASON_USER_REQUESTED:   EndSessionsReasonUserRequested,
		identityv1.EndSessionsReason(99):                                  EndSessionsReasonUnspecified,
	} {
		if got := endSessionsReason(in); got != want {
			t.Errorf("endSessionsReason(%v) = %q, want %q", in, got, want)
		}
	}
}

// TestEndOtherSessions_DropsTheirPush: the ended sessions' push registrations go with them, up to the stored cut; a failed
// drop is UNAVAILABLE, and the call sent again drops again.
func TestEndOtherSessions_DropsTheirPush(t *testing.T) {
	repo := newFakeRepo()
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive}
	push := &fakePushDrops{err: errors.New("down")}
	s := New(repo, NewCache(time.Minute), time.Hour, WithPushDrop(push)).(*service)
	ctx := context.Background()

	_, err := s.EndOtherSessions(ctx, "u1", cutT1, EndSessionsReasonUserRequested)
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeUnavailable {
		t.Fatalf("failed drop = %v, want UNAVAILABLE", err)
	}
	if !repo.profiles["u1"].SessionsValidAfter.Equal(cutT1) {
		t.Error("the sessions are not ended")
	}
	push.err = nil
	if _, err := s.EndOtherSessions(ctx, "u1", cutT1, EndSessionsReasonUserRequested); err != nil {
		t.Fatal(err)
	}
	want := fmt.Sprintf("u1 before %d", cutT1.Unix())
	if !slices.Equal(push.calls, []string{want, want}) {
		t.Errorf("drops = %v, want %q twice", push.calls, want)
	}
}
