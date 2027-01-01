package stories

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/riskhash"
)

type fakeFollows struct {
	edges map[string]bool // follower>followee
	err   error
}

func (f fakeFollows) FollowsAny(_ context.Context, follower string, targets []string) (bool, error) {
	if f.err != nil {
		return false, f.err
	}
	for _, t := range targets {
		if f.edges[follower+">"+t] {
			return true, nil
		}
	}
	return false, nil
}

type fakeDomains map[string]time.Time

func (f fakeDomains) RegisteredAt(_ context.Context, d string) (time.Time, bool, error) {
	if d == "broken.example" {
		return time.Time{}, false, errors.New("rdap timeout")
	}
	at, ok := f[d]
	return at, ok, nil
}

// brigadeServer is a server with one pending node by u0 on postA, and the anti-brigading seams wired.
func brigadeServer(t *testing.T) (*Server, *memRepo, string) {
	t.Helper()
	s, repo := newTestServer(t)
	s.hasher = NewVoteHasher([]byte("test-secret"), 0)
	s.follows = fakeFollows{edges: map[string]bool{"u3>u0": true}}
	res, err := s.AddStoryNode(as("u0"), addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	return s, repo, res.Msg.GetNode().GetNodeId()
}

func voteFrom(s *Server, ctx context.Context, nodeID string, v sv.StoryVote, k int, device, ip string) (*sv.VoteStoryNodeResponse, error) {
	req := connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: v, IdempotencyKey: key(k), DeviceToken: device})
	if ip != "" {
		req.Header().Set("X-Forwarded-For", ip)
	}
	r, err := s.VoteStoryNode(ctx, req)
	if err != nil {
		return nil, err
	}
	return r.Msg, nil
}

