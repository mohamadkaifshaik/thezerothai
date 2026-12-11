package stories

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Source links (loophole closures): a context source must name the page it cites, not a link that hides it. A URL
// shortener is refused outright, and every other source is followed through its redirects (HEAD, then GET when HEAD
// is refused; at most MaxSourceRedirects hops, SourceResolveTimeout overall) so the node stores only the final page and
// the circular-source and domain-age rules judge that page, not the first hop.
//
// The resolver fetches a URL a user typed, so it is built against server-side request forgery: http and https only,
// ports 80 and 443 only, no proxy, and every hop's host is resolved by the resolver itself and dialled by IP only when
// every address it resolves to is public (no private, loopback, link-local, metadata, carrier-grade NAT, multicast,
// unspecified, documentation or NAT64 range). The IP checked is the IP dialled, so a DNS answer that changes between
// the check and the dial (rebinding) cannot reach an internal address.

const (
	// MaxSourceRedirects is the most redirects followed for a source link.
	MaxSourceRedirects = 3
	// SourceResolveTimeout bounds the whole redirect check (every hop).
	SourceResolveTimeout = 3 * time.Second
)

// Reasons of the refusals (FAILED_PRECONDITION, metadata["reason"]).
const (
	reasonShortener       = "url_shortener"
	reasonSourceRedirects = "source_redirects"
)

// shortenerDomains are registrable domains whose only purpose is to hide where a link goes.
var shortenerDomains = map[string]bool{
	"bit.ly": true, "bitly.com": true, "tinyurl.com": true, "t.co": true, "rb.gy": true, "goo.gl": true,
	"shorturl.at": true, "ow.ly": true, "is.gd": true, "v.gd": true, "buff.ly": true, "cutt.ly": true, "tiny.cc": true,
	"rebrand.ly": true, "t.ly": true, "bl.ink": true, "shorte.st": true, "adf.ly": true, "soo.gd": true, "clck.ru": true,
	"x.gd": true, "short.io": true, "s.id": true, "qr.ae": true, "trib.al": true, "lnkd.in": true, "shorturl.asia": true,
	"urlz.fr": true, "n9.cl": true, "1url.com": true, "tny.im": true, "u.to": true, "chilp.it": true, "rotf.lol": true,
}

// IsShortener reports whether raw's registrable domain is a known URL shortener.
func IsShortener(raw string) bool {
	return shortenerDomains[RootDomain(raw)]
}

// Redirects resolves a source link to the page it finally lands on.
type Redirects interface {
	Resolve(ctx context.Context, raw string) (string, error)
}

// Errors of Resolve that refuse the source as unsafe. A network failure or a timeout is any other error: the source is
// refused as unreachable ("source_unreachable"), since a link that cannot be followed cannot be judged.
var (
	ErrTooManyRedirects = errors.New("stories: source link redirects too many times")
	ErrUnsafeSource     = errors.New("stories: source link leads to an address that is not a public website")
)

// RedirectResolver is the production Redirects.
type RedirectResolver struct {
	client *http.Client
	policy dialPolicy
}

// dialPolicy is what may be dialled. Tests widen it to reach an httptest server on loopback.
type dialPolicy struct {
	allowAddr func(netip.Addr) bool
	allowPort func(string) bool
	resolver  *net.Resolver
}

// NewRedirectResolver is the resolver with the public-internet policy.
func NewRedirectResolver() *RedirectResolver {
	return newRedirectResolver(dialPolicy{allowAddr: PublicAddr, allowPort: func(p string) bool { return p == "80" || p == "443" }})
}

