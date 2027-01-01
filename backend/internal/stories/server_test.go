package stories

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// memRepo is the in-memory repository: the same decide* rules as firestoreRepo, under one lock (the transaction).
type memRepo struct {
	mu      sync.Mutex
	stories map[string]*storyDoc
	byNode  map[string]*nodeDoc
	votesBy map[string]*voteDoc
	idem    map[string][2]string // key -> hash, nodeId
	posts   map[string]*memPost
	voters  map[string]*voterDoc
	claims  map[string]*claimDoc
	// contributor totals, the ledger by record id, and the counted opens per story.
	totals map[string]*contributorDoc
	events map[string]*rewardEventDoc
	reads  map[string]int
}

type memPost struct {
	kind    posts.Kind
	storyID string
	text    string
	author  string
	quoteOf string
}

func newMemRepo() *memRepo {
	return &memRepo{stories: map[string]*storyDoc{}, byNode: map[string]*nodeDoc{}, votesBy: map[string]*voteDoc{}, idem: map[string][2]string{}, posts: map[string]*memPost{}, voters: map[string]*voterDoc{}, claims: map[string]*claimDoc{},
		totals: map[string]*contributorDoc{}, events: map[string]*rewardEventDoc{}, reads: map[string]int{}}
}

func (m *memRepo) story(_ context.Context, id string) (*storyDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s, ok := m.stories[id]
	if !ok {
		return nil, ErrStoryNotFound
	}
	cp := *s
	return &cp, nil
}

func (m *memRepo) nodes(_ context.Context, storyID string) ([]*nodeDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []*nodeDoc
	for _, n := range m.byNode {
		if n.StoryID == storyID {
			cp := *n
			out = append(out, &cp)
		}
	}
	return out, nil
}

func (m *memRepo) votes(_ context.Context, uid string, ids []string) (map[string]*voteDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := map[string]*voteDoc{}
	for _, id := range ids {
		if v, ok := m.votesBy[voteDocID(id, uid)]; ok {
			cp := *v
			out[id] = &cp
		}
	}
	return out, nil
}

func (m *memRepo) summaries(_ context.Context, ids []string) (map[string]*storyDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := map[string]*storyDoc{}
	for _, id := range ids {
		if s, ok := m.stories[id]; ok {
			cp := *s
			out[id] = &cp
		}
	}
	return out, nil
}

func (m *memRepo) add(_ context.Context, in addInput) (addResult, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.idem[in.IdemKey]; ok {
		if rec[0] != in.RequestHash {
			return addResult{}, errKeyReused()
		}
		n := *m.byNode[rec[1]]
		s := *m.stories[n.StoryID]
		return addResult{Story: &s, Node: &n}, nil
	}
	p, ok := m.posts[in.PostID]
	if !ok || (in.AnswerPostID != "" && m.posts[in.AnswerPostID] == nil) {
		return addResult{}, errPostNotFound()
	}
	target := p.storyID
	if target == "" {
		target = in.StoryID
	}
	existing := m.stories[target]
	var mine []*nodeDoc
	for _, n := range m.byNode {
		if n.StoryID == target && n.AuthorID == in.UID {
			mine = append(mine, n)
		}
	}
	plan, err := decideAdd(in, p.kind, p.storyID, existing, mine)
	if err != nil {
		return addResult{}, err
	}
	c := m.contributor(in.UID)
	if err = c.countAdd(in.Now); err != nil {
		return addResult{}, err
	}
	if in.DryRun {
		return addResult{}, nil
	}
	m.totals[in.UID] = c
	m.stories[plan.Story.ID] = plan.Story
	m.byNode[plan.Node.ID] = plan.Node
	if plan.Link {
		p.storyID = plan.Story.ID
	}
	m.idem[in.IdemKey] = [2]string{in.RequestHash, plan.Node.ID}
	s, n := *plan.Story, *plan.Node
	return addResult{Story: &s, Node: &n}, nil
}

func (m *memRepo) replayed(_ context.Context, in addInput) (addResult, bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.idem[in.IdemKey]
	if !ok {
		return addResult{}, false, nil
	}
	if rec[0] != in.RequestHash {
		return addResult{}, true, errKeyReused()
	}
	n := *m.byNode[rec[1]]
	st := *m.stories[n.StoryID]
	return addResult{Story: &st, Node: &n}, true, nil
}

