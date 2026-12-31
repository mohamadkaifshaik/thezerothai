package ratelimit

import (
	"context"
	"encoding/json"
	"net/http"
	"net/netip"
	"os"
	"slices"
	"testing"
	"time"
)

func TestIsGoogleEgressIP_KnownGoogleAddress(t *testing.T) {
	// Inside 66.249.64.0/19 — the range the 2026-09-27 security audit directly observed live as Cloud
	// Run's httpRequest.remoteIp for a Firebase Hosting-proxied request.
	if !isGoogleEgressIP("66.249.64.5") {
		t.Error("expected 66.249.64.5 (observed Hosting egress range) to be recognized")
	}
}

func TestIsGoogleEgressIP_OrdinaryPublicIP(t *testing.T) {
	for _, ip := range []string{"1.2.3.4", "9.9.9.9", "203.0.113.7"} {
		if isGoogleEgressIP(ip) {
			t.Errorf("isGoogleEgressIP(%q) = true, want false (not a Google-operated range)", ip)
		}
	}
}

func TestIsGoogleEgressIP_MalformedInput(t *testing.T) {
	for _, in := range []string{"", "not-an-ip", "999.999.999.999", "  "} {
		if isGoogleEgressIP(in) {
			t.Errorf("isGoogleEgressIP(%q) = true, want false", in)
		}
	}
}

// TestIsGoogleEgressIP_ExcludesCustomerAssignableRanges is the property googleEgressCIDRs's doc comment
// promises: Google Cloud hands these specific ranges out to paying customers (any attacker with a
// free-tier GCE VM can get an address here), so treating them as "one of our own proxies" would let that
// attacker spoof an X-Forwarded-For entry to our left and have it trusted. Addresses below were confirmed
// (2026-09-27, or as noted) to fall inside a live https://www.gstatic.com/ipranges/cloud.json prefix nested under a
// broader goog.json prefix that would otherwise look Google-owned.
func TestIsGoogleEgressIP_ExcludesCustomerAssignableRanges(t *testing.T) {
	customerAssignable := []string{
		"34.1.208.5",    // under 34.0.0.0/15 (goog.json), but 34.1.208.0/20 is a cloud.json customer range
		"35.185.128.5",  // under 35.184.0.0/13 (goog.json), but 35.185.128.0/19 is a cloud.json customer range
		"104.155.192.5", // under 104.154.0.0/15 (goog.json), but 104.155.192.0/19 is a cloud.json customer range
		"130.211.240.5", // under 130.211.0.0/16 (goog.json), but 130.211.240.0/20 is a cloud.json customer range
		// Google-only on 2026-09-27, rentable since (cloud.json of 2026-12-30).
		"152.239.128.5", // 152.239.128.0/18
		"179.67.70.1",   // 179.67.64.0/18
		"179.69.224.5",  // 179.69.224.0/19
		"179.193.160.5", // 179.193.160.0/19
		"179.199.10.10", // 179.199.0.0/17
		"186.242.1.1",   // 186.242.0.0/18
	}
	for _, ip := range customerAssignable {
		if isGoogleEgressIP(ip) {
			t.Errorf("isGoogleEgressIP(%q) = true, want false: this is a Google Cloud customer-assignable address, trusting it as a Hosting egress IP would let an attacker who rents it spoof X-Forwarded-For", ip)
		}
	}
}

// TestResolveClientIP_RentedGoogleCloudAddressCannotSpoof: a caller on a rented Google Cloud address that calls Cloud Run
// directly is the client, whatever it wrote to its left in X-Forwarded-For.
func TestResolveClientIP_RentedGoogleCloudAddressCannotSpoof(t *testing.T) {
	h := http.Header{"X-Forwarded-For": {"203.0.113.7, 179.199.10.10"}}
	if got := ResolveClientIP(h, 1); got.IP != "179.199.10.10" || got.ViaHosting {
		t.Errorf("ResolveClientIP = %+v, want the rented address 179.199.10.10 and not via Hosting", got)
	}
}

// TestGoogleEgressCIDRs_MatchLiveLists compares googleEgressCIDRs with the lists Google publishes today. It needs the
// network, so it runs only on request:
//
//	GOOGLE_RANGES_LIVE=1 go test ./pkg/platform/ratelimit -run MatchLiveLists -count=1
func TestGoogleEgressCIDRs_MatchLiveLists(t *testing.T) {
	if os.Getenv("GOOGLE_RANGES_LIVE") == "" {
		t.Skip("set GOOGLE_RANGES_LIVE=1 to compare with Google's published lists")
	}
	google, cloud := fetchGoogleRanges(t, "goog.json"), fetchGoogleRanges(t, "cloud.json")
	for _, p := range googleEgressPrefixes {
		for _, c := range cloud {
			if p.Overlaps(c) {
				t.Errorf("%s overlaps %s, which Google Cloud customers can rent: remove it", p, c)
			}
		}
		if !slices.ContainsFunc(google, func(g netip.Prefix) bool { return g.Bits() <= p.Bits() && g.Contains(p.Addr()) }) {
			t.Errorf("%s is no longer in goog.json: remove it", p)
		}
	}
}

func fetchGoogleRanges(t *testing.T, name string) []netip.Prefix {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://www.gstatic.com/ipranges/"+name, nil)
	if err != nil {
		t.Fatal(err)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = resp.Body.Close() }()
	var doc struct {
		Prefixes []struct {
			IPv4 string `json:"ipv4Prefix"`
		} `json:"prefixes"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&doc); err != nil {
		t.Fatalf("%s: status %d: %v", name, resp.StatusCode, err)
	}
	var out []netip.Prefix
	for _, p := range doc.Prefixes {
		if p.IPv4 != "" {
			out = append(out, netip.MustParsePrefix(p.IPv4))
		}
	}
	if len(out) == 0 {
		t.Fatalf("%s: status %d and no IPv4 prefix", name, resp.StatusCode)
	}
	return out
}

// TestGoogleEgressCIDRs_NoPrivateRanges guards against a copy/paste mistake ever adding an RFC1918 (or
// similar) private range to the allowlist, which would make every internal/test caller from that range
// look like "our own proxy".
func TestGoogleEgressCIDRs_NoPrivateRanges(t *testing.T) {
	for _, c := range googleEgressCIDRs {
		p := netip.MustParsePrefix(c)
		if p.Addr().IsPrivate() || p.Addr().IsLoopback() || p.Addr().IsLinkLocalUnicast() {
			t.Errorf("googleEgressCIDRs contains a private/loopback/link-local prefix: %s", c)
		}
	}
}

func TestParsePrefixes_PanicsOnInvalidCIDR(t *testing.T) {
	defer func() {
		if recover() == nil {
			t.Fatal("expected parsePrefixes to panic on an invalid CIDR")
		}
	}()
	parsePrefixes([]string{"not-a-cidr"})
}