func newRedirectResolver(p dialPolicy) *RedirectResolver {
	if p.resolver == nil {
		p.resolver = net.DefaultResolver
	}
	r := &RedirectResolver{policy: p}
	dialer := &net.Dialer{Timeout: SourceResolveTimeout}
	tr := &http.Transport{
		Proxy: nil, // never through a proxy: the dial below is the check
		DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
			ip, err := r.safeAddr(ctx, addr)
			if err != nil {
				return nil, err
			}
			return dialer.DialContext(ctx, network, ip)
		},
		TLSHandshakeTimeout:   SourceResolveTimeout,
		ResponseHeaderTimeout: SourceResolveTimeout,
		MaxIdleConns:          8,
		IdleConnTimeout:       30 * time.Second,
		DisableCompression:    true,
	}
	r.client = &http.Client{
		Transport: tr,
		Timeout:   SourceResolveTimeout,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if len(via) > MaxSourceRedirects {
				return ErrTooManyRedirects
			}
			return r.checkURL(req.URL)
		},
	}
	return r
}

// checkURL is the per-hop URL rule: http or https, an allowed port, no user info.
func (r *RedirectResolver) checkURL(u *url.URL) error {
	switch strings.ToLower(u.Scheme) {
	case "http", "https":
	default:
		return ErrUnsafeSource
	}
	if u.User != nil || u.Hostname() == "" {
		return ErrUnsafeSource
	}
	port := u.Port()
	if port == "" {
		port = map[string]string{"http": "80", "https": "443"}[strings.ToLower(u.Scheme)]
	}
	if !r.policy.allowPort(port) {
		return ErrUnsafeSource
	}
	return nil
}

// safeAddr resolves addr's host and returns the first address to dial, refusing the whole host when any address it
// resolves to is not allowed (a name with one public and one internal answer is refused).
func (r *RedirectResolver) safeAddr(ctx context.Context, addr string) (string, error) {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		return "", ErrUnsafeSource
	}
	if !r.policy.allowPort(port) {
		return "", ErrUnsafeSource
	}
	h := strings.ToLower(strings.TrimSuffix(host, "."))
	if h == "localhost" || strings.HasSuffix(h, ".localhost") || strings.HasSuffix(h, ".internal") || h == "metadata" {
		return "", ErrUnsafeSource
	}
	var addrs []netip.Addr
	if ip, err := netip.ParseAddr(h); err == nil {
		addrs = []netip.Addr{ip}
	} else if addrs, err = r.policy.resolver.LookupNetIP(ctx, "ip", h); err != nil {
		return "", err
	}
	if len(addrs) == 0 {
		return "", ErrUnsafeSource
	}
	for _, a := range addrs {
		if !r.policy.allowAddr(a.Unmap()) {
			return "", ErrUnsafeSource
		}
	}
	return net.JoinHostPort(addrs[0].Unmap().String(), port), nil
}

// blockedPrefixes are the ranges PublicAddr refuses beyond the standard library's private, loopback, link-local,
// multicast and unspecified checks.
var blockedPrefixes = []netip.Prefix{
	netip.MustParsePrefix("0.0.0.0/8"),       // "this network"
	netip.MustParsePrefix("100.64.0.0/10"),   // carrier-grade NAT
	netip.MustParsePrefix("192.0.0.0/24"),    // IETF protocol assignments
	netip.MustParsePrefix("192.0.2.0/24"),    // documentation
	netip.MustParsePrefix("198.18.0.0/15"),   // benchmarking
	netip.MustParsePrefix("198.51.100.0/24"), // documentation
	netip.MustParsePrefix("203.0.113.0/24"),  // documentation
	netip.MustParsePrefix("240.0.0.0/4"),     // reserved, broadcast
	netip.MustParsePrefix("64:ff9b::/96"),    // NAT64 (can embed an internal IPv4 address)
	netip.MustParsePrefix("64:ff9b:1::/48"),  // local-use NAT64
	netip.MustParsePrefix("2001:db8::/32"),   // documentation
	netip.MustParsePrefix("100::/64"),        // discard
	netip.MustParsePrefix("2002::/16"),       // 6to4 (can embed an internal IPv4 address)
	netip.MustParsePrefix("2001::/32"),       // Teredo (can embed an internal IPv4 address)
	netip.MustParsePrefix("::/96"),           // IPv4-compatible (deprecated; can embed an internal IPv4 address)
}

