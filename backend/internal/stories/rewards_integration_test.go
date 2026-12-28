//go:build integration

package stories

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"strconv"
	"sync"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// totals reads uid's totals and the sum and number of its ledger records, which must always agree.
func (e *itEnv) totals(t *testing.T, uid string) (*contributorDoc, int) {
	t.Helper()
	ctx := context.Background()
	got, err := e.repo.contributors(ctx, []string{uid})
	if err != nil {
		t.Fatal(err)
	}
	c := got[uid]
	if c == nil {
		c = &contributorDoc{}
	}
	docs, err := e.client.Collection(rewardEventsCollection).Where("userId", "==", uid).Documents(ctx).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	var sum int64
	for _, d := range docs {
		var ev rewardEventDoc
		if err = d.DataTo(&ev); err != nil {
			t.Fatal(err)
		}
		sum += ev.Points
	}
	if sum != c.All.Points {
		t.Fatalf("the ledger of %s says %d points, its totals %d", uid, sum, c.All.Points)
	}
	return c, len(docs)
}

// Award on publication, taken back by a freeze, awarded again by an operator, taken back by a rejection: the ledger keeps
// every step and always adds up to the totals.
func TestFirestoreRewardCycle(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	nodeID := e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore).Node.ID
	if c, n := e.totals(t, "writer"); n != 0 || c.All.Points != 0 || c.Added != 1 {
		t.Fatalf("a submission earned something: %+v, %d records", c, n)
	}
	for i := range PromoteMinHelpful {
		e.vote(t, "v"+strconv.Itoa(i), nodeID, voteHelpful, "d"+strconv.Itoa(i), "s"+strconv.Itoa(i))
	}
	if c, n := e.totals(t, "writer"); n != 1 || c.All.Points != PointsHelpfulLinked || c.All.Helpful != 1 {
		t.Fatalf("published: %+v, %d records", c, n)
	}
	for i := range FreezeMinReports {
		e.now = e.now.Add(time.Minute)
		if _, err := e.repo.report(ctx, voteInput{UID: "r" + strconv.Itoa(i), NodeID: nodeID, Eligible: true,
			DeviceHash: "rd" + strconv.Itoa(i), SubnetHash: "rs" + strconv.Itoa(i), Now: e.now}); err != nil {
			t.Fatal(err)
		}
	}
	if c, n := e.totals(t, "writer"); n != 2 || c.All.Points != 0 || c.All.Helpful != 0 || c.All.NotHelpful != 0 {
		t.Fatalf("frozen: %+v, %d records", c, n)
	}
	for _, step := range []struct {
		r                    Review
		points, helpful, not int64
		records              int
	}{{ReviewPublish, 15, 1, 0, 3}, {ReviewPublish, 15, 1, 0, 3}, {ReviewReject, 0, 0, 1, 4}, {ReviewReject, 0, 0, 1, 4}} {
		if _, err := e.op.ReviewNode(ctx, nodeID, step.r); err != nil {
			t.Fatal(err)
		}
		if c, n := e.totals(t, "writer"); n != step.records || c.All.Points != step.points || c.All.Helpful != step.helpful || c.All.NotHelpful != step.not {
			t.Fatalf("after %s: %+v, %d records", step.r, c, n)
		}
	}
}

