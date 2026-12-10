package stories

import (
	"net"
	"net/url"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// cleanText trims s and refuses control characters other than newline and tab, so a summary or title cannot carry
// invisible formatting. ok is false for invalid UTF-8.
func cleanText(s string) (string, bool) {
	if !utf8.ValidString(s) {
		return "", false
	}
	s = strings.TrimSpace(s)
	for _, r := range s {
		if r != '\n' && r != '\t' && (unicode.IsControl(r) || r == ' ' || r == ' ') {
			return "", false
		}
	}
	return s, true
}

// validateSummary is the node text rule: 1-280 code points of plain text, trimmed.
func validateSummary(raw string) (string, error) {
	s, ok := cleanText(raw)
	switch n := utf8.RuneCountInString(s); {
	case !ok:
		return "", apierr.Validation("summary", "summary contains characters that are not allowed")
	case n == 0:
		return "", apierr.Validation("summary", "summary is required")
	case n > MaxSummaryRunes:
		return "", apierr.Validation("summary", "summary must be at most 280 characters")
	}
	return s, nil
}

// validateTitle is the new story's title rule: 1-160 code points on one line, trimmed.
func validateTitle(raw string) (string, error) {
	s, ok := cleanText(raw)
	switch n := utf8.RuneCountInString(s); {
	case !ok || strings.ContainsAny(s, "\n\t"):
		return "", apierr.Validation("title", "title must be one line of text")
	case n == 0:
		return "", apierr.Validation("title", "title is required for a new story")
	case n > MaxTitleRunes:
		return "", apierr.Validation("title", "title must be at most 160 characters")
	}
	return s, nil
}

// validateSourceURL is the URL safety rule, the same as the client's: an absolute http or https URL with a public host
// name, no user info, at most 2048 bytes. javascript:, data:, file: and every other scheme are refused, and so are
// hosts that can only mean the reader's own machine or network (localhost, an IP literal), so a source chip can never
// run script or probe a private address. The URL is stored as the parser re-renders it.
func validateSourceURL(raw string) (string, error) {
	s := strings.TrimSpace(raw)
	bad := func(msg string) (string, error) { return "", apierr.Validation("source_url", msg) }
	switch {
	case s == "":
		return bad("a source link is required")
	case len(s) > MaxSourceURLBytes:
		return bad("source link must be at most 2048 characters")
	case strings.ContainsAny(s, " \t\r\n\\"):
		return bad("source link must be a web address")
	}
	for _, r := range s {
		if unicode.IsControl(r) {
			return bad("source link must be a web address")
		}
	}
	u, err := url.Parse(s)
	if err != nil || !u.IsAbs() || u.Opaque != "" {
		return bad("source link must be a full web address starting with http:// or https://")
	}
	scheme := strings.ToLower(u.Scheme)
	if scheme != "http" && scheme != "https" {
		return bad("source link must start with http:// or https://")
	}
	if u.User != nil {
		return bad("source link must not contain a user name or password")
	}
	host := strings.ToLower(u.Hostname())
	switch {
	case host == "":
		return bad("source link must name a website")
	case net.ParseIP(strings.Trim(host, "[]")) != nil:
		return bad("source link must name a website, not an IP address")
	case host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") ||
		strings.HasSuffix(host, ".internal") || !strings.Contains(host, "."):
		return bad("source link must name a public website")
	}
	for _, r := range host {
		if !(r == '.' || r == '-' || unicode.IsLetter(r) || unicode.IsDigit(r)) {
			return bad("source link must name a website")
		}
	}
	u.Scheme = scheme
	u.Host = strings.ToLower(u.Host)
	out := u.String()
	if len(out) > MaxSourceURLBytes {
		return bad("source link must be at most 2048 characters")
	}
	return out, nil
}
