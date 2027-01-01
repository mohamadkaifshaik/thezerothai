//go:build integration

package stories

import (
	"context"
	"errors"
	"slices"
	"strconv"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// outcomeRig is an environment whose votes stage and follow up outcomes, as the server does.
type outcomeRig struct {
	*itEnv
	box  *fakeMilestones
	o    *Outcomes
	told []string // "<account> <notice>"
	fail error
	off  map[string]bool
}

func newOutcomeRig(t *testing.T) *outcomeRig {
	t.Helper()
	r := &outcomeRig{itEnv: newITEnv(t), off: map[string]bool{}}
	r.box = &fakeMilestones{client: r.client}
	r.repo.outbox = r.box
	r.o = &Outcomes{Client: r.client, Outbox: r.box, Links: posts.NewFirestoreRepo(r.client), Enabled: func(uid string) bool { return !r.off[uid] },
		Tell: func(_ context.Context, to string, n OutcomeNotice, _ OutcomeWork) error {
			if r.fail == nil {
				r.told = append(r.told, to+" "+strconv.Itoa(int(n)))
			}
			return r.fail
		}}
	return r
}

// cast is n votes of a kind, each by a new account on its own device and network, with their outcomes followed up.
func (r *outcomeRig) cast(t *testing.T, nodeID, vote string, n int) {
	t.Helper()
	for range n {
		who := r.id()
		r.o.now(context.Background(), r.vote(t, "v"+who, nodeID, vote, "d"+who, "s"+who).Outcome)
	}
}

func (r *outcomeRig) staged(t *testing.T, nodeID string) bool {
	t.Helper()
	docs, err := r.client.Collection("itOutbox").Where(firestore.DocumentID, "==", r.client.Collection("itOutbox").Doc(OutcomeOutboxKind+":"+nodeID)).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	return len(docs) == 1
}

func (r *outcomeRig) embeddedStory(t *testing.T, postID string) any {
	t.Helper()
	snap, err := r.client.Collection("posts").Doc(postID).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	emb, _ := snap.Data()["embedded"].(map[string]any)
	return emb["storyId"]
}

// A note people find helpful: both authors are told once, and a quote made before the note shows its story. One people do
// not find helpful: only its author is told.
func TestFirestoreOutcomes(t *testing.T) {
	r := newOutcomeRig(t)
	post := r.seedPost(t, "author")
	quote := r.id()
	if _, err := r.client.Collection("posts").Doc(quote).Set(context.Background(), map[string]any{
		"kind": string(posts.KindQuote), "authorId": "q", "quoteOfId": post, "embedded": map[string]any{"postId": post},
	}); err != nil {
		t.Fatal(err)
	}
	good := r.add(t, "writer", post, "", phaseBefore)
	r.cast(t, good.Node.ID, voteHelpful, PromoteMinHelpful-1)
	if len(r.told) != 0 || r.staged(t, good.Node.ID) || r.embeddedStory(t, quote) != nil {
		t.Fatalf("before publication: told %v", r.told)
	}
	r.cast(t, good.Node.ID, voteHelpful, 1)
	if want := []string{"writer " + strconv.Itoa(int(NoticeNotePublished)), "author " + strconv.Itoa(int(NoticeContextOnPost))}; !slices.Equal(r.told, want) {
		t.Fatalf("told %v, want %v", r.told, want)
	}
	if !r.staged(t, good.Node.ID) || !slices.Contains(r.box.done, good.Node.ID) || r.embeddedStory(t, quote) != good.Story.ID {
		t.Fatalf("staged %v done %v, quote's story %v", r.staged(t, good.Node.ID), r.box.done, r.embeddedStory(t, quote))
	}
	r.told = nil
	bad := r.add(t, "other", post, "", phaseBefore)
	r.cast(t, bad.Node.ID, voteNoContext, DismissMinNoContext)
	if want := []string{"other " + strconv.Itoa(int(NoticeNoteDeclined))}; !slices.Equal(r.told, want) {
		t.Fatalf("told %v, want %v", r.told, want)
	}

	// The author of both the post and the note is not told that readers added context, an account without the feature is
	// told nothing, and a failure leaves the work in the outbox.
	r.told = nil
	own := r.add(t, "author", r.seedPost(t, "author"), "", phaseBefore)
	r.cast(t, own.Node.ID, voteHelpful, PromoteMinHelpful)
	if len(r.told) != 1 {
		t.Fatalf("one's own note on one's own post: %v", r.told)
	}
	r.told, r.off["quiet"] = nil, true
	quiet := r.add(t, "quiet", r.seedPost(t, "author"), "", phaseBefore)
	r.cast(t, quiet.Node.ID, voteHelpful, PromoteMinHelpful)
	if want := []string{"author " + strconv.Itoa(int(NoticeContextOnPost))}; !slices.Equal(r.told, want) {
		t.Fatalf("told %v, want %v", r.told, want)
	}
	r.fail = errors.New("pubsub down")
	late := r.add(t, "late", r.seedPost(t, "author"), "", phaseBefore)
	r.cast(t, late.Node.ID, voteHelpful, PromoteMinHelpful)
	if !r.staged(t, late.Node.ID) || slices.Contains(r.box.done, late.Node.ID) {
		t.Fatalf("a failed follow-up must wait in the outbox: done %v", r.box.done)
	}
	if n, err := r.repo.node(context.Background(), late.Node.ID); err != nil || n.Status != nodePublished {
		t.Fatalf("the vote itself stands: %+v %v", n, err)
	}
}

// The story carries the words of its most helpful published note, and the next best takes over when that one leaves:
// voted down, or erased with its author.
func TestFirestoreLeadNote(t *testing.T) {
	r := newOutcomeRig(t)
	ctx := context.Background()
	post := r.seedPost(t, "author")
	a := r.add(t, "first", post, "", phaseBefore)
	b := r.add(t, "second", post, "", phaseBefore)
	c := r.add(t, "third", post, "", phaseBefore)
	lead := func() string {
		if s := r.story(t, a.Story.ID); s.Lead != nil {
			return s.Lead.NodeID
		}
		return ""
	}
	r.cast(t, a.Node.ID, voteHelpful, 3)
	r.cast(t, b.Node.ID, voteHelpful, 4)
	r.cast(t, c.Node.ID, voteHelpful, 5)
	if s := r.story(t, a.Story.ID); lead() != c.Node.ID || s.Lead.Summary != "The bridge closed on Monday." || s.Lead.SourceDomain != "example.com" || s.Lead.Helpful != 5 {
		t.Fatalf("lead %+v, want the note with 5 votes", s.Lead)
	}
	r.cast(t, c.Node.ID, voteUnhelpful, 5)
	if lead() != b.Node.ID || r.story(t, a.Story.ID).PublishedNodeCount != 2 {
		t.Fatalf("after the lead was voted down: %q, want the next best", lead())
	}
	l := NewLifecycle(r.client)
	l.now = func() time.Time { return r.now }
	erase := func(uid string) {
		t.Helper()
		for range 10 {
			if _, done, err := l.Run(ctx, uid, nil); err != nil {
				t.Fatal(err)
			} else if done {
				return
			}
		}
	}
	erase("second")
	if lead() != a.Node.ID {
		t.Fatalf("after the lead's author left: %q", lead())
	}
	if _, err := r.op.ReviewNode(ctx, a.Node.ID, ReviewReject); err != nil {
		t.Fatal(err)
	}
	if lead() != "" || r.story(t, a.Story.ID).PublishedNodeCount != 0 {
		t.Fatalf("with nothing published: %q", lead())
	}
}

// Notes nobody will vote on again are settled by the clock, once, and only when they are due.
func TestFirestoreSettler(t *testing.T) {
	r := newOutcomeRig(t)
	ctx := context.Background()
	post := r.seedPost(t, "author")
	// A quorum in one instant is held, not published.
	burst := r.add(t, "writer", post, "", phaseBefore)
	for i := range PromoteMinHelpful {
		k := strconv.Itoa(i)
		if _, err := r.repo.vote(ctx, voteInput{UID: "b" + k, NodeID: burst.Node.ID, Vote: voteHelpful, Eligible: true, DeviceHash: "bd" + k, SubnetHash: "bs" + k, Now: r.now}); err != nil {
			t.Fatal(err)
		}
	}
	heldAt := r.now
	frozen := r.add(t, "writer2", post, "", phaseBefore)
	r.cast(t, frozen.Node.ID, voteHelpful, PromoteMinHelpful)
	for i := range FreezeMinReports {
		k := strconv.Itoa(i)
		if _, err := r.repo.report(ctx, voteInput{UID: "r" + k, NodeID: frozen.Node.ID, Eligible: true, DeviceHash: "rd" + k, SubnetHash: "rs" + k, Now: r.now}); err != nil {
			t.Fatal(err)
		}
	}
	waiting := r.add(t, "writer3", post, "", phaseBefore)
	status := func(id string) string {
		n, err := r.repo.node(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		return n.Status
	}
	if status(burst.Node.ID) != nodeFlagged || r.story(t, burst.Story.ID).Status != storyDisputed {
		t.Fatalf("setup: %s %+v", status(burst.Node.ID), r.story(t, burst.Story.ID))
	}
	r.told = nil
	run := func(at time.Time) SettlerResult {
		t.Helper()
		res, err := Settler{Client: r.client, Outcomes: r.o, Now: func() time.Time { return at }}.Run(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return res
	}
	if res := run(heldAt.Add(HoldFor - time.Minute)); res != (SettlerResult{}) {
		t.Fatalf("settled early: %+v", res)
	}
	if res, err := (Settler{Client: r.client, Outcomes: r.o, Off: func() bool { return true }, Now: func() time.Time { return heldAt.AddDate(1, 0, 0) }}).Run(ctx); err != nil || res != (SettlerResult{}) {
		t.Fatalf("with the feature off: %+v %v", res, err)
	}
	if res := run(heldAt.Add(HoldFor)); res != (SettlerResult{Published: 1}) || status(burst.Node.ID) != nodePublished {
		t.Fatalf("an hour later: %+v %s", res, status(burst.Node.ID))
	}
	if s := r.story(t, burst.Story.ID); s.Lead == nil || s.Lead.NodeID != burst.Node.ID || len(r.told) != 2 {
		t.Fatalf("lead %+v, told %v", s.Lead, r.told)
	}
	if res := run(r.now.Add(FrozenFor + time.Hour)); res != (SettlerResult{Dismissed: 1}) || status(frozen.Node.ID) != nodeRejected {
		t.Fatalf("a week later: %+v %s", res, status(frozen.Node.ID))
	}
	if s := r.story(t, burst.Story.ID); s.FrozenCount != 0 || s.Status == storyDisputed || status(waiting.Node.ID) != nodePending {
		t.Fatalf("after the dispute: %+v, the ordinary note %s", s, status(waiting.Node.ID))
	}
	if res := run(r.now.Add(2 * FrozenFor)); res != (SettlerResult{}) {
		t.Fatalf("a second run did something: %+v", res)
	}
}

func TestFirestorePendingNotesPage(t *testing.T) {
	e := newITEnv(t)
	var want []string
	for range 5 {
		want = append(want, e.add(t, "writer", e.seedPost(t, "author"), "", phaseBefore).Node.ID)
	}
	if _, err := e.op.ReviewNode(context.Background(), want[2], ReviewPublish); err != nil {
		t.Fatal(err)
	}
	want = slices.Delete(want, 2, 3)
	slices.Reverse(want)
	var got []string
	before := ""
	for range 3 {
		ns, err := e.repo.pending(context.Background(), before, 2)
		if err != nil {
			t.Fatal(err)
		}
		for _, n := range ns {
			got = append(got, n.ID)
			before = n.ID
		}
	}
	if !slices.Equal(got, want) {
		t.Fatalf("notes in review %v, want %v (newest first)", got, want)
	}
}
