//go:build integration

package stories

import (
	"context"
	"fmt"
	"math/rand"
	"os"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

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
	// Votes a minute apart, like real ones (all at one instant they would be one velocity-breaker burst).
	e.now = e.now.Add(time.Minute)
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

	// PromoteMinHelpful earned helpful votes from as many devices and networks promote the node; the story is VERIFIED (an AFTER node).
	for i := range PromoteMinHelpful {
		e.vote(t, "v"+strconv.Itoa(i), nodeID, voteHelpful, "d"+strconv.Itoa(i), "s"+strconv.Itoa(i))
	}
	if s := e.story(t, storyID); s.PublishedNodeCount != 1 || s.Status != storyVerified {
		t.Fatalf("after promotion: %+v", s)
	}

	// A second node: at most MaxCountedPerSubnet accounts of one network count, and the claim expires.
	other := e.add(t, "writer2", postID, "", phaseBefore).Node.ID
	var lastCounted time.Time
	for i := range MaxCountedPerSubnet + 1 {
		e.vote(t, "w"+strconv.Itoa(i), other, voteHelpful, "dw"+strconv.Itoa(i), "office")
		if i < MaxCountedPerSubnet {
			lastCounted = e.now
		}
	}
	n, err := e.repo.node(ctx, other)
	if err != nil || n.Helpful != MaxCountedPerSubnet {
		t.Fatalf("network cap: %d %v", n.Helpful, err)
	}
	var claim claimDoc
	cs, err := e.client.Collection(claimsCollection).Doc("s_office").Get(ctx)
	if err != nil || cs.DataTo(&claim) != nil || len(claim.UserIDs) != MaxCountedPerSubnet || !claim.ExpireAt.Equal(lastCounted.Add(ClaimTTL)) {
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

// Concurrent counted votes at the promotion threshold promote the node exactly once: the vote transaction reads the
// node and its story, so Firestore serializes the commits and retries the losers on the fresh state.
func TestFirestoreConcurrentVotesPromoteOnce(t *testing.T) {
	e := newITEnv(t)
	postID := e.seedPost(t, "author")
	created := e.add(t, "writer", postID, "", phaseAfter)
	storyID, nodeID := created.Story.ID, created.Node.ID
	const voters = 12
	var wg sync.WaitGroup
	errs := make(chan error, voters)
	for i := range voters {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			// Ten minutes apart: no velocity burst, whatever order the commits land in.
			at := e.now.Add(time.Duration(i+1) * 10 * time.Minute)
			in := voteInput{
				UID: "cv" + strconv.Itoa(i), NodeID: nodeID, Vote: voteHelpful, Eligible: true,
				DeviceHash: "cd" + strconv.Itoa(i), SubnetHash: "cs" + strconv.Itoa(i), Now: at,
			}
			// The emulator answers heavy lock contention with ABORTED (lock timeout) once the client's own retries
			// are spent; the app retries a vote the same way (an upsert on a natural key, so a retry is safe).
			var err error
			for range 5 {
				if _, err = e.repo.vote(context.Background(), in); status.Code(err) != codes.Aborted {
					break
				}
			}
			errs <- err
		}(i)
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Fatalf("vote: %v", err)
		}
	}
	n, err := e.repo.node(context.Background(), nodeID)
	if err != nil {
		t.Fatal(err)
	}
	s := e.story(t, storyID)
	if n.Helpful != voters || n.Status != nodePublished || s.PublishedNodeCount != 1 || s.PublishedAfterCount != 1 {
		t.Fatalf("helpful %d status %q published %d/%d, want %d, published, 1/1", n.Helpful, n.Status, s.PublishedNodeCount, s.PublishedAfterCount, voters)
	}
}

// Concurrent AddStoryNode calls by one author for one phase of one story add exactly one note: the rule is enforced in
// the add transaction (the author's notes are queried and the story doc is written by every add), not only in code.
func TestFirestoreConcurrentAddsOnePerPhase(t *testing.T) {
	e := newITEnv(t)
	postID := e.seedPost(t, "author")
	storyID := e.add(t, "writer", postID, "", phaseBefore).Story.ID
	const tries = 8
	ids := make([]string, 0, tries*2)
	for range tries * 2 {
		ids = append(ids, e.id())
	}
	var wg sync.WaitGroup
	var ok atomic.Int32
	for i := range tries {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, err := e.repo.add(context.Background(), addInput{
				UID: "racer", PostID: postID, PostAuthorID: "author", StoryID: storyID, Type: typeEvent,
				Phase: phaseAfter, Summary: "Reopened on Friday.", SourceURL: "https://news.example.com/reopened",
				NewStoryID: ids[2*i], NewNodeID: ids[2*i+1], IdemKey: "race-" + strconv.Itoa(i), RequestHash: "h" + strconv.Itoa(i), Now: e.now,
			})
			if err == nil {
				ok.Add(1)
			}
		}(i)
	}
	wg.Wait()
	docs, err := e.client.Collection(nodesCollection).Where("storyId", "==", storyID).Where("authorId", "==", "racer").Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	if ok.Load() != 1 || len(docs) != 1 {
		t.Fatalf("%d adds succeeded and %d notes exist, want 1 and 1", ok.Load(), len(docs))
	}
	if s := e.story(t, storyID); s.NodeCount != 2 {
		t.Fatalf("node count %d, want 2", s.NodeCount)
	}
}

