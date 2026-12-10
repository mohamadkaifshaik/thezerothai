package stories

import (
	"errors"
	"strings"
	"testing"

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
}
