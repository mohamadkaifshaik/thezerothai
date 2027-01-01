package stories

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strconv"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
)

// fakeRedirects maps a typed link to its final page or to an error.
type fakeRedirects map[string]any

func (f fakeRedirects) Resolve(_ context.Context, raw string) (string, error) {
	switch v := f[raw].(type) {
	case string:
		return v, nil
	case error:
		return "", v
	}
	return raw, nil
}

func addSource(s *Server, uid, src string, k int) (*sv.AddStoryNodeResponse, error) {
	r := addReq(postA, "Sale", sv.StoryPhase_STORY_PHASE_BEFORE, k)
	r.Msg.SourceUrl = src
	res, err := s.AddStoryNode(as(uid), r)
	if err != nil {
		return nil, err
	}
	return res.Msg, nil
}

func TestShortenersAreRefused(t *testing.T) {
	s, _ := newTestServer(t)
	for i, src := range []string{"https://bit.ly/3xYz", "http://tinyurl.com/abc", "https://t.co/x1", "https://rb.gy/q",
		"https://goo.gl/maps/1", "https://shorturl.at/abc", "https://www.bit.ly/abc"} {
		if _, err := addSource(s, "u1", src, 100+i); !hasReason(err, reasonShortener) {
			t.Errorf("%s: got %v, want url_shortener", src, err)
		}
	}
	if IsShortener("https://www.reuters.com/x") || IsShortener("https://youtu.be/abc") {
		t.Fatal("a real site is not a shortener")
	}
}

func TestSourceIsStoredAsItsFinalPage(t *testing.T) {
	s, repo := newTestServer(t)
	repo.posts[postA].text = "Win a phone! https://claim-prize.example.net/win"
	s.domains = fakeDomains{"brand-new-proof.example": t0.Add(-5 * 24 * time.Hour)}
	s.redirects = fakeRedirects{
		"https://news.example.org/r/1":      "https://www.reuters.com/fact-check/phone-giveaway-fake",
		"https://news.example.org/r/circle": "https://claim-prize.example.net/proof",
		"https://news.example.org/r/young":  "https://brand-new-proof.example/x",
		"https://news.example.org/r/short":  "https://bit.ly/zz",
		"https://news.example.org/r/ip":     "https://10.0.0.8/admin",
		"https://news.example.org/r/loop":   ErrTooManyRedirects,
		"https://news.example.org/r/inside": ErrUnsafeSource,
		"https://news.example.org/r/down":   errors.New("dial tcp: i/o timeout"),
	}
	got, err := addSource(s, "u1", "https://news.example.org/r/1", 1)
	if err != nil || got.GetNode().GetSourceUrl() != "https://www.reuters.com/fact-check/phone-giveaway-fake" ||
		got.GetNode().GetSourceDomain() != "reuters.com" {
		t.Fatalf("final page: %v %v", got, err)
	}
	for k, c := range []struct{ src, reason string }{
		{"https://news.example.org/r/circle", reasonCircular},
		{"https://news.example.org/r/young", reasonSourceTooNew},
		{"https://news.example.org/r/short", reasonShortener},
		{"https://news.example.org/r/ip", reasonSourceRedirects},
		{"https://news.example.org/r/loop", reasonSourceRedirects},
		{"https://news.example.org/r/inside", reasonSourceRedirects},
	} {
		if _, err := addSource(s, "u2", c.src, 10+k); !hasReason(err, c.reason) {
			t.Errorf("%s: got %v, want %s", c.src, err, c.reason)
		}
	}
	// The site cannot be reached: the source is refused (a redirector that stalls on purpose cannot hide its target).
	if _, err = addSource(s, "u2", "https://news.example.org/r/down", 20); !hasReason(err, reasonSourceUnreachable) {
		t.Fatalf("unreachable source: %v", err)
	}
}

// loopbackResolver reaches an httptest server: loopback and public addresses, any port. Everything else (private,
// link-local metadata) stays refused.
func loopbackResolver() *RedirectResolver {
	return newRedirectResolver(dialPolicy{
		allowAddr: func(a netip.Addr) bool { return a.IsLoopback() || PublicAddr(a) },
		allowPort: func(string) bool { return true },
	})
}

