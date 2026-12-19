package stories

import (
	"context"
	"errors"
	"strings"
	"testing"

	"golang.org/x/net/idna"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func field(err error) string {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.Metadata["field"]
	}
	return ""
}

func TestValidateSourceURL(t *testing.T) {
	ok := map[string]string{
		"https://example.com/a?b=1":          "https://example.com/a?b=1",
		"  HTTP://News.Example.org/x  ":      "http://news.example.org/x",
		"https://bbc.co.uk":                  "https://bbc.co.uk",
		"https://example.com:8443/path#frag": "https://example.com:8443/path#frag",
	}
	for in, want := range ok {
		got, err := validateSourceURL(in)
		if err != nil || got != want {
			t.Errorf("validateSourceURL(%q) = %q, %v; want %q", in, got, err, want)
		}
	}
	bad := []string{
		"", "javascript:alert(1)", "JaVaScRiPt:alert(1)", "data:text/html,<b>x</b>", "file:///etc/passwd",
		"ftp://example.com/x", "//example.com/x", "example.com", "https://", "https://localhost/x",
		"https://127.0.0.1/x", "https://[::1]/x", "https://user:pw@example.com/", "https://intranet/x",
		"https://printer.local/", "https://exa mple.com", "https://example.com/\u0000", "https://ex<am>ple.com/",
		"https://" + strings.Repeat("a", 2050) + ".com",
	}
	for _, in := range bad {
		if _, err := validateSourceURL(in); err == nil || field(err) != "source_url" {
			t.Errorf("validateSourceURL(%q) = %v, want a source_url validation error", in, err)
		}
	}
}

func TestValidateSummaryAndTitle(t *testing.T) {
	if s, err := validateSummary("  The bridge was closed on Monday.  "); err != nil || s != "The bridge was closed on Monday." {
		t.Fatalf("summary: %q %v", s, err)
	}
	if _, err := validateSummary(strings.Repeat("é", 280)); err != nil {
		t.Fatalf("280 code points refused: %v", err)
	}
	for _, in := range []string{"", "   ", strings.Repeat("a", 281), "bad\u0007bell", "line sep"} {
		if _, err := validateSummary(in); field(err) != "summary" {
			t.Errorf("validateSummary(%q) = %v, want a summary error", in, err)
		}
	}
	if _, err := validateTitle(strings.Repeat("t", 160)); err != nil {
		t.Fatalf("160 refused: %v", err)
	}
	for _, in := range []string{"", strings.Repeat("t", 161), "two\nlines"} {
		if _, err := validateTitle(in); field(err) != "title" {
			t.Errorf("validateTitle(%q) = %v, want a title error", in, err)
		}
	}
}

func TestFlagKeys(t *testing.T) {
	keys, bad := FlagKeys([]string{"https://www.Free-Promo.example/claim?utm_source=x", "scam.example", "https://site.example/", "not a link"})
	want := []string{"url:free-promo.example/claim", "host:scam.example", "host:site.example"}
	if strings.Join(keys, ",") != strings.Join(want, ",") {
		t.Fatalf("keys = %v, want %v", keys, want)
	}
	if len(bad) != 1 || bad[0] != "not a link" {
		t.Fatalf("bad = %v", bad)
	}
	// A page named by its query is flagged alone: one video, never the whole /watch path.
	keys, _ = FlagKeys([]string{"https://www.youtube.com/watch?v=SCAM&utm_source=x"})
	if len(keys) != 1 || keys[0] != "url:youtube.com/watch?v=SCAM" {
		t.Fatalf("query page keys = %v", keys)
	}
}

type shortRedirects map[string]string

func (f shortRedirects) Resolve(_ context.Context, raw string) (string, error) {
	if to, ok := f[raw]; ok {
		return to, nil
	}
	return "", errors.New("unreachable")
}

func TestResolveShortLinks(t *testing.T) {
	r := NewShortLinks(shortRedirects{"https://bit.ly/a": "https://scam.example/win", "https://news.example/x": "https://other.example"})
	got := r.ResolveShortLinks(context.Background(), []string{"https://news.example/x", "https://bit.ly/a", "https://t.co/missing"})
	if len(got) != 1 || got[0] != "https://scam.example/win" {
		t.Fatalf("resolved %v: only shorteners are followed, failures left out", got)
	}
	var many []string
	for i := range MaxShortLinks + 3 {
		many = append(many, "https://bit.ly/"+string(rune('a'+i)))
	}
	calls := countingRedirects{}
	NewShortLinks(&calls).ResolveShortLinks(context.Background(), many)
	if calls.n != MaxShortLinks {
		t.Fatalf("followed %d short links, want the cap %d", calls.n, MaxShortLinks)
	}
}

type countingRedirects struct{ n int }

func (c *countingRedirects) Resolve(context.Context, string) (string, error) {
	c.n++
	return "", errors.New("x")
}

// Source hosts are stored as ASCII (punycode); a mixed-script look-alike is shown as punycode, a one-script IDN as
// itself.
func TestSourceHostsAreASCII(t *testing.T) {
	got, err := validateSourceURL("https://pаypal.com/login") // Cyrillic а
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(got, "https://xn--") {
		t.Fatalf("stored %q, want the punycode host", got)
	}
	if d := DisplayDomain(RootDomain(got)); !strings.HasPrefix(d, "xn--") {
		t.Fatalf("a mixed-script look-alike is shown as %q", d)
	}
	jp, err := validateSourceURL("https://例え.jp/ニュース")
	if err != nil {
		t.Fatal(err)
	}
	if d := DisplayDomain(RootDomain(jp)); d != "例え.jp" {
		t.Fatalf("one-script IDN shown as %q", d)
	}
	if d := DisplayDomain("reuters.com"); d != "reuters.com" {
		t.Fatalf("ascii: %q", d)
	}
	if got, _ := validateSourceURL("https://News.Example.com:8443/a"); got != "https://news.example.com:8443/a" {
		t.Fatalf("port kept: %q", got)
	}
}

// Full Story audit P1-5: a whole-script look-alike (every letter Cyrillic, so not mixed-script) is shown as punycode;
// a real Cyrillic name that does not read as Latin stays readable.
func TestWholeScriptLookalikesShowAsPunycode(t *testing.T) {
	for _, host := range []string{"ехро.com", "сосо.com", "рау.com"} {
		ascii, err := idna.Lookup.ToASCII(host)
		if err != nil {
			t.Fatalf("%s: %v", host, err)
		}
		if d := DisplayDomain(ascii); d != ascii {
			t.Errorf("%s is shown as %q, want the punycode %q", host, d, ascii)
		}
	}
	ascii, err := idna.Lookup.ToASCII("пример.рф")
	if err != nil {
		t.Fatal(err)
	}
	if d := DisplayDomain(ascii); d != "пример.рф" {
		t.Errorf("a Cyrillic name that reads as Cyrillic is shown as %q", d)
	}
}