func helpfulSeenBy(t *testing.T, s *Server, uid, storyID string) int32 {
	t.Helper()
	got, err := s.GetStory(as(uid), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
	if err != nil {
		t.Fatal(err)
	}
	return got.Msg.GetPending()[0].GetHelpfulCount()
}

func TestShadowMutedVoteIsInvisible(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	repo.voters["u1"] = &voterDoc{Muted: true}
	got, err := voteFrom(s, as("u1"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 10, "", "")
	if err != nil {
		t.Fatal(err)
	}
	// The muted caller sees its vote counted; nobody else does, and the stored counter did not move.
	if got.GetNode().GetHelpfulCount() != 1 || got.GetNode().GetViewerVote() != sv.StoryVote_STORY_VOTE_HELPFUL {
		t.Fatalf("muted caller's view: %v", got.GetNode())
	}
	storyID := got.GetStory().GetStoryId()
	if helpfulSeenBy(t, s, "u1", storyID) != 1 || helpfulSeenBy(t, s, "u9", storyID) != 0 || repo.byNode[nodeID].Helpful != 0 {
		t.Fatal("a muted vote moved the shared count")
	}
}

func TestUntrustedAccountsDoNotCount(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	repo.byNode[nodeID].Helpful = 0
	// An account younger than VotingMinAccountAge. Every vote here names its own phone, so only the rule under test drops it.
	s.accounts.(fakeAccounts)["young"] = struct {
		created  time.Time
		verified bool
	}{created: t0.Add(-6 * 24 * time.Hour)}
	if _, err := voteFrom(s, as("young"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 11, "install-young", ""); err != nil {
		t.Fatal(err)
	}
	// An old password account whose email is not verified.
	unverified := authn.WithClaims(context.Background(), authn.Claims{UID: "u2", SignInProvider: authn.SignInProviderPassword})
	if _, err := voteFrom(s, unverified, nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 12, "install-u2", ""); err != nil {
		t.Fatal(err)
	}
	// An account that follows the node's author.
	if _, err := voteFrom(s, as("u3"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 13, "install-u3", ""); err != nil {
		t.Fatal(err)
	}
	if repo.byNode[nodeID].Helpful != 0 {
		t.Fatalf("untrusted votes counted: %d", repo.byNode[nodeID].Helpful)
	}
	// So does a week-old one.
	s.accounts.(fakeAccounts)["young"] = struct {
		created  time.Time
		verified bool
	}{created: t0.Add(-8 * 24 * time.Hour)}
	if _, err := voteFrom(s, as("young"), nodeID, sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED, 15, "install-young", ""); err != nil || repo.byNode[nodeID].NoContext != 1 {
		t.Fatalf("a week-old account: %v %d", err, repo.byNode[nodeID].NoContext)
	}
	// A trusted, verified, non-following account counts.
	if _, err := voteFrom(s, as("u4"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 14, "install-u4", ""); err != nil || repo.byNode[nodeID].Helpful != 1 {
		t.Fatalf("trusted vote: %v helpful %d", err, repo.byNode[nodeID].Helpful)
	}
}

// A vote counts unless it serves the voter's own side: the note's author and their followers cannot push it up, and the
// post's author and their followers cannot push it down. Against their own side both count, or a popular account would
// have nobody left to rate the context on its posts.
func TestVotesForTheVotersOwnSideDoNotCount(t *testing.T) {
	const helpful, against, noNeed = sv.StoryVote_STORY_VOTE_HELPFUL, sv.StoryVote_STORY_VOTE_UNHELPFUL, sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED
	for _, c := range []struct {
		name, voter string
		vote        sv.StoryVote
		want        int64
	}{
		{"a fan of the note's author finds it helpful", "u3", helpful, 0},
		{"a fan of the note's author does not", "u3", against, 1},
		{"a fan of the post's author finds it helpful", "u4", helpful, 1},
		{"a fan of the post's author does not", "u4", against, 0},
		{"a fan of the post's author sees no need", "u4", noNeed, 0},
		{"the post's author finds it helpful", "u9", helpful, 1},
		{"the post's author does not", "u9", against, 0},
		{"someone else", "u5", against, 1},
	} {
		s, repo := newTestServer(t)
		repo.posts[postA].author = "u9"
		s.hasher = NewVoteHasher([]byte("test-secret"), 0)
		s.follows = fakeFollows{edges: map[string]bool{"u3>u0": true, "u4>u9": true}}
		res, err := s.AddStoryNode(as("u0"), addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 1))
		if err != nil {
			t.Fatal(err)
		}
		id := res.Msg.GetNode().GetNodeId()
		got, err := voteFrom(s, as(c.voter), id, c.vote, 10, "install-"+c.voter, "")
		if err != nil {
			t.Fatal(err)
		}
		if n := repo.byNode[id]; n.Helpful+n.Unhelpful+n.NoContext != c.want {
			t.Errorf("%s: counted %d, want %d", c.name, n.Helpful+n.Unhelpful+n.NoContext, c.want)
		}
		// The voter cannot tell.
		if n := got.GetNode(); n.GetHelpfulCount()+n.GetUnhelpfulCount()+n.GetNoContextNeededCount() != 1 {
			t.Errorf("%s: the voter sees %v", c.name, n)
		}
	}
}

// One person with several accounts and phones cannot publish their own note from one place.
func TestTheAuthorsOwnNetworkCannotPublish(t *testing.T) {
	s, repo := newTestServer(t)
	s.hasher = NewVoteHasher([]byte("test-secret"), 0)
	req := addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 1)
	req.Header().Set("X-Forwarded-For", "203.0.113.20")
	res, err := s.AddStoryNode(as("u0"), req)
	if err != nil {
		t.Fatal(err)
	}
	id := res.Msg.GetNode().GetNodeId()
	if n := repo.byNode[id].AuthorNetwork; len(n) != 64 {
		t.Fatalf("the note keeps %q of its network, want a hash", n)
	}
	for i, uid := range []string{"u1", "u2", "u3"} {
		if _, err := voteFrom(s, as(uid), id, sv.StoryVote_STORY_VOTE_HELPFUL, 10+i, "phone-"+uid, "203.0.113."+strconv.Itoa(30+i)); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[id]; n.Helpful != 0 || n.Status != nodePending {
		t.Fatalf("votes from home: %d helpful, %s", n.Helpful, n.Status)
	}
	for i, uid := range []string{"u4", "u5", "u6"} {
		if _, err := voteFrom(s, as(uid), id, sv.StoryVote_STORY_VOTE_HELPFUL, 20+i, "phone-"+uid, "198.51."+strconv.Itoa(i)+".7"); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[id]; n.Helpful != 3 || n.Status != nodePublished {
		t.Fatalf("votes from elsewhere: %d helpful, %s, want 3 and published", n.Helpful, n.Status)
	}
}

func TestFollowLookupFailureFailsTheVote(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	s.follows = fakeFollows{err: errors.New("graph down")}
	_, err := voteFrom(s, as("u4"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 15, "install-u4", "")
	if code, _ := reason(err); code != connect.CodeUnavailable || repo.byNode[nodeID].Helpful != 0 {
		t.Fatalf("got %v, want UNAVAILABLE and nothing written", err)
	}
}

func TestDeviceAndNetworkDedup(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	// Same phone, two accounts: only the first counts.
	for i, uid := range []string{"u4", "u5"} {
		if _, err := voteFrom(s, as(uid), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 20+i, "install-abc", "198.51.100.7"); err != nil {
			t.Fatal(err)
		}
	}
	if repo.byNode[nodeID].Helpful != 1 {
		t.Fatalf("same device and network: helpful %d, want 1", repo.byNode[nodeID].Helpful)
	}
	// Other phones on the same /24: up to MaxCountedPerSubnet accounts per network count (a shared office network is
	// not silenced), the next one does not.
	for i, uid := range []string{"u6", "u8", "u9"} {
		if _, err := voteFrom(s, as(uid), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 30+i, "install-n"+uid, "198.51.100."+strconv.Itoa(200+i)); err != nil {
			t.Fatal(err)
		}
	}
	if repo.byNode[nodeID].Helpful != MaxCountedPerSubnet {
		t.Fatalf("same /24: helpful %d, want %d", repo.byNode[nodeID].Helpful, MaxCountedPerSubnet)
	}
	// Another network, another device: counts.
	if _, err := voteFrom(s, as("u7"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 35, "install-ghi", "203.0.113.9"); err != nil || repo.byNode[nodeID].Helpful != MaxCountedPerSubnet+1 {
		t.Fatalf("other network: %v helpful %d", err, repo.byNode[nodeID].Helpful)
	}
	// The claim holder changing its vote keeps its weight.
	if _, err := voteFrom(s, as("u4"), nodeID, sv.StoryVote_STORY_VOTE_UNHELPFUL, 36, "install-abc", "198.51.100.7"); err != nil {
		t.Fatal(err)
	}
	if n := repo.byNode[nodeID]; n.Helpful != MaxCountedPerSubnet || n.Unhelpful != 1 {
		t.Fatalf("after change: %d/%d", n.Helpful, n.Unhelpful)
	}
	// Only hashes are stored, never the token or the address.
	for _, v := range repo.votesBy {
		if strings.Contains(v.DeviceHash+v.SubnetHash, "install") || strings.Contains(v.DeviceHash+v.SubnetHash, "198.51") {
			t.Fatalf("raw value stored: %+v", v)
		}
		if v.DeviceHash != "" && len(v.DeviceHash) != 64 {
			t.Fatalf("hash length %d", len(v.DeviceHash))
		}
	}
	bad := strings.Repeat("x", MaxDeviceTokenBytes+1)
	if _, err := voteFrom(s, as("u8"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 33, bad, ""); !hasReason(err, "device_token") {
		t.Fatalf("long token: %v", err)
	}
}

func TestVoteHasherSaltsPerNode(t *testing.T) {
	h := NewVoteHasher([]byte("k"), 0)
	first, again := h.device("n1", "tok"), h.device("n1", "tok")
	if first == h.device("n2", "tok") || first != again {
		t.Fatal("device hash must be stable per node and differ across nodes")
	}
	if NewVoteHasher([]byte("other"), 0).device("n1", "tok") == h.device("n1", "tok") {
		t.Fatal("the key must matter")
	}
	var nilHasher *VoteHasher
	if nilHasher.device("n1", "tok") != "" || nilHasher.subnet("n1", http.Header{}) != "" {
		t.Fatal("a nil hasher hashes nothing")
	}
	for ip, want := range map[string]string{
		"198.51.100.7": "198.51.100.0/24", "::ffff:198.51.100.7": "198.51.100.0/24",
		"2001:db8:1234:5678::1": "2001:db8:1234::/48", "garbage": "",
	} {
		if got, _ := riskhash.SubnetOf(ip); got != want {
			t.Errorf("riskhash.SubnetOf(%q) = %q, want %q", ip, got, want)
		}
	}
}

func TestSourceRules(t *testing.T) {
	s, repo := newTestServer(t)
	s.domains = fakeDomains{"fresh-deals.example": t0.Add(-10 * 24 * time.Hour), "reuters.com": t0.Add(-20 * 365 * 24 * time.Hour)}
	repo.posts[postA].text = "Huge sale! https://shop.promo.example.com/deal?id=7"
	add := func(src string, k int) error {
		r := addReq(postA, "Sale", sv.StoryPhase_STORY_PHASE_BEFORE, k)
		r.Msg.SourceUrl = src
		_, err := s.AddStoryNode(as("u1"), r)
		return err
	}
	if err := add("https://www.example.com/fact-check", 1); !hasReason(err, reasonCircular) {
		t.Fatalf("same root domain as the post's link: %v", err)
	}
	if err := add("https://fresh-deals.example/proof", 2); !hasReason(err, reasonSourceTooNew) {
		t.Fatalf("10-day-old domain: %v", err)
	}
	if err := add("https://broken.example/x", 3); err != nil {
		t.Fatalf("a failed age lookup must allow the source: %v", err)
	}
	res, err := s.AddStoryNode(as("u2"), func() *connect.Request[sv.AddStoryNodeRequest] {
		r := addReq(postA, "", sv.StoryPhase_STORY_PHASE_AFTER, 4)
		r.Msg.SourceUrl = "https://www.reuters.com/world/sale-was-fake"
		return r
	}())
	if err != nil || res.Msg.GetNode().GetSourceDomain() != "reuters.com" {
		t.Fatalf("old domain: %v %v", res, err)
	}
}

func TestRootDomain(t *testing.T) {
	for raw, want := range map[string]string{
		"https://www.reuters.com/world": "reuters.com", "https://news.bbc.co.uk/x": "bbc.co.uk",
		"http://free-deals-blog.xyz/": "free-deals-blog.xyz", "HTTPS://A.B.Example.COM.": "example.com", "not a url": "",
	} {
		if got := RootDomain(raw); got != want {
			t.Errorf("RootDomain(%q) = %q, want %q", raw, got, want)
		}
	}
}

func TestRDAP(t *testing.T) {
	calls := 0
	var srv *httptest.Server
	srv = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls++
		switch r.URL.Path {
		case "/bootstrap":
			_, _ = w.Write([]byte(`{"services":[[["example"],["` + srv.URL + `/reg/"]]]}`))
		case "/reg/domain/old.example":
			_, _ = w.Write([]byte(`{"events":[{"eventAction":"last changed","eventDate":"2026-11-01T00:00:00Z"},{"eventAction":"registration","eventDate":"2001-05-04T00:00:00Z"}]}`))
		case "/reg/domain/slow.example":
			time.Sleep(300 * time.Millisecond)
			_, _ = w.Write([]byte(`{}`))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()
	r := NewRDAP(srv.Client(), srv.URL+"/bootstrap")
	at, ok, err := r.RegisteredAt(context.Background(), "old.example")
	if err != nil || !ok || at.Year() != 2001 {
		t.Fatalf("old.example: %v %v %v", at, ok, err)
	}
	before := calls
	if _, _, _ = r.RegisteredAt(context.Background(), "OLD.example"); calls != before {
		t.Fatal("a cached answer was fetched again")
	}
	if _, ok, err = r.RegisteredAt(context.Background(), "missing.example"); ok || err != nil {
		t.Fatalf("unknown domain: %v %v", ok, err)
	}
	if _, ok, err = r.RegisteredAt(context.Background(), "nordap.zz"); ok || err != nil {
		t.Fatalf("a TLD without RDAP: %v %v", ok, err)
	}
	// Only here: a busy machine may need longer for the answers above.
	r.timeout = 100 * time.Millisecond
	if _, ok, err = r.RegisteredAt(context.Background(), "slow.example"); ok || err == nil {
		t.Fatalf("a slow registry must time out: %v %v", ok, err)
	}
}

// With device dedup on, a vote or report that names no device is recorded but never counted: leaving the token out is
// not a way around the one-account-per-device rule.
func TestMissingDeviceTokenDoesNotCount(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	for i, uid := range []string{"u4", "u5", "u6"} {
		if _, err := voteFrom(s, as(uid), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 40+i, "", "203.0.11"+strconv.Itoa(i)+".9"); err != nil {
			t.Fatalf("a tokenless vote still answers OK (shadow-mute): %v", err)
		}
	}
	if repo.byNode[nodeID].Helpful != 0 {
		t.Fatalf("tokenless votes counted: helpful %d", repo.byNode[nodeID].Helpful)
	}
	if _, err := voteFrom(s, as("u7"), nodeID, sv.StoryVote_STORY_VOTE_HELPFUL, 50, "install-u7", "203.0.120.9"); err != nil || repo.byNode[nodeID].Helpful != 1 {
		t.Fatalf("a vote with a device token: %v helpful %d", err, repo.byNode[nodeID].Helpful)
	}
}

// Concurrent lookups of one domain share one registry request; a failed bootstrap is remembered (no refetch storm);
// a registry redirect to another host is refused.
func TestRDAPHardening(t *testing.T) {
	var domainCalls, bootCalls atomic.Int32
	var srv *httptest.Server
	srv = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/bootstrap":
			bootCalls.Add(1)
			_, _ = w.Write([]byte(`{"services":[[["example"],["` + srv.URL + `/reg/"]]]}`))
		case "/reg/domain/busy.example":
			domainCalls.Add(1)
			time.Sleep(50 * time.Millisecond)
			_, _ = w.Write([]byte(`{"events":[{"eventAction":"registration","eventDate":"2001-05-04T00:00:00Z"}]}`))
		case "/reg/domain/away.example":
			http.Redirect(w, r, "https://elsewhere.invalid/x", http.StatusFound)
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()
	r := NewRDAP(srv.Client(), srv.URL+"/bootstrap")
	var wg sync.WaitGroup
	for range 20 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if _, ok, err := r.RegisteredAt(context.Background(), "busy.example"); !ok || err != nil {
				t.Errorf("busy.example: %v %v", ok, err)
			}
		}()
	}
	wg.Wait()
	if domainCalls.Load() != 1 || bootCalls.Load() != 1 {
		t.Fatalf("20 concurrent lookups made %d registry and %d bootstrap requests, want 1 and 1", domainCalls.Load(), bootCalls.Load())
	}
	if _, ok, err := r.RegisteredAt(context.Background(), "away.example"); ok || err == nil {
		t.Fatalf("an off-host redirect must be refused: %v %v", ok, err)
	}

	down := NewRDAP(srv.Client(), srv.URL+"/no-such-bootstrap")
	for i := range 5 {
		if _, ok, err := down.RegisteredAt(context.Background(), "d"+strconv.Itoa(i)+".example"); ok || err == nil {
			t.Fatalf("lookup with no bootstrap: %v %v", ok, err)
		}
	}
	if !errors.Is(func() error { _, err := down.base(context.Background(), "example"); return err }(), errRDAPBootstrapDown) {
		t.Fatal("a failed bootstrap must be remembered")
	}
}

// A full RDAP cache drops expired entries first and then only as many as it needs: it never forgets every known
// registration date at once (audit P3-11).
func TestRDAPCacheEvictsWithoutClearing(t *testing.T) {
	now := time.Date(2026, 12, 19, 0, 0, 0, 0, time.UTC)
	r := &RDAP{maxCached: 3, cache: map[string]rdapEntry{
		"old.example":   {expires: now.Add(-time.Minute)},
		"live1.example": {ok: true, expires: now.Add(time.Hour)},
		"live2.example": {ok: true, expires: now.Add(time.Hour)},
	}}
	r.evictLocked(now)
	if _, stale := r.cache["old.example"]; stale || len(r.cache) != 2 {
		t.Fatalf("after evicting an expired entry: %v", r.cache)
	}
	r.cache["live3.example"] = rdapEntry{ok: true, expires: now.Add(time.Hour)}
	r.evictLocked(now)
	if len(r.cache) != 2 {
		t.Fatalf("a full cache of live entries kept %d, want 2 (one slot freed, the rest kept)", len(r.cache))
	}
}
