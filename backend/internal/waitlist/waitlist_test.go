package waitlist

import (
	"context"
	"strings"
	"testing"
	"time"
)

func TestNormalizeEmail(t *testing.T) {
	ok := map[string]string{
		"  Person@Example.COM ":     "person@example.com",
		"a.b+tag@mail.example.in":   "a.b+tag@mail.example.in",
		"first_last@sub-domain.org": "first_last@sub-domain.org",
	}
	for in, want := range ok {
		got, err := NormalizeEmail(in)
		if err != nil || got != want {
			t.Errorf("NormalizeEmail(%q) = %q, %v; want %q", in, got, err, want)
		}
	}
	bad := []string{
		"", "plain", "@example.com", "a@", "a@localhost", "a@example", "a@example.c",
		"Name <a@example.com>", "a b@example.com", "a@-example.com", "a@example-.com", "a@exa..mple.com",
		"a@[127.0.0.1]", "ü@example.com", "a@exa\nmple.com", "a@example.com,b@example.com",
		strings.Repeat("x", 65) + "@example.com", "a@" + strings.Repeat("x", 250) + ".com",
	}
	for _, in := range bad {
		if got, err := NormalizeEmail(in); err == nil {
			t.Errorf("NormalizeEmail(%q) = %q, want error", in, got)
		}
	}
}

func TestDocIDHidesEmail(t *testing.T) {
	id := DocID("person@example.com")
	if !strings.HasPrefix(id, "e_") || len(id) != 66 || strings.Contains(id, "person") {
		t.Fatalf("DocID = %q", id)
	}
	if DocID("person@example.com") != id {
		t.Fatal("DocID not stable")
	}
}

func TestParsePlatformAndMerge(t *testing.T) {
	for _, s := range []string{"android", "IOS", " both "} {
		if _, ok := ParsePlatform(s); !ok {
			t.Errorf("ParsePlatform(%q) rejected", s)
		}
	}
	for _, s := range []string{"", "web", "windows"} {
		if _, ok := ParsePlatform(s); ok {
			t.Errorf("ParsePlatform(%q) accepted", s)
		}
	}
	cases := []struct{ a, b, want Platform }{
		{"", Android, Android}, {Android, Android, Android}, {Android, IOS, Both}, {IOS, Both, Both}, {Both, Android, Both},
	}
	for _, c := range cases {
		if got := Merge(c.a, c.b); got != c.want {
			t.Errorf("Merge(%q,%q) = %q, want %q", c.a, c.b, got, c.want)
		}
	}
}

func TestNormalizeSource(t *testing.T) {
	if NormalizeSource("HERO_PLAY") != "hero_play" || NormalizeSource("<script>") != SourceLanding || NormalizeSource("") != SourceLanding {
		t.Fatal("NormalizeSource")
	}
}

func TestJoinIsIdempotentAndMergesPlatform(t *testing.T) {
	ctx := context.Background()
	m := NewMemoryStore()
	t0 := time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)
	out, err := m.Join(ctx, Signup{Email: "a@example.com", Platform: Android, Source: "hero_play"}, t0)
	if err != nil || !out.Created || out.Platform != Android {
		t.Fatalf("first join = %+v, %v", out, err)
	}
	out, _ = m.Join(ctx, Signup{Email: "a@example.com", Platform: Android, Source: "footer"}, t0.Add(time.Hour))
	if out.Created || out.Platform != Android {
		t.Fatalf("repeat join = %+v", out)
	}
	e, _ := m.Get("a@example.com")
	if e.Source != "hero_play" || !e.UpdatedAt.Equal(t0) || !e.CreatedAt.Equal(t0) {
		t.Fatalf("repeat join changed the entry: %+v", e)
	}
	out, _ = m.Join(ctx, Signup{Email: "a@example.com", Platform: IOS}, t0.Add(2*time.Hour))
	if out.Created || out.Platform != Both {
		t.Fatalf("other-platform join = %+v", out)
	}
	if c, _ := m.Counts(ctx); c[Both] != 1 || c[Android] != 0 {
		t.Fatalf("counts = %v", c)
	}
}

func TestPendingAndMarkNotified(t *testing.T) {
	ctx := context.Background()
	m := NewMemoryStore()
	t0 := time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)
	_, _ = m.Join(ctx, Signup{Email: "a@example.com", Platform: Android}, t0)
	_, _ = m.Join(ctx, Signup{Email: "i@example.com", Platform: IOS}, t0.Add(time.Minute))
	_, _ = m.Join(ctx, Signup{Email: "b@example.com", Platform: Both}, t0.Add(2*time.Minute))

	p, _ := m.Pending(ctx, Android)
	if len(p) != 2 || p[0].Email != "a@example.com" || p[1].Email != "b@example.com" {
		t.Fatalf("pending android = %+v", p)
	}
	n, err := m.MarkNotified(ctx, Android, []string{"A@example.com", "b@example.com", "i@example.com", "nobody@example.com", "junk"}, t0.Add(time.Hour))
	if err != nil || n != 2 {
		t.Fatalf("MarkNotified = %d, %v; want 2 (i@ is iOS-only, nobody@ is unknown)", n, err)
	}
	if n, _ := m.MarkNotified(ctx, Android, []string{"a@example.com"}, t0.Add(2*time.Hour)); n != 0 {
		t.Fatalf("second MarkNotified changed %d", n)
	}
	if p, _ := m.Pending(ctx, Android); len(p) != 0 {
		t.Fatalf("pending android after mark = %+v", p)
	}
	a, _ := m.Get("a@example.com")
	b, _ := m.Get("b@example.com")
	if a.Status != StatusNotified || b.Status != StatusSubscribed {
		t.Fatalf("status a=%s b=%s; want notified/subscribed (b still waits for iOS)", a.Status, b.Status)
	}
	if p, _ := m.Pending(ctx, IOS); len(p) != 2 {
		t.Fatalf("pending ios = %+v", p)
	}
	// An Android-only subscriber who was notified and then asks for iOS waits again.
	_, _ = m.Join(ctx, Signup{Email: "a@example.com", Platform: IOS}, t0.Add(3*time.Hour))
	a, _ = m.Get("a@example.com")
	if a.Platform != Both || a.Status != StatusSubscribed || !a.NotifiedFor(Android) {
		t.Fatalf("re-join after notice = %+v", a)
	}
	if ok, _ := m.Remove(ctx, "A@Example.com"); !ok {
		t.Fatal("Remove existing = false")
	}
	if ok, _ := m.Remove(ctx, "a@example.com"); ok {
		t.Fatal("Remove twice = true")
	}
}