// Votes that arrive together on the publishing boundary award once.
func TestFirestoreConcurrentVotesAwardOnce(t *testing.T) {
	e := newITEnv(t)
	nodeID := e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore).Node.ID
	for i := range PromoteMinHelpful - 1 {
		e.vote(t, "v"+strconv.Itoa(i), nodeID, voteHelpful, "d"+strconv.Itoa(i), "s"+strconv.Itoa(i))
	}
	at := e.now.Add(time.Hour)
	var wg sync.WaitGroup
	for i := range 4 {
		wg.Go(func() {
			k := strconv.Itoa(100 + i)
			if _, err := e.repo.vote(context.Background(), voteInput{UID: "v" + k, NodeID: nodeID, Vote: voteHelpful, Eligible: true,
				DeviceHash: "d" + k, SubnetHash: "s" + k, Now: at}); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if c, n := e.totals(t, "writer"); n != 1 || c.All.Points != PointsHelpfulLinked || c.All.Helpful != 1 {
		t.Fatalf("%+v, %d records", c, n)
	}
}

// fakeMilestones is the outbox seam: what is staged and not done yet.
type fakeMilestones struct {
	client *firestore.Client
	done   []string
}

func (f *fakeMilestones) Stage(b store.Batch, e outbox.Entry) error {
	b.Set(f.client.Collection("itOutbox").Doc(e.ID()), map[string]any{"uid": e.UID})
	return nil
}

func (f *fakeMilestones) Done(_ context.Context, e outbox.Entry) error {
	f.done = append(f.done, e.Key)
	return nil
}

// Opens reach every author of the timeline once however often the fold runs, a signed author's public total too; a
// milestone is told once, stays in the outbox when telling fails, and waits for the flag.
func TestFirestoreReadRollup(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	added := e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore)
	story := added.Story.ID
	signed := addInput{UID: "signer", PostID: added.Node.PostID, PostAuthorID: "author", Phase: phaseAfter, Reason: whyLaterUpdate, ShowAuthor: true,
		Summary: "It reopened on Friday.", NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "it-signed", RequestHash: "h", Now: e.now}
	second, err := e.repo.add(ctx, signed)
	if err != nil {
		t.Fatal(err)
	}
	pending := e.add(t, "waiting", added.Node.PostID, "", phaseBefore)
	for _, id := range []string{added.Node.ID, second.Node.ID} {
		if _, err := e.op.ReviewNode(ctx, id, ReviewPublish); err != nil {
			t.Fatal(err)
		}
	}
	at := e.now
	for range 12 {
		if err := e.repo.addRead(ctx, story, at); err != nil {
			t.Fatal(err)
		}
	}
	box := &fakeMilestones{client: e.client}
	var told []MilestoneWork
	tellErr := error(nil)
	enabled := map[string]bool{"writer": true}
	run := func(now time.Time) ReadRollupResult {
		t.Helper()
		res, err := ReadRollup{Client: e.client, Outbox: box, Enabled: func(uid string) bool { return enabled[uid] },
			Tell: func(_ context.Context, w MilestoneWork) error {
				if tellErr == nil {
					told = append(told, w)
				}
				return tellErr
			}, Now: func() time.Time { return now }}.Run(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return res
	}
	if res := run(at); res.Stories != 0 {
		t.Fatalf("an open window was folded: %+v", res)
	}
	later := at.Add(3 * readWindow)
	if res := run(later); res.Opens != 12 || res.Credited != 2 || res.Milestones != 1 {
		t.Fatalf("first run: %+v", res)
	}
	if res := run(later); res.Opens != 0 {
		t.Fatalf("a second run folded again: %+v", res)
	}
	w, _ := e.totals(t, "writer")
	s, _ := e.totals(t, "signer")
	if w.All.PeopleHelped != 12 || w.Named.PeopleHelped != 0 || s.All.PeopleHelped != 12 || s.Named.PeopleHelped != 12 {
		t.Fatalf("people helped: writer %+v signer %+v", w, s)
	}
	if p, _ := e.totals(t, "waiting"); p.All.PeopleHelped != 0 {
		t.Fatalf("the author of %s, still in review, was credited", pending.Node.ID)
	}
	if len(told) != 1 || told[0].UserID != "writer" || told[0].Milestone != 10 || len(box.done) != 1 {
		t.Fatalf("told %+v done %v", told, box.done)
	}
	// The flag turned on for the signer: the milestone it missed is told with its next open, and kept when telling fails.
	enabled["signer"], tellErr = true, errors.New("pubsub down")
	if err := e.repo.addRead(ctx, story, later); err != nil {
		t.Fatal(err)
	}
	if res := run(later.Add(3 * readWindow)); res.Milestones != 1 || len(box.done) != 1 {
		t.Fatalf("third run: %+v done %v", res, box.done)
	}
	if snap, err := e.client.Collection("itOutbox").Doc(MilestoneOutboxKind + ":signer_10").Get(ctx); err != nil || !snap.Exists() {
		t.Fatalf("the failed milestone is not in the outbox: %v", err)
	}
}

func TestFirestoreMyNodesPageAndGuardrail(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	var want []string
	for range 5 {
		e.now = e.now.Add(time.Minute)
		want = append([]string{e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore).Node.ID}, want...)
	}
	e.add(t, "other", e.seedPost(t, "author"), "", phaseBefore)
	var got []string
	after := ""
	for {
		page, err := e.repo.myNodes(ctx, "writer", after, 2)
		if err != nil {
			t.Fatal(err)
		}
		if len(page) == 0 {
			break
		}
		for _, n := range page {
			got = append(got, n.ID)
		}
		after = got[len(got)-1]
	}
	if len(got) != 5 {
		t.Fatalf("got %v want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("got %v want %v", got, want)
		}
	}
	// Ten rejected notes: the account may add five notes that day, which it already has.
	bad := &contributorDoc{Day: "", All: tally{NotHelpful: 10}}
	for i := range recentWindow {
		bad.Recent = append(bad.Recent, ratedNote{NodeID: strconv.Itoa(i)})
	}
	for range GuardedNodesPerDay {
		if err := bad.countAdd(e.now); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := e.repo.contributorRef("writer").Set(ctx, bad); err != nil {
		t.Fatal(err)
	}
	_, err := e.repo.add(ctx, addInput{UID: "writer", PostID: e.seedPost(t, "author"), Title: "T", Type: typeEvent, Phase: phaseBefore,
		Summary: "One note too many.", NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "it-guard", RequestHash: "h", Now: e.now})
	if !hasReason(err, reasonDailyLimit) {
		t.Fatalf("add past the guardrail: %v", err)
	}
}

// Erasure leaves neither a ledger record nor totals behind; the export holds both before that.
func TestFirestoreRewardErasureAndExport(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	nodeID := e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore).Node.ID
	if _, err := e.op.ReviewNode(ctx, nodeID, ReviewPublish); err != nil {
		t.Fatal(err)
	}
	l := NewLifecycle(e.client)
	var buf bytes.Buffer
	if err := l.WriteSection(ctx, "writer", &buf); err != nil {
		t.Fatal(err)
	}
	var out map[string][]map[string]any
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil || len(out["contextPoints"]) != 1 || len(out["contributor"]) != 1 {
		t.Fatalf("export: %v %s", err, buf.String())
	}
	for range 20 {
		_, done, err := l.Run(ctx, "writer", nil)
		if err != nil {
			t.Fatal(err)
		}
		if done {
			break
		}
	}
	got, err := e.repo.contributors(ctx, []string{"writer"})
	docs, qerr := e.client.Collection(rewardEventsCollection).Where("userId", "==", "writer").Documents(ctx).GetAll()
	if err != nil || qerr != nil || len(got) != 0 || len(docs) != 0 {
		t.Fatalf("left behind: totals %v ledger %d (%v %v)", got, len(docs), err, qerr)
	}
}

// One unreadable count fails the run, so that it is reported, but every other story of the page is still credited.
func TestFirestoreReadRollupSkipsABadCount(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	added := e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore)
	if _, err := e.op.ReviewNode(ctx, added.Node.ID, ReviewPublish); err != nil {
		t.Fatal(err)
	}
	if _, err := e.client.Collection(readCountsCollection).Doc("bad").Set(ctx, map[string]any{"window": 1, "storyId": 7}); err != nil {
		t.Fatal(err)
	}
	if err := e.repo.addRead(ctx, added.Story.ID, e.now); err != nil {
		t.Fatal(err)
	}
	res, err := ReadRollup{Client: e.client, Now: func() time.Time { return e.now.Add(3 * readWindow) }}.Run(ctx)
	if err == nil || res.Credited != 1 {
		t.Fatalf("run: %+v %v", res, err)
	}
	if c, _ := e.totals(t, "writer"); c.All.PeopleHelped != 1 {
		t.Fatalf("totals: %+v", c)
	}
}

