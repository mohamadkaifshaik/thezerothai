package posts

import (
	"context"
	"net"
	"net/url"
	"regexp"
	"strings"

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

// MaxScanLinks bounds how many links of one post are checked (a post is at most a few hundred characters).
const MaxScanLinks = 10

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

// LinkKeys normalizes one link into the keys a flagged entry is matched on: "host:<domain>" for the host and each parent
// domain (so flagging scam.example also catches promo.scam.example), and "url:<host><path>" for the page itself. The
// scheme, a leading www., the port, the query (?utm_source=..., tracking ids) and the fragment are dropped, the host is
// lower-cased and a trailing slash removed, so the same page shared with different tracking parameters matches. nil for
// anything that is not an http(s) link with a public host name.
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
	var keys []string
	labels := strings.Split(host, ".")
	for i := 0; i+1 < len(labels); i++ {
		keys = append(keys, "host:"+strings.Join(labels[i:], "."))
	}
	path := strings.TrimRight(u.EscapedPath(), "/")
	if path != "" {
		keys = append(keys, "url:"+host+path)
	}
	return keys
}

// linkKeysOf is the deduplicated keys of every link in text.
func linkKeysOf(links []string) []string {
	var out []string
	seen := map[string]bool{}
	for _, l := range links {
		for _, k := range LinkKeys(l) {
			if !seen[k] {
				seen[k] = true
				out = append(out, k)
			}
		}
	}
	return out
}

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