func (m *memRepo) state(uid, nodeID string) (*nodeDoc, *storyDoc, *voteDoc, error) {
	n, ok := m.byNode[nodeID]
	if !ok {
		return nil, nil, nil, ErrNodeNotFound
	}
	return n, m.stories[n.StoryID], m.votesBy[voteDocID(nodeID, uid)], nil
}

// contributor is a copy of uid's totals (empty when it has none).
func (m *memRepo) contributor(uid string) *contributorDoc {
	if c, ok := m.totals[uid]; ok {
		cp := *c
		return &cp
	}
	return &contributorDoc{}
}

func (m *memRepo) contributors(_ context.Context, uids []string) (map[string]*contributorDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := map[string]*contributorDoc{}
	for _, uid := range uids {
		if _, ok := m.totals[uid]; ok {
			out[uid] = m.contributor(uid)
		}
	}
	return out, nil
}

func (m *memRepo) myNodes(_ context.Context, uid, after string, limit int) ([]*nodeDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if n, ok := m.byNode[after]; after != "" && (!ok || n.AuthorID != uid) {
		return nil, ErrNodeNotFound
	}
	var out []*nodeDoc
	for _, n := range m.byNode {
		if n.AuthorID == uid && (after == "" || n.ID < after) { // the test ids grow with time
			cp := *n
			out = append(out, &cp)
		}
	}
	slices.SortFunc(out, func(a, b *nodeDoc) int { return strings.Compare(b.ID, a.ID) })
	return out[:min(limit, len(out))], nil
}

func (m *memRepo) pending(_ context.Context, before string, limit int) ([]*nodeDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []*nodeDoc
	for _, n := range m.byNode {
		if n.Status == nodePending && (before == "" || n.ID < before) {
			cp := *n
			out = append(out, &cp)
		}
	}
	slices.SortFunc(out, func(a, b *nodeDoc) int { return strings.Compare(b.ID, a.ID) })
	return out[:min(limit, len(out))], nil
}

func (m *memRepo) wroteIn(_ context.Context, uid, storyID string) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, n := range m.byNode {
		if n.StoryID == storyID && n.AuthorID == uid {
			return true, nil
		}
	}
	return false, nil
}

func (m *memRepo) addRead(_ context.Context, storyID string, _ time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.reads[storyID]++
	return nil
}

func (m *memRepo) commit(res voteResult, uid, nodeID string) {
	if res.Transition != transitionNone && needsSettle(res.Node) {
		c := m.contributor(res.Node.AuthorID)
		if ev := settle(res.Node, c, res.Node.UpdatedAt); ev != nil {
			m.events[ev.id()] = ev
		}
		m.totals[res.Node.AuthorID] = c
	}
	m.votesBy[voteDocID(nodeID, uid)] = res.Mine
	m.byNode[nodeID] = res.Node
	if trackLead(res.Story, res.Node) {
		var ns []*nodeDoc
		for _, n := range m.byNode {
			if n.StoryID == res.Story.ID {
				ns = append(ns, n)
			}
		}
		res.Story.Lead = bestLead(ns, nodeID)
	}
	m.stories[res.Story.ID] = res.Story
}

func (m *memRepo) node(_ context.Context, id string) (*nodeDoc, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	n, ok := m.byNode[id]
	if !ok {
		return nil, ErrNodeNotFound
	}
	cp := *n
	return &cp, nil
}

func (m *memRepo) voteState(in voteInput) (voteState, error) {
	n, s, mine, err := m.state(in.UID, in.NodeID)
	if err != nil {
		return voteState{}, err
	}
	st := voteState{Node: n, Story: s, Mine: mine, Voter: m.voters[in.UID]}
	if in.DeviceHash != "" {
		st.DeviceClaim = m.claims["d_"+in.DeviceHash]
	}
	if in.SubnetHash != "" {
		st.Subnet = m.claims["s_"+in.SubnetHash]
	}
	return st, nil
}

