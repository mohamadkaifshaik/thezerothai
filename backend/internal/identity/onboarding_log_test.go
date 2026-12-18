package identity

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// requestFields runs fn with a fresh RequestInfo and returns the fields it recorded.
func requestFields(t *testing.T, fn func(ctx context.Context)) map[string]any {
	t.Helper()
	ctx, info := logger.WithRequestInfo(context.Background())
	fn(ctx)
	out := map[string]any{}
	for _, a := range info.Fields() {
		out[a.Key] = a.Value.Any()
	}
	return out
}

// TestCreateProfile_LogsOutcome (onboarding audit, Phase D): every CreateProfile answer leaves account_op and
// outcome on the request log, so sign-ups, replays and refusals can be counted, and never the handle or name.
func TestCreateProfile_LogsOutcome(t *testing.T) {
	tests := []struct {
		name  string
		setup func(*fakeRepo, *service)
		uid   string
		key   string
		want  string
	}{
		{name: "created", uid: "uid-1", key: validKey, want: "created"},
		{name: "replay", uid: "uid-1", key: validKey, want: "replay", setup: func(_ *fakeRepo, s *service) {
			if _, err := s.CreateProfile(context.Background(), "uid-1", validKey, "alice", "Alice"); err != nil {
				t.Fatalf("first CreateProfile: %v", err)
			}
		}},
		{name: "handle taken", uid: "uid-2", key: validKey, want: "rejected:handle_taken", setup: func(_ *fakeRepo, s *service) {
			if _, err := s.CreateProfile(context.Background(), "uid-1", validKey, "alice", "Alice"); err != nil {
				t.Fatalf("first CreateProfile: %v", err)
			}
		}},
		{name: "bad key", uid: "uid-1", key: "short", want: "rejected:validation"},
		{name: "store error", uid: "uid-1", key: validKey, want: "error", setup: func(r *fakeRepo, _ *service) {
			r.createErr = errors.New("boom")
		}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			repo := newFakeRepo()
			svc := newTestService(repo)
			if tt.setup != nil {
				tt.setup(repo, svc)
			}
			got := requestFields(t, func(ctx context.Context) {
				_, _ = svc.CreateProfile(ctx, tt.uid, tt.key, "alice", "Alice")
			})
			if got["account_op"] != "create_profile" || got["outcome"] != tt.want {
				t.Fatalf("fields = %v, want account_op=create_profile outcome=%s", got, tt.want)
			}
			for k, v := range got {
				if v == "alice" || v == "Alice" || v == tt.uid {
					t.Errorf("field %s logs %q: no handle, name or uid on the request log", k, v)
				}
			}
		})
	}
}

// TestCheckHandleAvailability_LogsOutcome (onboarding audit, Phase D): the handle check logs handle_op and outcome,
// marks answers that made no read, and never logs the handle.
func TestCheckHandleAvailability_LogsOutcome(t *testing.T) {
	// Seeded in the store only, so nothing is cached and each check below reads it.
	repo := newFakeRepo()
	repo.handles["alice"] = "uid-1"
	repo.handles["heldone"] = HeldHandleOwner
	svc := newTestService(repo)

	tests := []struct {
		handle string
		want   string
	}{
		{"a!", "invalid:invalid_format"},
		{"admin", "invalid:reserved"},
		{"alice", "taken"},
		{"heldone", "held"},
		{"bobby", "available"},
	}
	for _, tt := range tests {
		t.Run(tt.handle, func(t *testing.T) {
			got := requestFields(t, func(ctx context.Context) {
				_, _, _ = svc.CheckHandleAvailability(ctx, tt.handle)
			})
			if got["handle_op"] != "check" || got["outcome"] != tt.want {
				t.Fatalf("fields = %v, want handle_op=check outcome=%s", got, tt.want)
			}
			for k, v := range got {
				if v == tt.handle {
					t.Errorf("field %s logs the handle", k)
				}
			}
		})
	}

	cached := newTestService(newFakeRepo())
	cached.cache.SetHandleFree("carol")
	got := requestFields(t, func(ctx context.Context) {
		_, _, _ = cached.CheckHandleAvailability(ctx, "carol")
	})
	if got["outcome"] != "available" || got["handle_check_cached"] != true {
		t.Fatalf("cached check fields = %v, want outcome=available handle_check_cached=true", got)
	}
}
