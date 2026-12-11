//go:build integration

package stories

import (
	"context"
	"fmt"
	"math/rand"
	"os"
	"strconv"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// itLinks is the posts link seam over the real posts repo (no API cache to evict here).
type itLinks struct{ *posts.FirestoreRepo }

func (itLinks) ForgetPosts(...string) {}

type itEnv struct {
	client *firestore.Client
	repo   *firestoreRepo
	op     *Operator
	now    time.Time
	n      int
}

func newITEnv(t *testing.T) *itEnv {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int63()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	now := time.Date(2026, 12, 11, 9, 0, 0, 0, time.UTC)
	links := itLinks{posts.NewFirestoreRepo(client)}
	op := NewOperator(client).WithLinks(links)
	op.now = func() time.Time { return now }
	return &itEnv{client: client, repo: newFirestoreRepo(client, links), op: op, now: now}
}

func (e *itEnv) id() string {
	e.n++
	return fmt.Sprintf("%019d", 4000000000000000000+e.n)
}

// seedPost writes a minimal posts/{id} doc (the fields the link seam reads).
func (e *itEnv) seedPost(t *testing.T, author string) string {
	t.Helper()
	id := e.id()
	if _, err := e.client.Collection("posts").Doc(id).Set(context.Background(), map[string]any{"kind": string(posts.KindPost), "authorId": author}); err != nil {
		t.Fatal(err)
	}
	return id
}

func (e *itEnv) add(t *testing.T, uid, postID, storyID, phase string) addResult {
	t.Helper()
	in := addInput{
		UID: uid, PostID: postID, PostAuthorID: "author", StoryID: storyID, Title: "Bridge closure", Type: typeEvent,
		Phase: phase, Summary: "The bridge closed on Monday.", SourceURL: "https://news.example.com/bridge",
		NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "it-" + e.id(), RequestHash: "h", Now: e.now,
	}
	res, err := e.repo.add(context.Background(), in)
	if err != nil {
		t.Fatalf("add: %v", err)
	}
	return res
}

func (e *itEnv) vote(t *testing.T, uid, nodeID, v, device, subnet string) voteResult {
	t.Helper()
	res, err := e.repo.vote(context.Background(), voteInput{UID: uid, NodeID: nodeID, Vote: v, Eligible: true, DeviceHash: device, SubnetHash: subnet, Now: e.now})
	if err != nil {
		t.Fatalf("vote %s: %v", uid, err)
	}
	return res
}

func (e *itEnv) story(t *testing.T, id string) *storyDoc {
	t.Helper()
	s, err := e.repo.story(context.Background(), id)
	if err != nil {
		t.Fatal(err)
	}
	return s
}

// The whole review cycle against Firestore: add and link, replay, promotion by earned votes, the network cap and its
// claim TTL, a freeze that keeps the story DISPUTED, an operator rejection that settles it and counts each helpful vote
// against its account once (a re-run counts nothing again), the queue and counts, unlink and the title lever.
func TestFirestoreReviewCycle(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	postID := e.seedPost(t, "author")
	created := e.add(t, "writer", postID, "", phaseAfter)
	storyID, nodeID := created.Story.ID, created.Node.ID

	snap, err := e.client.Collection("posts").Doc(postID).Get(ctx)
	if err != nil || snap.Data()["storyId"] != storyID {
		t.Fatalf("post not linked: %v %v", snap.Data(), err)
	}
	if res, ok, err := e.repo.replayed(ctx, addInput{IdemKey: "missing"}); ok || err != nil || res.Node != nil {
		t.Fatalf("replayed without a record: %v %v", ok, err)
	}

	// Five earned helpful votes from five devices and networks promote the node; the story is VERIFIED (an AFTER node).
	for i := range PromoteMinHelpful {
		e.vote(t, "v"+strconv.Itoa(i), nodeID, voteHelpful, "d"+strconv.Itoa(i), "s"+strconv.Itoa(i))
	}
	if s := e.story(t, storyID); s.PublishedNodeCount != 1 || s.Status != storyVerified {
		t.Fatalf("after promotion: %+v", s)
	}

	// A second node: at most MaxCountedPerSubnet accounts of one network count, and the claim expires.
	other := e.add(t, "writer2", postID, "", phaseBefore).Node.ID
	for i := range MaxCountedPerSubnet + 1 {
		e.vote(t, "w"+strconv.Itoa(i), other, voteUnhelpful, "dw"+strconv.Itoa(i), "office")
	}
	n, err := e.repo.node(ctx, other)
	if err != nil || n.Unhelpful != MaxCountedPerSubnet {
		t.Fatalf("network cap: %d %v", n.Unhelpful, err)
	}
	var claim claimDoc
	cs, err := e.client.Collection(claimsCollection).Doc("s_office").Get(ctx)
	if err != nil || cs.DataTo(&claim) != nil || len(claim.UserIDs) != MaxCountedPerSubnet || !claim.ExpireAt.Equal(e.now.Add(ClaimTTL)) {
		t.Fatalf("network claim: %+v %v", claim, err)
	}

	// Three earned reports freeze the published node: the story is DISPUTED with one frozen node.
	for i := range FreezeMinReports {
		if _, err = e.repo.report(ctx, voteInput{UID: "r" + strconv.Itoa(i), NodeID: nodeID, Eligible: true, DeviceHash: "dr" + strconv.Itoa(i), SubnetHash: "sr" + strconv.Itoa(i), Now: e.now}); err != nil {
			t.Fatal(err)
		}
	}
	if s := e.story(t, storyID); s.Status != storyDisputed || s.FrozenCount != 1 || s.PublishedNodeCount != 0 {
		t.Fatalf("after freeze: %+v", s)
	}
	q, err := e.op.Queue(ctx, 10)
	if err != nil || len(q) == 0 || q[0].NodeID != nodeID || q[0].Why() != "frozen" {
		t.Fatalf("queue: %+v %v", q, err)
	}

	// The operator rejects it: the dispute is settled and every helpful voter is counted once, also on a re-run.
	for range 2 {
		if _, err = e.op.ReviewNode(ctx, nodeID, ReviewReject); err != nil {
			t.Fatal(err)
		}
	}
	if s := e.story(t, storyID); s.FrozenCount != 0 || s.Status != storyDeveloping {
		t.Fatalf("after rejection: %+v", s)
	}
	for i := range PromoteMinHelpful {
		var v voterDoc
		vs, err := e.client.Collection(votersCollection).Doc("v" + strconv.Itoa(i)).Get(ctx)
		if err != nil || vs.DataTo(&v) != nil || v.RejectedUpvotes != 1 {
			t.Fatalf("voter v%d: %+v %v", i, v, err)
		}
	}
	c, err := e.op.Counts(ctx)
	if err != nil || c.Stories != 1 || c.Nodes != 2 || c.Rejected != 1 {
		t.Fatalf("counts: %+v %v", c, err)
	}

	// Title and unlink levers.
	if err = e.op.SetTitle(ctx, storyID, "Bridge reopened"); err != nil || e.story(t, storyID).Title != "Bridge reopened" {
		t.Fatalf("title: %v", err)
	}
	if err = e.op.SetTitle(ctx, e.id(), "Nope"); err != ErrStoryNotFound {
		t.Fatalf("title of a missing story: %v", err)
	}
	was, err := e.op.Unlink(ctx, postID)
	if err != nil || was != storyID {
		t.Fatalf("unlink: %q %v", was, err)
	}
	if snap, _ = e.client.Collection("posts").Doc(postID).Get(ctx); snap.Data()["storyId"] != "" {
		t.Fatalf("post still linked: %v", snap.Data())
	}
	if was, err = e.op.Unlink(ctx, postID); err != nil || was != "" {
		t.Fatalf("second unlink: %q %v", was, err)
	}
}

// Linking needs the post's author and never targets a scam warning; erasure removes the account's network claims.
func TestFirestoreLinkRuleAndClaimErasure(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	first := e.seedPost(t, "author")
	storyID := e.add(t, "writer", first, "", phaseBefore).Story.ID
	second := e.seedPost(t, "author")
	in := addInput{
		UID: "stranger", PostID: second, PostAuthorID: "author", StoryID: storyID, Phase: phaseBefore, Type: typeEvent,
		Summary: "s", SourceURL: "https://news.example.com/x", NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "it-x", RequestHash: "h", Now: e.now,
	}
	if _, err := e.repo.add(ctx, in); !hasReason(err, reasonLinkNotAllowed) {
		t.Fatalf("stranger link: %v", err)
	}
	in.UID, in.PostAuthorID, in.IdemKey = "author", "author", "it-y"
	if _, err := e.repo.add(ctx, in); err != nil {
		t.Fatalf("author link: %v", err)
	}

	nodeID := e.add(t, "writer2", first, "", phaseAfter).Node.ID
	e.vote(t, "eraseme", nodeID, voteHelpful, "dev-e", "net-e")
	e.vote(t, "keeper", nodeID, voteHelpful, "dev-k", "net-e")
	l := NewLifecycle(e.client)
	l.now = func() time.Time { return e.now }
	for range 10 {
		_, done, err := l.Run(ctx, "eraseme", nil)
		if err != nil {
			t.Fatal(err)
		}
		if done {
			break
		}
	}
	left, err := e.client.Collection(claimsCollection).Where("userIds", "array-contains", "eraseme").Documents(ctx).GetAll()
	if err != nil || len(left) != 0 {
		t.Fatalf("claims left after erasure: %d %v", len(left), err)
	}
	if n, _ := e.repo.node(ctx, nodeID); n.Helpful != 1 {
		t.Fatalf("erased vote still counted: %d", n.Helpful)
	}
}