func (m *memRepo) claim(in voteInput, st voteState) {
	c := &claimDoc{NodeID: in.NodeID, UserID: in.UID, UserIDs: []string{in.UID}, CreatedAt: in.Now}
	if in.DeviceHash != "" && st.DeviceClaim == nil {
		m.claims["d_"+in.DeviceHash] = c
	}
	switch {
	case in.SubnetHash == "":
	case st.Subnet == nil:
		m.claims["s_"+in.SubnetHash] = &claimDoc{NodeID: in.NodeID, UserID: in.UID, UserIDs: []string{in.UID}, CreatedAt: in.Now}
	case !st.Subnet.holds(in.UID):
		next := *st.Subnet
		next.UserIDs = append(append([]string(nil), st.Subnet.UserIDs...), in.UID)
		m.claims["s_"+in.SubnetHash] = &next
	}
}

func (m *memRepo) vote(_ context.Context, in voteInput) (voteResult, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, err := m.voteState(in)
	if err != nil {
		return voteResult{}, err
	}
	res, changed, err := decideVote(in, st)
	if err == nil && changed {
		m.commit(res, in.UID, in.NodeID)
		if res.Mine.Weight > 0 {
			m.claim(in, st)
		}
	}
	return res, err
}

func (m *memRepo) report(_ context.Context, in voteInput) (voteResult, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, err := m.voteState(in)
	if err != nil {
		return voteResult{}, err
	}
	res, changed, err := decideReport(in, st)
	if err == nil && changed {
		m.commit(res, in.UID, in.NodeID)
		if res.Mine.ReportWeight > 0 {
			m.claim(in, st)
		}
	}
	return res, err
}

type fakeFlags map[string]bool

func (f fakeFlags) Enabled(_, name string) bool { return f[name] }

// hidden lists the posts a viewer may not see (uid|post).
type fakeAudience struct {
	repo   *memRepo
	hidden map[string]bool
}

func (a fakeAudience) GetForViewer(_ context.Context, viewer, postID string) (*posts.Post, error) {
	p, ok := a.repo.posts[postID]
	if !ok || a.hidden[viewer+"|"+postID] {
		return nil, posts.ErrNotFound
	}
	var quoted *posts.Embedded
	if q := a.repo.posts[p.quoteOf]; q != nil {
		quoted = &posts.Embedded{PostID: p.quoteOf, Text: q.text}
	}
	return &posts.Post{ID: postID, QuoteOfID: p.quoteOf, Embedded: quoted, Kind: p.kind, StoryID: p.storyID, Text: p.text, AuthorID: p.author, Author: posts.AuthorSnapshot{UserID: p.author, Handle: "h_" + p.author}}, nil
}

type fakeAccounts map[string]struct {
	created  time.Time
	verified bool
}

func (f fakeAccounts) Standing(_ context.Context, uid string) (time.Time, bool, error) {
	a, ok := f[uid]
	if !ok {
		return time.Time{}, false, errors.New("no such account")
	}
	return a.created, a.verified, nil
}

type seqIDs struct{ n int }

func (s *seqIDs) Generate() string {
	s.n++
	return fmt.Sprintf("%019d", 3000000000000000000+s.n)
}

const (
	postA  = "1000000000000000001"
	postB  = "1000000000000000002"
	repost = "1000000000000000003"
)

// tickingClock starts at t0 and moves 30 seconds per read, so the votes of one test are spread out like real ones (a
// fixed clock would put every vote in one velocity-breaker burst).
func tickingClock() func() time.Time { return steppingClock(30 * time.Second) }

// steppingClock is a clock that moves on by step with every look at it.
func steppingClock(step time.Duration) func() time.Time {
	var calls atomic.Int64
	return func() time.Time { return t0.Add(time.Duration(calls.Add(1)-1) * step) }
}

func newTestServer(t *testing.T) (*Server, *memRepo) {
	t.Helper()
	repo := newMemRepo()
	repo.posts[postA] = &memPost{kind: posts.KindPost}
	repo.posts[postB] = &memPost{kind: posts.KindPost}
	repo.posts[repost] = &memPost{kind: posts.KindRepost}
	old := t0.Add(-60 * 24 * time.Hour)
	accounts := fakeAccounts{"newbie": {created: t0.Add(-24 * time.Hour)}, "badge": {created: t0.Add(-time.Hour), verified: true}}
	for i := range 12 {
		accounts["u"+strconv.Itoa(i)] = struct {
			created  time.Time
			verified bool
		}{created: old}
	}
	s := &Server{repo: repo, audience: fakeAudience{repo: repo}, accounts: accounts, flags: fakeFlags{FlagName: true}, ids: &seqIDs{}, now: tickingClock(), readers: newReaders()}
	return s, repo
}

