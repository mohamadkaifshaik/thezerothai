package moderation

import (
	"net"
	"net/url"
	"regexp"
	"sort"
	"strings"
	"unicode"
)

// LinkFlag is one phishing or spam signal found in the links of a report's evidence. The signals are computed on the
// server from the snapshot the report copied (never sent by a client), so a reporter cannot raise them, and they are
// shown to the moderator next to the evidence. They only order the queue (linkRiskHigh lifts a SPAM or SCAM case to
// HIGH); nothing is enforced on them.
type LinkFlag string

const (
	// LinkShortener: a URL-shortener host, which hides the destination.
	LinkShortener LinkFlag = "SHORTENER"
	// LinkIPHost: the host is an IP literal.
	LinkIPHost LinkFlag = "IP_HOST"
	// LinkPunycode: an internationalised (xn--) or non-ASCII host, the usual homoglyph trick.
	LinkPunycode LinkFlag = "PUNYCODE"
	// LinkUserinfo: "https://brand.com@evil.example/": what reads as the host is a user name.
	LinkUserinfo LinkFlag = "USERINFO"
	// LinkLookalike: a host that carries a well-known brand's name but is not that brand's domain.
	LinkLookalike LinkFlag = "LOOKALIKE"
	// LinkRiskyTLD: a top-level domain mostly seen in abuse.
	LinkRiskyTLD LinkFlag = "RISKY_TLD"
	// LinkCredentialBait: a link together with wording that asks for a password, recovery phrase or a payment.
	LinkCredentialBait LinkFlag = "CREDENTIAL_BAIT" //nolint:gosec // G101: a signal name, not a credential
	// LinkMany: five or more distinct links in one snapshot.
	LinkMany LinkFlag = "MANY_LINKS"
)

// linkWeights score each flag; a case whose flags sum to at least linkRiskHigh is treated as high risk.
var linkWeights = map[LinkFlag]int{
	LinkShortener: 1, LinkIPHost: 2, LinkPunycode: 2, LinkUserinfo: 3, LinkLookalike: 3, LinkRiskyTLD: 1,
	LinkCredentialBait: 2, LinkMany: 1,
}

// linkRiskHigh is the score at which a SPAM or SCAM case is lifted to HIGH.
const linkRiskHigh = 3

// maxLinksScanned bounds the work per snapshot (an article body can hold many links).
const maxLinksScanned = 50

var (
	urlPattern = regexp.MustCompile(`(?i)\b(?:https?://|www\.)[^\s<>"'(){}]+`)
	// bareLink catches "host.tld/path" without a scheme, which shorteners and spam use to dodge link previews.
	bareLink = regexp.MustCompile(`(?i)\b[a-z0-9][a-z0-9-]*(?:\.[a-z0-9-]+)*\.[a-z]{2,24}/[^\s<>"'()\[\]{}]*`)
)

var shorteners = map[string]bool{
	"bit.ly": true, "tinyurl.com": true, "t.co": true, "goo.gl": true, "ow.ly": true, "is.gd": true, "buff.ly": true,
	"rebrand.ly": true, "cutt.ly": true, "shorturl.at": true, "tiny.cc": true, "rb.gy": true, "t.ly": true, "s.id": true,
	"v.gd": true, "bl.ink": true, "lnkd.in": true, "tr.im": true, "short.io": true, "qr.ae": true, "shorte.st": true,
	"adf.ly": true, "bitly.com": true, "tiny.one": true,
}

var riskyTLDs = map[string]bool{
	"zip": true, "mov": true, "top": true, "click": true, "loan": true, "work": true, "gq": true, "tk": true, "ml": true,
	"cf": true, "ga": true, "xyz": true, "rest": true, "cam": true, "country": true, "kim": true,
}

// brands are names phishing pages put in a host; brands[name] is the set of the brand's own registrable domains.
var brands = map[string][]string{
	"paypal": {"paypal.com", "paypal.me"}, "apple": {"apple.com", "icloud.com"}, "google": {"google.com", "goo.gl", "youtube.com"},
	"microsoft": {"microsoft.com", "live.com", "outlook.com"}, "amazon": {"amazon.com", "amazon.in", "amazon.co.uk"},
	"netflix": {"netflix.com"}, "metamask": {"metamask.io"}, "coinbase": {"coinbase.com"}, "binance": {"binance.com"},
	"instagram": {"instagram.com"}, "whatsapp": {"whatsapp.com", "wa.me"}, "facebook": {"facebook.com", "fb.com"},
	"dzeroth": {"dzeroth.com", "dzeroth.app"},
}

