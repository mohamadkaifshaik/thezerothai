package apiserver

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

func TestPreviewMediaSignsServingReferences(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	var calls int
	fail := false
	p := newPreviewMedia(base, func(_ context.Context, object string, ttl time.Duration) (string, error) {
		calls++
		if ttl != webPreviewSignedURLTTL {
			t.Fatalf("ttl %s, want %s", ttl, webPreviewSignedURLTTL)
		}
		if fail {
			return "", errors.New("signBlob unavailable")
		}
		return "signed:" + object, nil
	}, nil)
	ctx := context.Background()
	ref := base + "/m/1234567890123456789-0123456789abcdef0123456789abcdef_t.webp"

	if got := p.signed(ctx, ref); got != "signed:m/1234567890123456789-0123456789abcdef0123456789abcdef_t.webp" {
		t.Fatalf("got %q", got)
	}
	if got := p.signed(ctx, ref); got == "" || calls != 1 {
		t.Fatalf("second read should hit the cache: %q after %d calls", got, calls)
	}
	for _, raw := range []string{"", "https://lh3.googleusercontent.com/a/photo", base + "/m/../secret", base + "/u/uid/1234567890123456789.jpg"} {
		if got := p.signed(ctx, raw); got != raw {
			t.Fatalf("non-media reference %q rewritten to %q", raw, got)
		}
	}
	fail = true
	if got := p.signed(ctx, base+"/m/9876543210987654321.jpg"); got != "" {
		t.Fatalf("an unsignable reference must be blanked, never served unsigned: %q", got)
	}
	if calls != 2 {
		t.Fatalf("signed %d times, want 2", calls)
	}
}

// A post of twenty photos has forty references. They are signed together, and all of them share one budget: when IAM is slow
// the page goes out with its fallbacks instead of waiting for each in turn.
func TestPreviewMediaSignsAPageTogether(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	page := func(kind string, n int) []string {
		refs := make([]string, n)
		for i := range refs {
			refs[i] = fmt.Sprintf("%s/m/%s%018d.jpg", base, kind, i)
		}
		return refs
	}
	slow := func(delay time.Duration) previewMedia {
		return newPreviewMedia(base, func(ctx context.Context, object string, _ time.Duration) (string, error) {
			select {
			case <-time.After(delay):
				return "signed:" + object, nil
			case <-ctx.Done():
				return "", ctx.Err()
			}
		}, nil)
	}

	start := time.Now()
	refs := append(page("1", 40), "", "https://lh3.googleusercontent.com/a/photo")
	got := slow(20*time.Millisecond).signAll(context.Background(), refs...)
	if took := time.Since(start); took > 400*time.Millisecond {
		t.Errorf("40 references took %s, want them signed together", took.Round(time.Millisecond))
	}
	for _, raw := range refs[:40] {
		if got[raw] != "signed:"+strings.TrimPrefix(raw, base+"/") {
			t.Fatalf("%s = %q, want it signed", raw, got[raw])
		}
	}
	if got[""] != "" || got[refs[41]] != refs[41] {
		t.Errorf("references outside the bucket were rewritten: %q %q", got[""], got[refs[41]])
	}

	p := slow(time.Minute)
	p.budget = 50 * time.Millisecond
	start = time.Now()
	for raw, u := range p.signAll(context.Background(), page("2", 40)...) {
		if u != "" {
			t.Fatalf("%s = %q, want blank: it was not signed in time", raw, u)
		}
	}
	if took := time.Since(start); took > time.Second {
		t.Errorf("a page whose references cannot be signed took %s, want its 50ms budget", took.Round(time.Millisecond))
	}
}

func TestPreviewMediaWithoutSignerKeepsReferences(t *testing.T) {
	p := newPreviewMedia("http://localhost:9199/media", nil, nil)
	ref := "http://localhost:9199/media/m/1234567890123456789.jpg"
	if got := p.signed(context.Background(), ref); got != ref {
		t.Fatalf("local previews serve references as they are, got %q", got)
	}
}

func TestPreviewMediaSignerFollowsTheAppInterceptor(t *testing.T) {
	m := &mediaModule{delivery: newMediaDelivery("https://x", func(context.Context, string, time.Duration) (string, error) { return "", nil })}
	for env, want := range map[string]bool{"prod": true, "dev": true, "local": false, "test": false} {
		if got := previewMediaSigner(config.Config{Env: env}, m) != nil; got != want {
			t.Errorf("env %s: signer set %v, want %v", env, got, want)
		}
	}
	if previewMediaSigner(config.Config{Env: "prod"}, nil) != nil {
		t.Error("no media module must mean no signer")
	}
}

// The preview signature must outlive the caches in front of it (HTML s-maxage 300 s, /og/media/ redirect 10 min).
func TestPreviewSignedURLOutlivesItsCaches(t *testing.T) {
	if left := webPreviewSignedURLTTL - webPreviewSignCacheTTL; left < 10*time.Minute+5*time.Minute {
		t.Fatalf("a cached preview URL can have only %s left", left)
	}
}
