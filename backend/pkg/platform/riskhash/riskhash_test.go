package riskhash

import (
	"net/http"
	"testing"
)

func TestHasher_DeviceSubnetAndContent(t *testing.T) {
	h := New([]byte("test-secret-key"), "dzeroth/moderation/cluster/v1", 0)
	if h == nil {
		t.Fatal("expected non-nil hasher")
	}
	d1 := h.Device("case-1", "install-abc")
	d2 := h.Device("case-2", "install-abc")
	if d1 == "" || d1 == d2 {
		t.Fatalf("expected non-empty, scope-separated device hashes: %q vs %q", d1, d2)
	}
	hdr := http.Header{}
	hdr.Set("X-Forwarded-For", "203.0.113.42")
	s1 := h.Subnet("case-1", hdr)
	hdr.Set("X-Forwarded-For", "203.0.113.99")
	s2 := h.Subnet("case-1", hdr)
	if s1 == "" || s1 != s2 {
		t.Fatalf("same /24 must produce identical subnet hash: %q vs %q", s1, s2)
	}
	if h.Content("  Hello World ") != h.Content("hello world") {
		t.Fatal("normalized content hashes should match")
	}
}

func TestSubnetOfAndValidDeviceToken(t *testing.T) {
	if p, ok := SubnetOf("198.51.100.77"); !ok || p != "198.51.100.0/24" {
		t.Fatalf("SubnetOf IPv4 = (%q, %v)", p, ok)
	}
	if p, ok := SubnetOf("2001:db8:abcd:1234::5"); !ok || p != "2001:db8:abcd::/48" {
		t.Fatalf("SubnetOf IPv6 = (%q, %v)", p, ok)
	}
	if !ValidDeviceToken("") || !ValidDeviceToken("tok_123-abc") {
		t.Fatal("expected valid tokens")
	}
	if ValidDeviceToken("has space") || ValidDeviceToken("bad\nline") {
		t.Fatal("expected invalid tokens with whitespace/control chars")
	}
}