func TestRedirectResolver(t *testing.T) {
	var srv *httptest.Server
	srv = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case strings.HasPrefix(r.URL.Path, "/hop/"):
			n, err := strconv.Atoi(strings.TrimPrefix(r.URL.Path, "/hop/"))
			if err != nil {
				w.WriteHeader(http.StatusBadRequest)
				return
			}
			if n == 0 {
				w.WriteHeader(http.StatusOK)
				return
			}
			http.Redirect(w, r, fmt.Sprintf("%s/hop/%d", srv.URL, n-1), http.StatusFound)
		case r.URL.Path == "/metadata":
			http.Redirect(w, r, "http://169.254.169.254/computeMetadata/v1/", http.StatusFound)
		case r.URL.Path == "/private":
			http.Redirect(w, r, "http://10.1.2.3/", http.StatusMovedPermanently)
		case r.URL.Path == "/ftp":
			http.Redirect(w, r, "ftp://files.example.com/x", http.StatusFound)
		case r.URL.Path == "/nohead":
			if r.Method == http.MethodHead {
				w.WriteHeader(http.StatusMethodNotAllowed)
				return
			}
			http.Redirect(w, r, srv.URL+"/hop/0", http.StatusFound)
		}
	}))
	defer srv.Close()
	ctx := context.Background()

	// The production policy never reaches loopback, even on a URL that names it.
	if _, err := NewRedirectResolver().Resolve(ctx, srv.URL+"/hop/0"); !errors.Is(err, ErrUnsafeSource) {
		t.Fatalf("loopback with the public policy: %v", err)
	}
	r := loopbackResolver()
	final, err := r.Resolve(ctx, srv.URL+"/hop/3")
	if err != nil || final != srv.URL+"/hop/0" {
		t.Fatalf("3 redirects: %q %v", final, err)
	}
	if _, err := r.Resolve(ctx, srv.URL+"/hop/4"); !errors.Is(err, ErrTooManyRedirects) {
		t.Fatalf("4 redirects: %v", err)
	}
	for _, p := range []string{"/metadata", "/private", "/ftp"} {
		if _, err := r.Resolve(ctx, srv.URL+p); !errors.Is(err, ErrUnsafeSource) {
			t.Errorf("%s: got %v, want ErrUnsafeSource", p, err)
		}
	}
	if final, err := r.Resolve(ctx, srv.URL+"/nohead"); err != nil || final != srv.URL+"/hop/0" {
		t.Fatalf("HEAD refused, GET fallback: %q %v", final, err)
	}
	if _, err := r.Resolve(ctx, "file:///etc/passwd"); !errors.Is(err, ErrUnsafeSource) {
		t.Fatalf("file scheme: %v", err)
	}
}

func TestPublicAddr(t *testing.T) {
	for s, want := range map[string]bool{
		"8.8.8.8": true, "2606:4700:4700::1111": true, "151.101.1.69": true,
		"127.0.0.1": false, "10.0.0.1": false, "172.16.5.4": false, "192.168.1.1": false, "169.254.169.254": false,
		"100.64.0.1": false, "0.0.0.0": false, "255.255.255.255": false, "::1": false, "fe80::1": false,
		"fd00:ec2::254": false, "::ffff:127.0.0.1": false, "64:ff9b::a00:1": false, "198.18.0.1": false, "224.0.0.1": false,
	} {
		if got := PublicAddr(netip.MustParseAddr(s)); got != want {
			t.Errorf("PublicAddr(%s) = %v, want %v", s, got, want)
		}
	}
}

func reportFrom(s *Server, ctx context.Context, nodeID string, k int, device, ip string) error {
	req := connect.NewRequest(&sv.ReportStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, IdempotencyKey: key(k), DeviceToken: device})
	if ip != "" {
		req.Header().Set("X-Forwarded-For", ip)
	}
	_, err := s.ReportStoryNode(ctx, req)
	return err
}

// Dismissal (no_context_needed) is weighed like any vote: one device or network, or untrusted accounts, cannot
// dismiss a debunk.
func TestNoContextVotesAreEarned(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	for i, uid := range []string{"u4", "u5", "u6", "u7"} {
		if _, err := voteFrom(s, as(uid), nodeID, sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED, 30+i, "farm-phone", ""); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[nodeID]; n.NoContext != 1 || n.Status != nodePending {
		t.Fatalf("one device dismissed the node: count %d status %s", n.NoContext, n.Status)
	}
	// A muted account does not count either, from its own phone.
	repo.voters["u8"] = &voterDoc{Muted: true}
	if _, err := voteFrom(s, as("u8"), nodeID, sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED, 40, "phone-u8", ""); err != nil || repo.byNode[nodeID].NoContext != 1 {
		t.Fatalf("a muted account's dismissal: %v %d", err, repo.byNode[nodeID].NoContext)
	}
}

// Reports freeze a published node only when they are earned the same way.
func TestReportsAreEarned(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	n := repo.byNode[nodeID]
	n.PostAuthorID = "u2"
	s.follows = fakeFollows{edges: map[string]bool{"u3>u2": true}}
	n.Status = nodePublished
	repo.stories[n.StoryID].PublishedNodeCount = 1
	// Three accounts on one network and one phone: one report counts.
	for i, uid := range []string{"u4", "u5", "u6"} {
		if err := reportFrom(s, as(uid), nodeID, 50+i, "farm-phone", "203.0.113.9"); err != nil {
			t.Fatal(err)
		}
	}
	// A follower of the post's author and a muted account, each from its own phone: recorded, not counted.
	repo.voters["u8"] = &voterDoc{Muted: true}
	for i, uid := range []string{"u3", "u8"} {
		if err := reportFrom(s, as(uid), nodeID, 60+i, "phone-"+uid, ""); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[nodeID]; n.Reports != 1 || n.Status != nodePublished || n.Frozen {
		t.Fatalf("brigaded reports froze the node: reports %d status %s", n.Reports, n.Status)
	}
	// Two more independent, trusted accounts reach the freeze.
	for i, uid := range []string{"u9", "u10"} {
		if err := reportFrom(s, as(uid), nodeID, 70+i, fmt.Sprintf("phone-%d", i), fmt.Sprintf("198.51.%d.1", i)); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[nodeID]; n.Reports != 3 || !n.Frozen {
		t.Fatalf("earned reports: reports %d frozen %v", n.Reports, n.Frozen)
	}
	// The caller's own node is refused before any read of the voter.
	if err := reportFrom(s, as("u0"), nodeID, 80, "", ""); !hasReason(err, reasonOwnNode) {
		t.Fatalf("own node: %v", err)
	}
}