var baitPhrases = []string{
	"verify your account", "confirm your password", "confirm your identity", "seed phrase", "recovery phrase",
	"secret phrase", "private key", "connect your wallet", "claim your prize", "claim your reward", "airdrop",
	"gift card", "account will be suspended", "account has been suspended", "login to continue", "log in to continue",
	"unusual activity", "send the code", "verification code",
}

// LinkFlags scans the texts of one snapshot and returns its flags, sorted and without duplicates (nil when none).
func LinkFlags(texts ...string) []LinkFlag {
	found := map[LinkFlag]bool{}
	seen := map[string]bool{} // distinct links, as written
	joined := strings.ToLower(strings.Join(texts, "\n"))
	for _, t := range texts {
		for _, raw := range append(urlPattern.FindAllString(t, maxLinksScanned), bareLink.FindAllString(t, maxLinksScanned)...) {
			if len(seen) >= maxLinksScanned {
				break
			}
			raw = strings.TrimRight(raw, ".,;:!?")
			host, userinfo, ok := linkHost(raw)
			if !ok {
				continue
			}
			// The scheme-less pattern also matches inside a full URL; count each link once by its host and path.
			key := strings.TrimPrefix(strings.TrimPrefix(strings.ToLower(raw), "https://"), "http://")
			if seen[key] {
				continue
			}
			seen[key] = true
			for _, f := range hostFlags(host) {
				found[f] = true
			}
			if userinfo {
				found[LinkUserinfo] = true
			}
		}
	}
	if len(seen) == 0 {
		return nil
	}
	if len(seen) >= 5 {
		found[LinkMany] = true
	}
	for _, p := range baitPhrases {
		if strings.Contains(joined, p) {
			found[LinkCredentialBait] = true
			break
		}
	}
	if len(found) == 0 {
		return nil
	}
	out := make([]LinkFlag, 0, len(found))
	for f := range found {
		out = append(out, f)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// linkHost parses raw (with or without a scheme) and returns its lower-case host and whether it carried userinfo.
func linkHost(raw string) (host string, userinfo bool, ok bool) {
	s := raw
	if !strings.Contains(strings.ToLower(s), "://") {
		s = "http://" + s
	}
	u, err := url.Parse(s)
	if err != nil || u.Host == "" {
		return "", false, false
	}
	h := strings.TrimSuffix(strings.ToLower(u.Hostname()), ".")
	if h == "" {
		return "", false, false
	}
	return h, u.User != nil, true
}

func hostFlags(host string) []LinkFlag {
	var out []LinkFlag
	if ip := net.ParseIP(host); ip != nil {
		return []LinkFlag{LinkIPHost}
	}
	if shorteners[host] || shorteners[strings.TrimPrefix(host, "www.")] {
		out = append(out, LinkShortener)
	}
	labels := strings.Split(host, ".")
	for _, l := range labels {
		if strings.HasPrefix(l, "xn--") {
			out = append(out, LinkPunycode)
			break
		}
	}
	for _, r := range host {
		if r > unicode.MaxASCII {
			out = append(out, LinkPunycode)
			break
		}
	}
	if riskyTLDs[labels[len(labels)-1]] {
		out = append(out, LinkRiskyTLD)
	}
	if lookalike(host) {
		out = append(out, LinkLookalike)
	}
	return out
}

// lookalike: the host names a brand but is neither one of its domains nor a subdomain of one.
func lookalike(host string) bool {
	for name, own := range brands {
		if !strings.Contains(host, name) {
			continue
		}
		mine := false
		for _, d := range own {
			if host == d || strings.HasSuffix(host, "."+d) {
				mine = true
				break
			}
		}
		if !mine {
			return true
		}
	}
	return false
}

// LinkRisk is the score of flags (each counted once).
func LinkRisk(flags []LinkFlag) int {
	n := 0
	for _, f := range flags {
		n += linkWeights[f]
	}
	return n
}

// evidenceTexts are the free-text fields of a snapshot that can carry a link.
func evidenceTexts(e *Evidence) []string {
	if e == nil {
		return nil
	}
	out := []string{e.Text, e.Bio, e.Website, e.ListDescription, e.CommunityDescription, e.BeaconDetails, e.BeaconVenue,
		e.ArticleTitle, e.ArticleBody, e.DisplayName, e.ListName, e.CommunityName, e.BeaconTitle}
	for _, r := range e.CommunityRules {
		out = append(out, r.Title, r.Text)
	}
	return out
}