// A scam flag links the posts that already carry the flagged link (stored linkKeys); a post in another story and a
// repost are left alone, and a re-run links nothing twice.
func TestFirestoreBackfillScam(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	seed := func(kind posts.Kind, keys []string, storyID string) string {
		id := e.id()
		doc := map[string]any{"kind": string(kind), "authorId": "a", "linkKeys": keys}
		if storyID != "" {
			doc["storyId"] = storyID
		}
		if _, err := e.client.Collection("posts").Doc(id).Set(ctx, doc); err != nil {
			t.Fatal(err)
		}
		return id
	}
	keys := posts.PostLinkKeys("Free phone https://promo.scam.example/win?utm_source=dm")
	free := seed(posts.KindPost, keys, "")
	taken := seed(posts.KindPost, keys, "1999999999999999999")
	seed(posts.KindRepost, keys, "")
	clean := seed(posts.KindPost, posts.PostLinkKeys("https://park.example/photos"), "")
	// A quote of the scam post made before the flag: its embed carries no story until the backfill marks it.
	quote := e.id()
	if _, err := e.client.Collection("posts").Doc(quote).Set(ctx, map[string]any{
		"kind": string(posts.KindQuote), "authorId": "q", "quoteOfId": free, "embedded": map[string]any{"postId": free},
	}); err != nil {
		t.Fatal(err)
	}

	storyID := e.id()
	if bad, err := e.op.MarkScam(ctx, storyID, "Fake phone giveaway", []string{"scam.example"}); err != nil || len(bad) > 0 {
		t.Fatalf("mark scam: %v %v", bad, err)
	}
	// Full Story audit P1-3: a post already in a (non-scam) story is moved into the warning, keeping the old story id;
	// the repost row is skipped; the quote's embed is marked.
	res, err := e.op.BackfillScam(ctx, storyID)
	if err != nil || res.Linked != 1 || res.Relinked != 1 || res.Skipped != 1 || res.Copies != 1 {
		t.Fatalf("backfill: %+v err %v, want 1 linked, 1 relinked, 1 skipped, 1 copy", res, err)
	}
	doc := func(id string) map[string]any {
		snap, err := e.client.Collection("posts").Doc(id).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return snap.Data()
	}
	read := func(id string) any { return doc(id)["storyId"] }
	if read(free) != storyID || read(taken) != storyID || read(clean) != nil {
		t.Fatalf("links: free %v taken %v clean %v", read(free), read(taken), read(clean))
	}
	if doc(taken)["storyIdBeforeScam"] != "1999999999999999999" {
		t.Fatalf("the replaced story id was not kept: %v", doc(taken))
	}
	if emb, _ := doc(quote)["embedded"].(map[string]any); emb["storyId"] != storyID {
		t.Fatalf("quote embed: %v", doc(quote)["embedded"])
	}
	if res, err = e.op.BackfillScam(ctx, storyID); err != nil || res.Linked != 0 || res.Relinked != 0 {
		t.Fatalf("re-run: %+v err %v", res, err)
	}
}