// postOfStory is a post linked to storyID in the in-memory repo ("" for none): the post every story RPC acts through.
func postOfStory(s *Server, storyID string) string {
	repo := s.repo.(*memRepo)
	repo.mu.Lock()
	defer repo.mu.Unlock()
	var out string
	for id, p := range repo.posts {
		if p.storyID == storyID && p.storyID != "" && p.kind != posts.KindRepost && (out == "" || id < out) {
			out = id
		}
	}
	return out
}

// postOfNode is a post linked to the node's story.
func postOfNode(s *Server, nodeID string) string {
	repo := s.repo.(*memRepo)
	repo.mu.Lock()
	n, ok := repo.byNode[nodeID]
	repo.mu.Unlock()
	if !ok {
		return postA
	}
	return postOfStory(s, n.StoryID)
}

func as(uid string) context.Context {
	return authn.WithClaims(context.Background(), authn.Claims{UID: uid, SignInProvider: authn.SignInProviderGoogle})
}

func key(i int) string { return fmt.Sprintf("key-%016d", i) }

func reason(err error) (connect.Code, string) {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		r := ae.Metadata["reason"]
		if r == "" {
			r = ae.Metadata["field"]
		}
		return ae.Code, r
	}
	return connect.CodeOf(err), ""
}

func addReq(post, title string, phase sv.StoryPhase, k int) *connect.Request[sv.AddStoryNodeRequest] {
	return connect.NewRequest(&sv.AddStoryNodeRequest{
		PostId: post, Title: title, Phase: phase, Summary: "The bridge closed for repairs on Monday.",
		SourceUrl: "https://news.example.com/bridge?utm_source=x", IdempotencyKey: key(k),
	})
}

func TestFlagOffRefusesEveryRPC(t *testing.T) {
	s, _ := newTestServer(t)
	s.flags = fakeFlags{}
	_, err := s.GetStory(as("u1"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, postA), StoryId: postA}))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED || ae.Metadata["feature"] != FlagName {
		t.Fatalf("GetStory with the flag off: %v", err)
	}
	if _, err = s.AddStoryNode(as("u1"), addReq(postA, "t", sv.StoryPhase_STORY_PHASE_BEFORE, 1)); !errors.As(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
		t.Fatalf("AddStoryNode with the flag off: %v", err)
	}
}