// PublicAddr reports whether a is a public unicast address a server may fetch from. The metadata server
// (169.254.169.254, fd00:ec2::254) is link-local or unique-local and refused with them.
func PublicAddr(a netip.Addr) bool {
	a = a.Unmap()
	if !a.IsValid() || !a.IsGlobalUnicast() || a.IsPrivate() || a.IsLoopback() || a.IsLinkLocalUnicast() ||
		a.IsLinkLocalMulticast() || a.IsInterfaceLocalMulticast() || a.IsMulticast() || a.IsUnspecified() {
		return false
	}
	for _, p := range blockedPrefixes {
		if p.Contains(a) {
			return false
		}
	}
	return true
}

// Resolve follows raw's redirects and returns the final URL. HEAD first; a server that refuses HEAD (405, 501) is
// asked with GET, whose body is never read.
func (r *RedirectResolver) Resolve(ctx context.Context, raw string) (string, error) {
	u, err := url.Parse(raw)
	if err != nil {
		return "", ErrUnsafeSource
	}
	if err = r.checkURL(u); err != nil {
		return "", err
	}
	ctx, cancel := context.WithTimeout(ctx, SourceResolveTimeout)
	defer cancel()
	final, status, err := r.do(ctx, http.MethodHead, raw)
	if err == nil && (status == http.StatusMethodNotAllowed || status == http.StatusNotImplemented) {
		final, _, err = r.do(ctx, http.MethodGet, raw)
	}
	return final, err
}

func (r *RedirectResolver) do(ctx context.Context, method, raw string) (string, int, error) {
	req, err := http.NewRequestWithContext(ctx, method, raw, nil)
	if err != nil {
		return "", 0, ErrUnsafeSource
	}
	req.Header.Set("User-Agent", "dzeroth-source-check/1.0")
	resp, err := r.client.Do(req)
	if err != nil {
		var ue *url.Error
		if errors.As(err, &ue) {
			switch {
			case errors.Is(ue.Err, ErrTooManyRedirects):
				return "", 0, ErrTooManyRedirects
			case errors.Is(ue.Err, ErrUnsafeSource):
				return "", 0, ErrUnsafeSource
			}
		}
		return "", 0, fmt.Errorf("stories: resolve source: %w", err)
	}
	_ = resp.Body.Close()
	return resp.Request.URL.String(), resp.StatusCode, nil
}

// resolveSource is AddStoryNode's source-link rule, run before the circular-source and domain-age checks: a
// shortener is refused; the link is followed to its final page, which must itself pass the URL rule and not be a
// shortener. A redirect chain that is too long or leaves the public web is refused, and so is a link that cannot be
// followed (a network failure or a timeout, logged without the link): keeping the typed link would let a redirector
// that stalls on purpose hide where it leads.
func (s *Server) resolveSource(ctx context.Context, sourceURL string) (string, error) {
	if IsShortener(sourceURL) {
		return "", precondition(reasonShortener, "link shorteners hide where a link goes: paste the full link instead")
	}
	if s.redirects == nil {
		return sourceURL, nil
	}
	final, err := s.redirects.Resolve(ctx, sourceURL)
	switch {
	case errors.Is(err, ErrTooManyRedirects):
		return "", precondition(reasonSourceRedirects, "this link redirects too many times: paste the page's own link")
	case errors.Is(err, ErrUnsafeSource):
		return "", precondition(reasonSourceRedirects, "this link doesn't lead to a public website")
	case err != nil:
		logger.SetRequestField(ctx, "source_resolve_failed", true)
		return "", precondition(reasonSourceUnreachable, "we couldn't open this link: check it, or try a different source")
	}
	if final == sourceURL {
		return sourceURL, nil
	}
	out, verr := validateSourceURL(final)
	if verr != nil {
		return "", precondition(reasonSourceRedirects, "this link doesn't lead to a public website")
	}
	if IsShortener(out) {
		return "", precondition(reasonShortener, "link shorteners hide where a link goes: paste the full link instead")
	}
	logger.SetRequestField(ctx, "source_redirected", true)
	return out, nil
}
