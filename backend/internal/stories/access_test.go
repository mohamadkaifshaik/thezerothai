package stories

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// Every story RPC acts through a post the caller can see that belongs to the story: a story id alone, a post of
// another story, or a post the caller may not see all answer the one NOT_FOUND.
func TestStoryReadsGoThroughAVisiblePost(t *testing.T) {
	s, repo := newTestServer(t)
	res, err := s.AddStoryNode(as("u1"), addReq(postA, "Bridge", commonv1.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	storyID, nodeID := res.Msg.GetStory().GetStoryId(), res.Msg.GetNode().GetNodeId()
	notFound := func(name string, err error) {
		t.Helper()
		if codeOf(err) != connect.CodeNotFound {
			t.Errorf("%s: got %v, want NOT_FOUND", name, err)
		}
	}
	if _, err = s.GetStory(as("u2"), connect.NewRequest(&commonv1.GetStoryRequest{PostId: postA, StoryId: storyID})); err != nil {
		t.Fatalf("through its post: %v", err)
	}
	_, err = s.GetStory(as("u2"), connect.NewRequest(&commonv1.GetStoryRequest{PostId: postB, StoryId: storyID}))
	notFound("a post of no story", err)
	_, err = s.GetStory(as("u2"), connect.NewRequest(&commonv1.GetStoryRequest{PostId: "1999999999999999999", StoryId: storyID}))
	notFound("a post the caller cannot see", err)
	if _, err = s.GetStory(as("u2"), connect.NewRequest(&commonv1.GetStoryRequest{StoryId: storyID})); !hasReason(err, "post_id") {
		t.Errorf("no post_id: %v", err)
	}
	_, err = s.VoteStoryNode(as("u2"), connect.NewRequest(&commonv1.VoteStoryNodeRequest{PostId: postB, NodeId: nodeID, Vote: commonv1.StoryVote_STORY_VOTE_HELPFUL, IdempotencyKey: key(2)}))
	notFound("a vote through another post", err)
	_, err = s.ReportStoryNode(as("u2"), connect.NewRequest(&commonv1.ReportStoryNodeRequest{PostId: postB, NodeId: nodeID, IdempotencyKey: key(3)}))
	notFound("a report through another post", err)
	if repo.byNode[nodeID].Helpful != 0 || repo.byNode[nodeID].Reports != 0 {
		t.Fatal("a refused vote or report was counted")
	}
}

type fakeScamLinks map[string]string

func (f fakeScamLinks) MatchScam(_ context.Context, keys []string) (string, error) {
	if _, broken := f["broken"]; broken {
		return "", errors.New("firestore down")
	}
	for _, k := range keys {
		if id := f[k]; id != "" {
			return id, nil
		}
	}
	return "", nil
}

func TestScamListedSourceIsRefused(t *testing.T) {
	s, _ := newTestServer(t)
	s.scam = fakeScamLinks{"host:scam.example": "2000000000000000001"}
	if _, err := addSource(s, "u1", "https://win.scam.example/prize", 1); !hasReason(err, reasonScamSource) {
		t.Fatalf("scam source: %v", err)
	}
	if _, err := addSource(s, "u1", "https://news.example.com/real", 2); err != nil {
		t.Fatalf("clean source: %v", err)
	}
	s.scam = fakeScamLinks{"broken": ""}
	if _, err := addSource(s, "u2", "https://news.example.com/other", 3); codeOf(err) != connect.CodeUnavailable {
		t.Fatalf("a failed scam lookup must fail closed: %v", err)
	}
}

// A retry is answered from its record before the source is checked again: a source that turned unreachable (or a
// scam lookup that started failing) after the node was created never turns the retry into an error.
func TestReplayAnswersBeforeNetworkChecks(t *testing.T) {
	s, _ := newTestServer(t)
	first, err := s.AddStoryNode(as("u1"), addReq(postA, "Bridge", commonv1.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil {
		t.Fatal(err)
	}
	s.scam = fakeScamLinks{"broken": ""}
	s.accounts = fakeAccounts{} // the troll gate would now refuse u1
	again, err := s.AddStoryNode(as("u1"), addReq(postA, "Bridge", commonv1.StoryPhase_STORY_PHASE_BEFORE, 1))
	if err != nil || again.Msg.GetNode().GetNodeId() != first.Msg.GetNode().GetNodeId() {
		t.Fatalf("replay: %v %v", again, err)
	}
}

func TestAddingContextNeedsAVerifiedIdentity(t *testing.T) {
	s, _ := newTestServer(t)
	s.identityGate = true
	unverified := authn.WithClaims(context.Background(), authn.Claims{UID: "u1", SignInProvider: authn.SignInProviderPassword})
	_, err := s.AddStoryNode(unverified, addReq(postA, "Bridge", commonv1.StoryPhase_STORY_PHASE_BEFORE, 1))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition {
		t.Fatalf("unverified email: %v", err)
	}
	if _, err = s.AddStoryNode(as("u1"), addReq(postA, "Bridge", commonv1.StoryPhase_STORY_PHASE_BEFORE, 2)); err != nil {
		t.Fatalf("google sign-in: %v", err)
	}
}

// One account switching its vote back and forth enters the velocity window once: it cannot trip the breaker alone.
func TestVoteFlippingDoesNotTripTheBreaker(t *testing.T) {
	s, repo, nodeID := brigadeServer(t)
	for i := range VelocityMaxHelpful + 2 {
		v := commonv1.StoryVote_STORY_VOTE_HELPFUL
		if i%2 == 1 {
			v = commonv1.StoryVote_STORY_VOTE_UNHELPFUL
		}
		if _, err := voteFrom(s, as("u2"), nodeID, v, 40+i, "install-flip", "203.0.113.50"); err != nil {
			t.Fatal(err)
		}
	}
	if n := repo.byNode[nodeID]; n.Status != nodePending || len(n.RecentHelpfulAt) != 1 {
		t.Fatalf("flipping: status %q window %d", n.Status, len(n.RecentHelpfulAt))
	}
}

var _ posts.ScamLinks = fakeScamLinks(nil)

func codeOf(err error) connect.Code {
	c, _ := reason(err)
	return c
}