func TestAddStoryNodeRules(t *testing.T) {
	s, repo := newTestServer(t)
	ctx := as("u1")
	// Troll gate: a day-old account is refused, a verified one is not.
	if _, err := s.AddStoryNode(as("newbie"), addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 1)); !hasReason(err, reasonAccountTooNew) {
		t.Fatalf("new account: %v", err)
	}
	// A new story needs a title.
	if _, err := s.AddStoryNode(ctx, addReq(postA, "", sv.StoryPhase_STORY_PHASE_BEFORE, 2)); !hasReason(err, "title") {
		t.Fatalf("no title: %v", err)
	}
	// Unsafe link refused before any read.
	bad := addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 3)
	bad.Msg.SourceUrl = "javascript:alert(1)"
	if _, err := s.AddStoryNode(ctx, bad); !hasReason(err, "source_url") {
		t.Fatalf("javascript url: %v", err)
	}
	// A repost is refused.
	if _, err := s.AddStoryNode(ctx, addReq(repost, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 4)); !hasReason(err, reasonPostKind) {
		t.Fatalf("repost: %v", err)
	}
	// The first node creates the story and links the post.
	res, err := s.AddStoryNode(ctx, addReq(postA, "Bridge closure", sv.StoryPhase_STORY_PHASE_BEFORE, 5))
	if err != nil {
		t.Fatal(err)
	}
	storyID := res.Msg.GetStory().GetStoryId()
	if repo.posts[postA].storyID != storyID || res.Msg.GetNode().GetStatus() != sv.StoryNodeStatus_STORY_NODE_STATUS_PENDING {
		t.Fatalf("link %q, node %v", repo.posts[postA].storyID, res.Msg.GetNode())
	}
	if res.Msg.GetStory().GetPublishedNodeCount() != 0 || res.Msg.GetNode().GetSourceUrl() != "https://news.example.com/bridge?utm_source=x" {
		t.Fatalf("story %v node %v", res.Msg.GetStory(), res.Msg.GetNode())
	}
	// A replay with the same key answers the same node; a different body is refused.
	again, err := s.AddStoryNode(ctx, addReq(postA, "Bridge closure", sv.StoryPhase_STORY_PHASE_BEFORE, 5))
	if err != nil || again.Msg.GetNode().GetNodeId() != res.Msg.GetNode().GetNodeId() {
		t.Fatalf("replay: %v %v", again, err)
	}
	if _, err = s.AddStoryNode(ctx, addReq(postA, "Other", sv.StoryPhase_STORY_PHASE_BEFORE, 5)); err == nil {
		t.Fatal("reused key with another body accepted")
	}
	// One node per account per phase.
	if _, err = s.AddStoryNode(ctx, addReq(postA, "", sv.StoryPhase_STORY_PHASE_BEFORE, 6)); !hasReason(err, reasonAlreadyAdded) {
		t.Fatalf("second BEFORE: %v", err)
	}
	if _, err = s.AddStoryNode(ctx, addReq(postA, "", sv.StoryPhase_STORY_PHASE_AFTER, 7)); err != nil {
		t.Fatalf("AFTER: %v", err)
	}
	// Only the post's own author links it to an existing story.
	join := addReq(postB, "", sv.StoryPhase_STORY_PHASE_BEFORE, 8)
	join.Msg.StoryId = storyID
	if _, err = s.AddStoryNode(as("u3"), join); !hasReason(err, reasonLinkNotAllowed) || repo.posts[postB].storyID != "" {
		t.Fatalf("a stranger linked someone else's post: %v", err)
	}
	// Never into a scam warning, even for the author.
	repo.posts[postB].author = "u2"
	repo.stories[storyID].Status = storyScam
	if _, err = s.AddStoryNode(as("u2"), join); !hasReason(err, reasonLinkNotAllowed) {
		t.Fatalf("linked into a scam warning: %v", err)
	}
	// Full Story audit P1-2: a post already in a scam warning takes no community context either.
	if _, err = s.AddStoryNode(as("u5"), addReq(postA, "", sv.StoryPhase_STORY_PHASE_BEFORE, 40)); !hasReason(err, reasonStoryLocked) {
		t.Fatalf("context added to a scam warning: %v", err)
	}
	repo.stories[storyID].Status = storyDeveloping
	// The author's other post of the same incident joins the story; a third story id is a mismatch.
	join.Msg.IdempotencyKey = key(18)
	if _, err = s.AddStoryNode(as("u2"), join); err != nil || repo.posts[postB].storyID != storyID {
		t.Fatalf("join: %v link %q", err, repo.posts[postB].storyID)
	}
	mismatch := addReq(postB, "", sv.StoryPhase_STORY_PHASE_AFTER, 9)
	mismatch.Msg.StoryId = "2999999999999999999"
	if _, err = s.AddStoryNode(as("u2"), mismatch); !hasReason(err, reasonStoryMismatch) {
		t.Fatalf("mismatch: %v", err)
	}
}

func hasReason(err error, want string) bool {
	_, r := reason(err)
	return err != nil && r == want
}

