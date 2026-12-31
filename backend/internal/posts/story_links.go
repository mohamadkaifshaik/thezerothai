package posts

import (
	"context"
	"net"
	"net/url"
	"regexp"
	"slices"
	"strings"

	"golang.org/x/net/idna"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Scam, fake promo and phishing protection (the Full Story add-on). Operators mark a story SCAM_WARNING with the links
// it is about (stories.flaggedUrls, normalized keys from LinkKeys). A new post whose text carries one of those links is
// linked to that story at creation, before anyone sees it: it shows the red pill at once, and Explore leaves it out of
// its non-follower sources (a scam story is always misleading).

// ScamLinks is the seam to the stories module's scam-link index (stories.NewScamLinks; posts imports no other module).
type ScamLinks interface {
	// MatchScam answers the id of a SCAM_WARNING story that flags any of keys ("" for none). keys come from LinkKeys.
	MatchScam(ctx context.Context, keys []string) (storyID string, err error)
}

// LinkReputation is the optional hook for an outside reputation check of a new post's links (for example a Safe
// Browsing lookup). Not wired: no implementation calls out yet; a nil LinkReputation checks nothing.
type LinkReputation interface {
	// Flagged reports whether any of urls is known to be unsafe. It must be fast or asynchronous: post creation never
	// waits on it for long, and an error is ignored (logged without the links).
	Flagged(ctx context.Context, urls []string) (bool, error)
}

// MaxScanLinks bounds how many links of one post are checked. It is far above what a post's length allows in
// practice, so every link of a real post is scanned (a scam link cannot hide behind a few harmless ones); it only
// bounds the work on pathological input.
const MaxScanLinks = 100

// linkRe finds explicit web links in post text: http(s)://... or www.... (no bare domains: "end.of sentence" must not
// read as a link).
var linkRe = regexp.MustCompile(`(?i)\b(?:https?://|www\.)[^\s<>"'` + "`" + `]+`)

// ExtractLinks returns the distinct web links in text, at most MaxScanLinks, with trailing punctuation removed and
// www. links given an http:// scheme.
func ExtractLinks(text string) []string {
	var out []string
	seen := map[string]bool{}
	for _, m := range linkRe.FindAllString(text, -1) {
		m = strings.TrimRight(m, ".,;:!?)]}*_")
		if strings.HasPrefix(strings.ToLower(m), "www.") {
			m = "http://" + m
		}
		if m == "" || seen[m] {
			continue
		}
		seen[m] = true
		out = append(out, m)
		if len(out) == MaxScanLinks {
			break
		}
	}
	return out
}

// trackingParams are query parameters that only track a share; they are dropped from a link's keys (any utm_* too).
var trackingParams = map[string]bool{
	"fbclid": true, "gclid": true, "dclid": true, "gbraid": true, "wbraid": true, "msclkid": true, "yclid": true,
	"twclid": true, "ttclid": true, "igshid": true, "igsh": true, "si": true, "ref": true, "ref_src": true,
	"ref_url": true, "mc_cid": true, "mc_eid": true, "_hsenc": true, "_hsmi": true, "mkt_tok": true, "spm": true,
	"s_cid": true, "cmpid": true, "feature": true,
}

// isTrackingParam reports whether query parameter k only tracks a share.
func isTrackingParam(k string) bool {
	k = strings.ToLower(k)
	return strings.HasPrefix(k, "utm_") || trackingParams[k]
}

// meaningfulQuery is u's query without tracking parameters, keys sorted ("" when nothing is left): the part of a
// query that names the page (?v=... on a video site, ?id=... on a forum).
func meaningfulQuery(u *url.URL) string {
	q := u.Query()
	for k := range q {
		if isTrackingParam(k) {
			delete(q, k)
		}
	}
	return q.Encode() // url.Values.Encode sorts by key
}

// LinkKeys normalizes one link into the keys a flagged entry is matched on: "host:<domain>" for the host and each parent
// domain (so flagging scam.example also catches promo.scam.example), "url:<host><path>" for the page whatever its query,
// and "url:<host><path>?<query>" when the query has parameters that name the page. The scheme, a leading www., the
// port, tracking parameters (?utm_source=..., fbclid, ...) and the fragment are dropped, the host is lower-cased, the
// remaining query sorted and a trailing slash removed, so the same page shared with different tracking parameters
// matches. A page flagged with its query (youtube.com/watch?v=X) matches only that page; a page flagged without one
// matches it with any query (so a scammer cannot dodge it by adding ?x=1). nil for anything that is not an http(s)
// link with a public host name. A host deeper than maxHostKeys names gives its own key and those of its shortest parents,
// where a flagged domain is.
func LinkKeys(raw string) []string {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil {
		return nil
	}
	scheme := strings.ToLower(u.Scheme)
	if scheme != "http" && scheme != "https" {
		return nil
	}
	host := strings.TrimSuffix(strings.ToLower(u.Hostname()), ".")
	host = strings.TrimPrefix(host, "www.")
	if host == "" || net.ParseIP(strings.Trim(host, "[]")) != nil || !strings.Contains(host, ".") {
		return nil
	}
	// Keys use the ASCII (punycode) host, the form source links are stored in, so a Unicode and a punycode spelling
	// of one site match each other.
	if ascii, err := idna.Lookup.ToASCII(host); err == nil {
		host = ascii
	}
	labels := strings.Split(host, ".")
	if len(host) > maxHostLen || slices.ContainsFunc(labels, func(l string) bool { return l == "" || len(l) > maxLabelLen }) {
		return nil // no DNS name: it opens nothing, and its parents would be keys without bound
	}
	var keys []string
	for i := 0; i+1 < len(labels); i++ {
		if i > 0 && len(labels)-i > maxHostKeys {
			continue
		}
		keys = append(keys, "host:"+strings.Join(labels[i:], "."))
	}
	path := strings.TrimRight(u.EscapedPath(), "/")
	if path != "" {
		keys = append(keys, "url:"+host+path)
	}
	if q := meaningfulQuery(u); q != "" {
		keys = append(keys, "url:"+host+path+"?"+q)
	}
	return keys
}

// maxHostLen and maxLabelLen are the DNS limits on a name and on each of its parts; maxHostKeys bounds one link's keys.
const (
	maxHostLen  = 253
	maxLabelLen = 63
	maxHostKeys = 10
)

// linkKeysOf is the deduplicated keys of every link, the url: keys of all links first (the most specific matches are
// asked first when the keys are queried in chunks).
func linkKeysOf(links []string) []string {
	var urls, hosts []string
	seen := map[string]bool{}
	for _, l := range links {
		for _, k := range LinkKeys(l) {
			if seen[k] {
				continue
			}
			seen[k] = true
			if strings.HasPrefix(k, "url:") {
				urls = append(urls, k)
			} else {
				hosts = append(hosts, k)
			}
		}
	}
	return append(urls, hosts...)
}

// PostLinkKeys is the link keys stored on a new post (posts/{id}.linkKeys): every link of text, so an operator who flags
// a link later can find the posts that already carry it (stories.Operator.BackfillScam). nil without links.
func PostLinkKeys(text string) []string {
	return linkKeysOf(ExtractLinks(text))
}

// ShortLinks resolves the link shorteners among a post's links (bit.ly, t.co, ...) to the pages they lead to, so a
// shortened scam link is matched against the scam list as the page it hides. The stories module implements it with the
// SSRF-safe redirect resolver; links it cannot resolve in time are left out (the check never fails a post).
type ShortLinks interface {
	ResolveShortLinks(ctx context.Context, links []string) []string
}

// SetShortLinks wires the shortener resolver (apiserver). nil resolves nothing.
func (s *service) SetShortLinks(r ShortLinks) { s.shortLinks = r }

// SetScamLinks wires the scam-link index (apiserver). nil checks nothing.
func (s *service) SetScamLinks(l ScamLinks) { s.scams = l }

// SetFullStoryOff wires the global FEATURE_FULL_STORY check of the scheduled publish paths (apiserver).
func (s *service) SetFullStoryOff(off func() bool) { s.fullStoryOff = off }

// scheduledScamStory is the scam-link check of a scheduled post, run on the text as it is published (after any
// UpdateScheduledPost edit), so a draft cannot be scheduled clean and edited to carry a flagged link. Published posts
// cannot be edited, so this and CreatePost are the only places a post's links are set.
func (s *service) scheduledScamStory(ctx context.Context, text string) string {
	return s.scamStoryFor(ctx, text, s.fullStoryOff == nil || s.fullStoryOff())
}

// SetLinkReputation wires the optional outside link check (apiserver). nil checks nothing.
func (s *service) SetLinkReputation(r LinkReputation) { s.reputation = r }

// scamStoryFor is the create-time check: the SCAM_WARNING story a new post's links match, "" for none. It never fails
// the post: while FEATURE_FULL_STORY is globally off, without the seam, without links or on a failed read it answers ""
// (logged without the links). The optional reputation hook only marks the request log for now.
func (s *service) scamStoryFor(ctx context.Context, text string, globallyOff bool) string {
	if s.scams == nil || globallyOff {
		return ""
	}
	links := ExtractLinks(text)
	if len(links) == 0 {
		return ""
	}
	if s.reputation != nil {
		if flagged, err := s.reputation.Flagged(ctx, links); err == nil && flagged {
			logger.SetRequestField(ctx, "link_reputation_flagged", true)
		}
	}
	if s.shortLinks != nil {
		// A shortened link is judged as the page it leads to (its own keys stay too).
		links = append(links, s.shortLinks.ResolveShortLinks(ctx, links)...)
	}
	id, err := s.scams.MatchScam(ctx, linkKeysOf(links))
	if err != nil {
		logger.SetRequestField(ctx, "scam_link_check_failed", true)
		return ""
	}
	if id != "" {
		logger.SetRequestField(ctx, "scam_link_matched", true)
	}
	return id
}
