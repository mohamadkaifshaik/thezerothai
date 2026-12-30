package main

import (
	"bytes"
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/waitlist"
)

func waitlistRun(t *testing.T, m *waitlist.MemoryStore, stdin string, args ...string) (int, string, string) {
	t.Helper()
	open := func(context.Context, string) (*backends, error) {
		return &backends{waitlist: m, close: func() {}}, nil
	}
	var out, errOut bytes.Buffer
	now := func() time.Time { return time.Date(2026, 12, 11, 12, 0, 0, 0, time.UTC) }
	code := run(context.Background(), append([]string{"waitlist"}, args...), strings.NewReader(stdin), &out, &errOut, open, now)
	return code, out.String(), errOut.String()
}

func TestWaitlist_ArgErrors(t *testing.T) {
	m := waitlist.NewMemoryStore()
	for _, args := range [][]string{
		{},
		{"counts"},
		{"bogus", "--project", "p"},
		{"export", "--project", "p"},
		{"export", "--project", "p", "--store", "both"},
		{"counts", "--project", "p", "--store", "ios"},
		{"mark-notified", "--project", "p", "--store", "ios"},
		{"remove", "--project", "p"},
		{"export", "--project", "p", "--store", "ios", "--dry-run"},
	} {
		if code, _, _ := waitlistRun(t, m, "", args...); code != 2 {
			t.Errorf("waitlist %v = %d, want 2", args, code)
		}
	}
}

func TestWaitlist_ExportMarkCounts(t *testing.T) {
	ctx := context.Background()
	m := waitlist.NewMemoryStore()
	t0 := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	_, _ = m.Join(ctx, waitlist.Signup{Email: "a@example.com", Platform: waitlist.Android, Source: "hero_play"}, t0)
	_, _ = m.Join(ctx, waitlist.Signup{Email: "b@example.com", Platform: waitlist.Both, Source: "download"}, t0.Add(time.Hour))
	_, _ = m.Join(ctx, waitlist.Signup{Email: "i@example.com", Platform: waitlist.IOS, Source: "hero_appstore"}, t0.Add(2*time.Hour))

	code, out, errOut := waitlistRun(t, m, "", "export", "--project", "dzeroth-dev", "--store", "android")
	want := "email,platform,source,created_at\na@example.com,android,hero_play,2026-12-01T00:00:00Z\nb@example.com,both,download,2026-12-01T01:00:00Z\n"
	if code != 0 || out != want {
		t.Fatalf("export = %d %q %q", code, out, errOut)
	}
	dir := t.TempDir()
	csvPath := filepath.Join(dir, "android.csv")
	if code, _, errOut := waitlistRun(t, m, "", "export", "--project", "dzeroth-dev", "--store", "android", "--out", csvPath); code != 0 {
		t.Fatalf("export --out = %d %s", code, errOut)
	}
	if code, _, _ := waitlistRun(t, m, "", "export", "--project", "dzeroth-dev", "--store", "android", "--out", csvPath); code != 1 {
		t.Fatal("export overwrote an existing file")
	}
	if code, out, _ := waitlistRun(t, m, "", "mark-notified", "--project", "dzeroth-dev", "--store", "android", "--in", csvPath, "--dry-run"); code != 0 || !strings.Contains(out, "2 email(s)") {
		t.Fatalf("dry run = %d %q", code, out)
	}
	if p, _ := m.Pending(ctx, waitlist.Android); len(p) != 2 {
		t.Fatal("dry run wrote")
	}
	code, out, _ = waitlistRun(t, m, "", "mark-notified", "--project", "dzeroth-dev", "--store", "android", "--in", csvPath)
	if code != 0 || !strings.Contains(out, "read=2 marked=2") {
		t.Fatalf("mark = %d %q", code, out)
	}
	code, out, _ = waitlistRun(t, m, "", "counts", "--project", "dzeroth-dev")
	if code != 0 || out != "android_only=1\nios_only=1\nboth=1\ntotal=3\npending_android=0\npending_ios=2\n" {
		t.Fatalf("counts = %d %q", code, out)
	}
}

// Anybody can join the waitlist, and an address may start with a character a spreadsheet reads as a formula. The export is
// opened in one, so such an address is written as text, and mark-notified still finds its entry in the same file.
func TestWaitlist_ExportWritesFormulaAddressesAsText(t *testing.T) {
	ctx := context.Background()
	m := waitlist.NewMemoryStore()
	t0 := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	raw := []string{"=cmd|'/ccalc'!a1@example.com", "+1@example.com", "-1@example.com", "a=b@example.com"}
	for i, email := range raw {
		norm, err := waitlist.NormalizeEmail(email)
		if err != nil {
			t.Fatalf("the public form refuses %q (%v): the case is moot", email, err)
		}
		_, _ = m.Join(ctx, waitlist.Signup{Email: norm, Platform: waitlist.Android}, t0.Add(time.Duration(i)*time.Hour))
	}
	csvPath := filepath.Join(t.TempDir(), "android.csv")
	if code, _, errOut := waitlistRun(t, m, "", "export", "--project", "dzeroth-dev", "--store", "android", "--out", csvPath); code != 0 {
		t.Fatalf("export = %d %s", code, errOut)
	}
	body, err := os.ReadFile(csvPath)
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, line := range strings.Split(strings.TrimSpace(string(body)), "\n")[1:] {
		got = append(got, strings.SplitN(line, ",", 2)[0])
	}
	want := []string{"'=cmd|'/ccalc'!a1@example.com", "'+1@example.com", "'-1@example.com", "a=b@example.com"}
	if !slices.Equal(got, want) {
		t.Fatalf("exported addresses = %q, want %q", got, want)
	}
	code, out, _ := waitlistRun(t, m, "", "mark-notified", "--project", "dzeroth-dev", "--store", "android", "--in", csvPath)
	if code != 0 || !strings.Contains(out, "read=4 marked=4") {
		t.Fatalf("mark = %d %q", code, out)
	}
}

func TestWaitlist_RemoveAndProdConfirm(t *testing.T) {
	ctx := context.Background()
	m := waitlist.NewMemoryStore()
	_, _ = m.Join(ctx, waitlist.Signup{Email: "a@example.com", Platform: waitlist.IOS}, time.Now())
	if code, _, _ := waitlistRun(t, m, "wrong\n", "remove", "--project", "dzeroth-prod", "--email", "a@example.com"); code != 1 {
		t.Fatal("prod remove ran without confirmation")
	}
	if _, ok := m.Get("a@example.com"); !ok {
		t.Fatal("entry removed without confirmation")
	}
	code, out, _ := waitlistRun(t, m, "dzeroth-prod\n", "remove", "--project", "dzeroth-prod", "--email", "A@example.com")
	if code != 0 || !strings.Contains(out, "audit: waitlist remove") || strings.Contains(out, "a@example.com") {
		t.Fatalf("remove = %d %q (the audit line must not print the email)", code, out)
	}
	// Read-only commands never ask.
	if code, _, _ := waitlistRun(t, m, "", "counts", "--project", "dzeroth-prod"); code != 0 {
		t.Fatal("prod counts asked for confirmation")
	}
}
