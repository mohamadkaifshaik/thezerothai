package stories

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"unicode"

	"golang.org/x/net/publicsuffix"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/riskhash"
)

// The anti-brigading inputs of a vote. Only keyed, node-salted hashes are ever stored: the same device or network gives
// unrelated values on two nodes, and without the key the values reveal nothing.

// VoteHasher derives the dedup hashes of a vote. The key is a server secret (the apiserver derives it from an existing
// secret with a domain-separation label); a nil *VoteHasher hashes nothing (no device or network dedup).
type VoteHasher struct {
	key []byte
	// proxyHops is ratelimit.ResolveClientIP's trusted proxy hops (cfg.TrustedProxyHops).
	proxyHops int
}

// NewVoteHasher derives the hashing key from secret under a fixed label, so the secret's other uses never meet these
// values.
func NewVoteHasher(secret []byte, proxyHops int) *VoteHasher {
	m := hmac.New(sha256.New, secret)
	m.Write([]byte("dzeroth/full_story/vote_dedup/v1"))
	return &VoteHasher{key: m.Sum(nil), proxyHops: proxyHops}
}

func (h *VoteHasher) sum(kind, nodeID, value string) string {
	m := hmac.New(sha256.New, h.key)
	m.Write([]byte(kind + "\x00" + nodeID + "\x00" + value))
	return hex.EncodeToString(m.Sum(nil))
}

// device is the hash of the app's install token on nodeID ("" without a token).
func (h *VoteHasher) device(nodeID, token string) string {
	if h == nil || token == "" {
		return ""
	}
	return h.sum("device", nodeID, token)
}

// subnet is the hash of the caller's network on nodeID: the /24 of an IPv4 address, the /48 of an IPv6 one, from the
// trusted X-Forwarded-For entry ("" when no address resolves).
func (h *VoteHasher) subnet(nodeID string, header http.Header) string {
	if h == nil {
		return ""
	}
	p, ok := riskhash.SubnetOf(ratelimit.ResolveClientIP(header, h.proxyHops).IP)
	if !ok {
		return ""
	}
	return h.sum("subnet", nodeID, p)
}

// validateDeviceToken bounds the optional install token (printable, at most MaxDeviceTokenBytes).
func validateDeviceToken(t string) error {
	if len(t) > MaxDeviceTokenBytes || strings.IndexFunc(t, func(r rune) bool { return !unicode.IsPrint(r) || unicode.IsSpace(r) }) >= 0 {
		return apierr.Validation("device_token", "device_token must be at most 128 printable characters")
	}
	return nil
}

// eligible is the part of the earned-vote rule read before the transaction: an account older than VotingMinAccountAge
// with a verified contact (Google or Apple sign-in, or a password account with a verified email), whose vote (voteNone
// for a report) does not serve its own side. A helpful vote does not count from a follower of the node's author, and a
// vote against the node or a report does not count from a follower of the post's author, nor such a vote from that author
// themselves. The other way round both count: someone who follows the post's author and still finds the context helpful
// speaks against their own side. A failed read fails the call (never counts the vote).
func (s *Server) eligible(ctx context.Context, uid string, n *nodeDoc, vote string) (bool, error) {
	if ok, err := s.standing(ctx, uid); err != nil || !ok {
		return false, err
	}
	side := n.PostAuthorID
	if vote == voteHelpful {
		side = n.AuthorID
	}
	if side == "" || s.follows == nil {
		return true, nil
	}
	if side == uid {
		return vote == voteNone, nil // the post's author may report an abusive note, not vote it down
	}
	follows, err := s.follows.FollowsAny(ctx, uid, []string{side})
	if err != nil {
		return false, unavailable(logger.RedactErr(fmt.Errorf("stories: follow isolation: %w", err), side, uid))
	}
	return !follows, nil
}

// standing is the account half of the earned-vote rule: a verified contact and an account older than
// VotingMinAccountAge.
func (s *Server) standing(ctx context.Context, uid string) (bool, error) {
	c, ok := authn.ClaimsFromContext(ctx)
	if !ok || c.IdentityGate(false) != authn.GatePass || s.accounts == nil {
		return false, nil
	}
	created, _, err := s.accounts.Standing(ctx, uid)
	if err != nil {
		return false, logger.RedactErr(fmt.Errorf("stories: account standing: %w", err), uid)
	}
	return !created.IsZero() && s.now().Sub(created) > VotingMinAccountAge, nil
}

// canRate is standing for a read: whether uid is shown notes still in review. A failed read hides them (it never fails
// the read of the published notes).
func (s *Server) canRate(ctx context.Context, uid string) bool {
	ok, err := s.standing(ctx, uid)
	if err != nil {
		logger.SetRequestField(ctx, "story_rater_check_failed", true)
	}
	return ok
}

// RootDomain is the registrable domain of a link's host ("reuters.com" for https://www.reuters.com/world, "bbc.co.uk"
// for news.bbc.co.uk): what the source chip shows and what the circular-source and domain-age rules compare. "" for a
// link without a host.
func RootDomain(raw string) string {
	u, err := url.Parse(raw)
	if err != nil {
		return ""
	}
	host := strings.TrimSuffix(strings.ToLower(u.Hostname()), ".")
	if host == "" {
		return ""
	}
	if d, err := publicsuffix.EffectiveTLDPlusOne(host); err == nil {
		return d
	}
	return strings.TrimPrefix(host, "www.")
}

// checkSource is AddStoryNode's source rules, after the post is authorized: the source may not be on the operator scam
// list (WithScamLinks; a failed lookup fails closed, UNAVAILABLE), may not share a root domain with a link in the post
// itself (a post cannot be its own evidence), and its root domain must be at least
// MinSourceDomainAge old by its RDAP registration date. The age lookup fails open: an error or an unknown date allows
// the source (logged without the domain).
func (s *Server) checkSource(ctx context.Context, sourceURL, postText string) error {
	if s.scam != nil {
		// The source is the final page (resolveSource): a scam link cannot be cited as evidence, redirected or not.
		id, err := s.scam.MatchScam(ctx, posts.LinkKeys(sourceURL))
		if err != nil {
			return unavailable(fmt.Errorf("stories: match scam source: %w", err))
		}
		if id != "" {
			return precondition(reasonScamSource, "this link has been flagged as a scam and can't be used as a source")
		}
	}
	root := RootDomain(sourceURL)
	for _, l := range posts.ExtractLinks(postText) {
		if root != "" && RootDomain(l) == root {
			return precondition(reasonCircular, "the source can't be the same site the post links to")
		}
	}
	if s.domains == nil || root == "" {
		return nil
	}
	at, ok, err := s.domains.RegisteredAt(ctx, root)
	// The rule fails open: say so in the request log, by top-level domain only (never the domain itself), so the TLDs
	// that are never checked (no RDAP service, or lookups failing) show up.
	tld := root[strings.LastIndexByte(root, '.')+1:]
	if err != nil {
		logger.SetRequestField(ctx, "source_age_lookup_failed", true)
		logger.SetRequestField(ctx, "source_age_fail_open_tld", tld)
		return nil
	}
	if !ok {
		logger.SetRequestField(ctx, "source_age_fail_open_tld", tld)
	}
	if ok && s.now().Sub(at) < MinSourceDomainAge {
		return precondition(reasonSourceTooNew, "this source's website is too new to be used as evidence")
	}
	return nil
}
