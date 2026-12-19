// Package riskhash derives keyed, domain-separated HMAC-SHA256 digests for
// anti-brigading and sybil-cluster signals (device tokens, /24 IPv4 and /48
// IPv6 subnets, normalized content hashes) without ever persisting raw IPs or
// raw device identifiers.
package riskhash

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/netip"
	"strings"
	"unicode"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// MaxDeviceTokenBytes bounds an optional client install token.
const MaxDeviceTokenBytes = 128

// Hasher computes keyed HMAC-SHA256 digests under a domain-separated subkey.
// A nil *Hasher returns "" for every method (safe no-op when unconfigured).
type Hasher struct {
	key       []byte
	proxyHops int
}

// New derives a domain-separated subkey from secret under domainLabel.
// If secret is empty, returns nil (no-op hasher).
func New(secret []byte, domainLabel string, proxyHops int) *Hasher {
	if len(secret) == 0 {
		return nil
	}
	m := hmac.New(sha256.New, secret)
	m.Write([]byte(domainLabel))
	return &Hasher{key: m.Sum(nil), proxyHops: proxyHops}
}

func (h *Hasher) sum(kind, scope, value string) string {
	if h == nil || value == "" {
		return ""
	}
	m := hmac.New(sha256.New, h.key)
	m.Write([]byte(kind + "\x00" + scope + "\x00" + value))
	return hex.EncodeToString(m.Sum(nil))
}

// Device hashes an optional install token scoped to scope (e.g. target/case id
// or global "account" scope for cross-target clustering).
func (h *Hasher) Device(scope, token string) string {
	if h == nil || token == "" {
		return ""
	}
	return h.sum("device", scope, token)
}

// Subnet hashes the caller's network prefix (/24 IPv4 or /48 IPv6) extracted
// from header via ratelimit.ResolveClientIP.
func (h *Hasher) Subnet(scope string, header http.Header) string {
	if h == nil {
		return ""
	}
	p, ok := SubnetOf(ratelimit.ResolveClientIP(header, h.proxyHops).IP)
	if !ok {
		return ""
	}
	return h.sum("subnet", scope, p)
}

// Content hashes normalized text for duplicate-content burst detection.
func (h *Hasher) Content(normalizedText string) string {
	if h == nil {
		return ""
	}
	trimmed := strings.TrimSpace(strings.ToLower(normalizedText))
	if trimmed == "" {
		return ""
	}
	return h.sum("content", "global", trimmed)
}

// SubnetOf returns the /24 prefix for IPv4 (including IPv4-mapped IPv6) or /48
// for IPv6.
func SubnetOf(ip string) (string, bool) {
	addr, err := netip.ParseAddr(strings.TrimSpace(ip))
	if err != nil {
		return "", false
	}
	addr = addr.WithZone("").Unmap()
	bits := 48
	if addr.Is4() {
		bits = 24
	}
	p, err := addr.Prefix(bits)
	if err != nil {
		return "", false
	}
	return p.String(), true
}

// ValidDeviceToken reports whether token is empty or <= MaxDeviceTokenBytes of
// printable non-whitespace runes.
func ValidDeviceToken(token string) bool {
	if len(token) > MaxDeviceTokenBytes {
		return false
	}
	return strings.IndexFunc(token, func(r rune) bool {
		return !unicode.IsPrint(r) || unicode.IsSpace(r)
	}) < 0
}