// TestFullFlow walks the whole review: add, vote to publication, the reader's view, then reports to a freeze.
func TestFullFlow(t *testing.T) {
	s, _ := newTestServer(t)
	res, err := s.AddStoryNode(as("u0"), addReq(postA, "Bridge closure", sv.StoryPhase_STORY_PHASE_AFTER, 1))
	if err != nil {
		t.Fatal(err)
	}
	nodeID, storyID := res.Msg.GetNode().GetNodeId(), res.Msg.GetStory().GetStoryId()
	voteAs := func(uid string, v sv.StoryVote, k int) (*sv.VoteStoryNodeResponse, error) {
		r, err := s.VoteStoryNode(as(uid), connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: v, IdempotencyKey: key(k)}))
		if err != nil {
			return nil, err
		}
		return r.Msg, nil
	}
	if _, err = voteAs("u0", sv.StoryVote_STORY_VOTE_HELPFUL, 100); !hasReason(err, reasonOwnNode) {
		t.Fatalf("own vote: %v", err)
	}
	// The pending tab shows the node with the viewer's own vote.
	if _, err = voteAs("u1", sv.StoryVote_STORY_VOTE_UNHELPFUL, 101); err != nil {
		t.Fatal(err)
	}
	got, err := s.GetStory(as("u1"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
	if err != nil || len(got.Msg.GetPending()) != 1 || got.Msg.GetPending()[0].GetViewerVote() != sv.StoryVote_STORY_VOTE_UNHELPFUL || len(got.Msg.GetPublished()) != 0 {
		t.Fatalf("pending view: %v %v", got, err)
	}
	// u1 changes their mind (an upsert), four more helpful votes promote it: 5/5.
	var last *sv.VoteStoryNodeResponse
	for i, uid := range []string{"u1", "u2", "u3", "u4", "u5"} {
		if last, err = voteAs(uid, sv.StoryVote_STORY_VOTE_HELPFUL, 200+i); err != nil {
			t.Fatal(err)
		}
	}
	if last.GetNode().GetStatus() != sv.StoryNodeStatus_STORY_NODE_STATUS_PUBLISHED || last.GetNode().GetUnhelpfulCount() != 0 {
		t.Fatalf("after 5 helpful: %v", last.GetNode())
	}
	if st := last.GetStory(); st.GetPublishedNodeCount() != 1 || st.GetStatus() != sv.StoryStatus_STORY_STATUS_VERIFIED {
		t.Fatalf("story after promotion: %v", st)
	}
	got, _ = s.GetStory(as("u9"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
	if len(got.Msg.GetPublished()) != 1 || got.Msg.GetPublished()[0].GetAuthoredByViewer() {
		t.Fatalf("published view: %v", got.Msg)
	}
	// Feeds see the summary through the posts seam.
	sum, err := summaries{repo: s.repo}.Summaries(context.Background(), []string{storyID})
	if err != nil || sum[storyID].PublishedNodeCount != 1 || sum[storyID].Status != sv.StoryStatus_STORY_STATUS_VERIFIED {
		t.Fatalf("summaries: %v %v", sum, err)
	}
	// Three reports (a repeat counts once) freeze it.
	// Reports from here on come with a device and a network each (a freeze needs two distinct networks).
	s.hasher = NewVoteHasher([]byte("test-secret"), 1)
	report := func(uid string, k int) {
		req := connect.NewRequest(&sv.ReportStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, IdempotencyKey: key(k), DeviceToken: "dev-" + uid})
		req.Header().Set("X-Forwarded-For", "198.51."+strconv.Itoa(len(uid)+k%7)+".9")
		if _, err := s.ReportStoryNode(as(uid), req); err != nil {
			t.Fatal(err)
		}
	}
	report("u6", 300)
	report("u6", 301)
	report("u7", 302)
	got, _ = s.GetStory(as("u9"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
	if len(got.Msg.GetPublished()) != 1 {
		t.Fatalf("froze after two distinct reports: %v", got.Msg)
	}
	report("u8", 303)
	got, _ = s.GetStory(as("u6"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
	if len(got.Msg.GetPublished()) != 0 || len(got.Msg.GetPending()) != 1 || !got.Msg.GetPending()[0].GetReportedByViewer() {
		t.Fatalf("after freeze: %v", got.Msg)
	}
	if st := got.Msg.GetStory().GetSummary(); st.GetStatus() != sv.StoryStatus_STORY_STATUS_DISPUTED || st.GetPublishedNodeCount() != 0 {
		t.Fatalf("story after freeze: %v", st)
	}
}

func TestDismissedNodeIsClosedAndHidden(t *testing.T) {
	s, _ := newTestServer(t)
	res, err := s.AddStoryNode(as("u0"), addReq(postA, "Harmless clip", sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	nodeID := res.Msg.GetNode().GetNodeId()
	for i, uid := range []string{"u1", "u2", "u3"} {
		if _, err = s.VoteStoryNode(as(uid), connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: sv.StoryVote_STORY_VOTE_NO_CONTEXT_NEEDED, IdempotencyKey: key(i + 10)})); err != nil {
			t.Fatal(err)
		}
	}
	if _, err = s.VoteStoryNode(as("u4"), connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: sv.StoryVote_STORY_VOTE_HELPFUL, IdempotencyKey: key(20)})); !hasReason(err, reasonNodeClosed) {
		t.Fatalf("vote on rejected: %v", err)
	}
	got, err := s.GetStory(as("u4"), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, res.Msg.GetStory().GetStoryId()), StoryId: res.Msg.GetStory().GetStoryId()}))
	if err != nil || len(got.Msg.GetPending())+len(got.Msg.GetPublished()) != 0 {
		t.Fatalf("rejected node returned: %v %v", got, err)
	}
}

// TestConcurrentVotesPromoteOnce: many voters at once still promote the node exactly once (the transaction).
func TestConcurrentVotesPromoteOnce(t *testing.T) {
	s, repo := newTestServer(t)
	res, err := s.AddStoryNode(as("u0"), addReq(postA, "Bridge", sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	nodeID := res.Msg.GetNode().GetNodeId()
	// Whatever order they commit in, no two votes are a burst: the velocity breaker would hold the note.
	s.now = steppingClock(VelocityWindow)
	var wg sync.WaitGroup
	for i := 1; i < 12; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, _ = s.VoteStoryNode(as("u"+strconv.Itoa(i)), connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postOfNode(s, nodeID), NodeId: nodeID, Vote: sv.StoryVote_STORY_VOTE_HELPFUL, IdempotencyKey: key(i + 50)}))
		}(i)
	}
	wg.Wait()
	st := repo.stories[res.Msg.GetStory().GetStoryId()]
	if st.PublishedNodeCount != 1 || repo.byNode[nodeID].Helpful != 11 {
		t.Fatalf("published %d helpful %d, want 1 and 11", st.PublishedNodeCount, repo.byNode[nodeID].Helpful)
	}
}

