package authn

import (
	"bytes"
	"context"
	"log/slog"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
)

func TestSessionAuditInterceptor(t *testing.T) {
	var buf bytes.Buffer
	ic := SessionAuditInterceptor(slog.New(slog.NewJSONHandler(&buf, &slog.HandlerOptions{Level: slog.LevelDebug})))
	reached := 0
	next := ic(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		reached++
		return nil, nil
	})
	call := func(c *Claims) {
		ctx := context.Background()
		if c != nil {
			ctx = WithClaims(ctx, *c)
		}
		if _, err := next(ctx, newSpecRequest("/svc/X")); err != nil {
			t.Fatal(err)
		}
	}
	t0 := time.Date(2026, 12, 15, 9, 0, 0, 0, time.UTC)
	alice := Claims{UID: "uid-alice-secret", SignInProvider: SignInProviderPassword, AuthTime: t0}

	call(&alice)
	call(&alice) // same session: no second line
	refreshed := alice
	refreshed.IssuedAt = t0.Add(time.Hour)
	call(&refreshed) // a token refresh keeps auth_time: no line
	again := alice
	again.AuthTime = t0.Add(2 * time.Hour)
	call(&again) // a new sign-in: a line
	older := alice
	older.AuthTime = t0.Add(-time.Hour)
	call(&older) // an older session seen late: no line
	call(nil)    // no claims: passes, no line

	if reached != 6 {
		t.Fatalf("handler reached %d times, want 6", reached)
	}
	out := buf.String()
	if n := strings.Count(out, `"auth_event":"session_started"`); n != 2 {
		t.Fatalf("session_started lines = %d, want 2:\n%s", n, out)
	}
	if strings.Contains(out, "uid-alice-secret") {
		t.Fatalf("the audit line leaked the raw uid:\n%s", out)
	}
	if !strings.Contains(out, `"provider":"password"`) {
		t.Fatalf("provider missing:\n%s", out)
	}
}