// Full Story audit P2-6: a note that cited a link before an operator flagged it as a scam is rejected with the flag
// (and leaves its story's published counts); a re-run rejects nothing again.
func TestFirestoreRejectScamSources(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	postID := e.seedPost(t, "author")
	created := e.add(t, "writer", postID, "", phaseAfter)
	nodeID, storyID := created.Node.ID, created.Story.ID
	// The note was published before the flag, citing what is now a scam page.
	if _, err := e.client.Collection("storyNodes").Doc(nodeID).Update(ctx, []firestore.Update{
		{Path: "status", Value: nodePublished},
		{Path: "sourceKeys", Value: posts.LinkKeys("https://promo.scam.example/win")},
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.client.Collection("stories").Doc(storyID).Update(ctx, []firestore.Update{
		{Path: "publishedNodeCount", Value: 1}, {Path: "publishedAfterCount", Value: 1}, {Path: "status", Value: storyVerified},
	}); err != nil {
		t.Fatal(err)
	}
	scamID := e.id()
	if bad, err := e.op.MarkScam(ctx, scamID, "Fake giveaway", []string{"scam.example"}); err != nil || len(bad) > 0 {
		t.Fatalf("mark scam: %v %v", bad, err)
	}
	n, err := e.op.RejectScamSources(ctx, scamID)
	if err != nil || n != 1 {
		t.Fatalf("rejected %d err %v, want 1", n, err)
	}
	node, err := e.repo.node(ctx, nodeID)
	if err != nil || node.Status != nodeRejected {
		t.Fatalf("node %+v err %v", node, err)
	}
	if s := e.story(t, storyID); s.PublishedNodeCount != 0 || s.Status != storyDeveloping || s.RejectedCount != 1 {
		t.Fatalf("story after the rejection: %+v", s)
	}
	if n, err = e.op.RejectScamSources(ctx, scamID); err != nil || n != 0 {
		t.Fatalf("re-run rejected %d err %v", n, err)
	}
}

// Full Story audit Phase D: an operator's scam mark racing new notes on the same story loses no note count (MarkScam
// rewrites the story doc in a transaction that conflicts with every add), and once the mark lands no note is added.
func TestFirestoreConcurrentScamMarkAndAdds(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	postID := e.seedPost(t, "author")
	storyID := e.add(t, "writer", postID, "", phaseBefore).Story.ID
	const adders = 6
	ids := make([]string, 0, adders*2)
	for range adders * 2 {
		ids = append(ids, e.id())
	}
	var wg sync.WaitGroup
	for i := range adders {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			in := addInput{
				UID: "adder" + strconv.Itoa(i), PostID: postID, PostAuthorID: "author", StoryID: storyID, Type: typeEvent,
				Phase: phaseAfter, Summary: "It was a giveaway scam.", SourceURL: "https://news.example.com/n" + strconv.Itoa(i),
				NewStoryID: ids[2*i], NewNodeID: ids[2*i+1], IdemKey: "scamrace-" + strconv.Itoa(i), RequestHash: "h" + strconv.Itoa(i), Now: e.now,
			}
			for range 5 { // the emulator's lock timeout answers ABORTED under contention; the app retries the same way
				if _, err := e.repo.add(ctx, in); status.Code(err) != codes.Aborted {
					return
				}
			}
		}(i)
	}
	wg.Add(1)
	go func() {
		defer wg.Done()
		var err error
		for range 5 {
			if _, err = e.op.MarkScam(ctx, storyID, "", []string{"https://promo.scam.example/win"}); status.Code(err) != codes.Aborted {
				break
			}
		}
		if err != nil {
			t.Errorf("mark scam: %v", err)
		}
	}()
	wg.Wait()

	s := e.story(t, storyID)
	if s.Status != storyScam {
		t.Fatalf("status %q, want the scam mark", s.Status)
	}
	docs, err := e.client.Collection(nodesCollection).Where("storyId", "==", storyID).Documents(ctx).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	if int(s.NodeCount) != len(docs) {
		t.Fatalf("story counts %d notes but %d exist: a concurrent write was lost", s.NodeCount, len(docs))
	}
	in := addInput{
		UID: "late", PostID: postID, PostAuthorID: "author", StoryID: storyID, Type: typeEvent, Phase: phaseAfter,
		Summary: "s", SourceURL: "https://news.example.com/late", NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "late", RequestHash: "h", Now: e.now,
	}
	if _, err := e.repo.add(ctx, in); !hasReason(err, reasonStoryLocked) {
		t.Fatalf("add after the scam mark: %v, want %s", err, reasonStoryLocked)
	}
}

// Full Story audit Phase D: a vote that races its voter's erasure never leaves a counted vote behind once erasure has
// run to the end (erasure is re-run until done, as the lifecycle runner does), and the node's count matches its votes.
func TestFirestoreConcurrentVoteAndErasure(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	postID := e.seedPost(t, "author")
	nodeID := e.add(t, "writer", postID, "", phaseAfter).Node.ID
	e.vote(t, "keeper", nodeID, voteHelpful, "dev-k", "net-k")
	l := NewLifecycle(e.client)
	l.now = func() time.Time { return e.now }
	at := e.now.Add(time.Hour)

	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		in := voteInput{UID: "leaver", NodeID: nodeID, Vote: voteHelpful, Eligible: true, DeviceHash: "dev-l", SubnetHash: "net-l", Now: at}
		for range 5 {
			if _, err := e.repo.vote(ctx, in); status.Code(err) != codes.Aborted {
				return
			}
		}
	}()
	go func() {
		defer wg.Done()
		for range 10 {
			if _, done, err := l.Run(ctx, "leaver", nil); err != nil || done {
				return
			}
		}
	}()
	wg.Wait()
	// The account is gone: the runner keeps going until the module says done.
	for range 10 {
		_, done, err := l.Run(ctx, "leaver", nil)
		if err != nil {
			t.Fatal(err)
		}
		if done {
			break
		}
	}

	left, err := e.client.Collection(votesCollection).Where("userId", "==", "leaver").Documents(ctx).GetAll()
	if err != nil || len(left) != 0 {
		t.Fatalf("votes left after erasure: %d %v", len(left), err)
	}
	counted, err := e.client.Collection(votesCollection).Where("nodeId", "==", nodeID).Where("vote", "==", voteHelpful).Where("weight", "==", 1).Documents(ctx).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	n, err := e.repo.node(ctx, nodeID)
	if err != nil {
		t.Fatal(err)
	}
	if int(n.Helpful) != len(counted) || n.Helpful != 1 {
		t.Fatalf("node counts %d helpful, %d counted votes remain; want 1 and 1 (the keeper)", n.Helpful, len(counted))
	}
}