func TestOrderNodes(t *testing.T) {
	mk := func(id, status, phase string, helpful int64, at int) *nodeDoc {
		return &nodeDoc{ID: id, Status: status, Phase: phase, Helpful: helpful, CreatedAt: t0.Add(time.Duration(at) * time.Minute)}
	}
	out := orderNodes([]*nodeDoc{
		mk("p-new", nodePending, phaseBefore, 0, 9), mk("after", nodePublished, phaseAfter, 50, 1),
		mk("before-low", nodePublished, phaseBefore, 5, 1), mk("p-old", nodePending, phaseAfter, 0, 2),
		mk("before-high", nodePublished, phaseBefore, 20, 3),
	})
	want := []string{"before-high", "before-low", "after", "p-new", "p-old"}
	for i, n := range out {
		if n.ID != want[i] {
			t.Fatalf("order = %v, want %v", nodeIDsOf(out), want)
		}
	}
}

func nodeIDsOf(ns []*nodeDoc) []string {
	out := make([]string, len(ns))
	for i, n := range ns {
		out[i] = n.ID
	}
	return out
}

// Full Story audit P2-1: notes still in review are shown only to accounts that can rate them, their author and anyone
// who already acted on them; every other reader sees the published timeline only.
func TestPendingNotesOnlyForRaters(t *testing.T) {
	s, _ := newTestServer(t)
	res, err := s.AddStoryNode(as("u0"), addReq(postA, "Bridge closure", sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	storyID := res.Msg.GetStory().GetStoryId()
	read := func(uid string) int {
		got, err := s.GetStory(as(uid), connect.NewRequest(&sv.GetStoryRequest{PostId: postOfStory(s, storyID), StoryId: storyID}))
		if err != nil {
			t.Fatal(err)
		}
		return len(got.Msg.GetPending())
	}
	if read("u1") != 1 || read("u0") != 1 {
		t.Fatal("a rater or the author does not see the pending note")
	}
	if read("newbie") != 0 {
		t.Fatal("an account that cannot rate sees an unreviewed note")
	}
}