// The quick form's note, without a link, against Firestore: the five votes that publish a linked note leave it waiting,
// the tenth publishes it for 10 points, and enough reports take note and points back.
func TestFirestoreUnlinkedNoteLifecycle(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	res, err := e.repo.add(ctx, addInput{UID: "writer", PostID: e.seedPost(t, "author"), PostAuthorID: "author", Type: typeEvent,
		Phase: phaseAfter, Reason: whyMissingContext, Summary: "The clip is from the 2019 floods.",
		NewStoryID: e.id(), NewNodeID: e.id(), IdemKey: "it-unlinked", RequestHash: "h", Now: e.now})
	if err != nil {
		t.Fatal(err)
	}
	for i := range UnlinkedMinHelpful {
		if s := e.story(t, res.Story.ID); s.PublishedNodeCount != 0 {
			t.Fatalf("published after %d votes", i)
		}
		e.vote(t, "v"+strconv.Itoa(i), res.Node.ID, voteHelpful, "d"+strconv.Itoa(i), "s"+strconv.Itoa(i))
	}
	s := e.story(t, res.Story.ID)
	if s.PublishedNodeCount != 1 || s.Status != storyDeveloping || pendingCount(s) != 0 {
		t.Fatalf("after ten votes: %+v (missing context is no outcome)", s)
	}
	if c, _ := e.totals(t, "writer"); c.All.Points != PointsHelpful {
		t.Fatalf("points: %+v", c.All)
	}
	for i := range FreezeMinReports {
		k := strconv.Itoa(i)
		e.now = e.now.Add(time.Minute)
		if _, err = e.repo.report(ctx, voteInput{UID: "r" + k, NodeID: res.Node.ID, Eligible: true, DeviceHash: "rd" + k, SubnetHash: "rs" + k, Now: e.now}); err != nil {
			t.Fatal(err)
		}
	}
	if c, n := e.totals(t, "writer"); c.All.Points != 0 || n != 2 || e.story(t, res.Story.ID).Status != storyDisputed {
		t.Fatalf("after the freeze: %+v, %d records", c.All, n)
	}
}
