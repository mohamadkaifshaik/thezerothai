//go:build integration

package stories

import (
	"context"
	"strconv"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

func (e *itEnv) seedAnswer(t *testing.T, uid, original string) addInput {
	t.Helper()
	id := e.id()
	if _, err := e.client.Collection("posts").Doc(id).Set(context.Background(), map[string]any{
		"kind": string(posts.KindQuote), "authorId": uid, "quoteOfId": original, "embedded": map[string]any{"postId": original},
	}); err != nil {
		t.Fatal(err)
	}
	in := AnswerWork{AnswerID: id, UserID: uid, PostID: original, PostAuthorID: "author", Reason: whyOldClip,
		NodeID: e.id(), StoryID: e.id(), AtMillis: e.now.UnixMilli()}.input()
	in.Summary = "Here is the full 2019 video."
	return in
}

// An answer on Firestore: a dry run writes nothing, a join is idempotent, and deleting the post takes the note, its
// ratings, its place under the original and its points with it, without a mark against its author, who may answer again.
func TestFirestoreAnswerLifecycle(t *testing.T) {
	e := newITEnv(t)
	ctx := context.Background()
	post := e.seedPost(t, "author")
	in := e.seedAnswer(t, "writer", post)
	dry := in
	dry.DryRun, dry.AnswerPostID = true, ""
	if _, err := e.repo.add(ctx, dry); err != nil {
		t.Fatal(err)
	}
	if docs, _ := e.client.Collection(nodesCollection).Documents(ctx).GetAll(); len(docs) != 0 {
		t.Fatalf("a dry run wrote %d notes", len(docs))
	}
	var story string
	for range 2 {
		res, err := e.repo.add(ctx, in)
		if err != nil {
			t.Fatal(err)
		}
		story = res.Story.ID
	}
	if s := e.story(t, story); s.NodeCount != 1 {
		t.Fatalf("joined twice: %+v", s)
	}
	note := e.add(t, "other", post, "", phaseBefore)
	for i := range UnlinkedMinHelpful {
		k := strconv.Itoa(i)
		e.vote(t, "v"+k, in.NewNodeID, voteHelpful, "d"+k, "s"+k)
		if i < PromoteMinHelpful {
			e.vote(t, "v"+k, note.Node.ID, voteHelpful, "d"+k, "s"+k)
		}
	}
	if s := e.story(t, story); s.Lead == nil || s.Lead.AnswerPostID != in.AnswerPostID || s.Lead.Summary != "" || s.PublishedNodeCount != 2 {
		t.Fatalf("published: %+v lead %+v", s, s.Lead)
	}
	if c, _ := e.totals(t, "writer"); c.All.Points == 0 || c.Named.Helpful != 1 {
		t.Fatalf("its author earned %+v", c)
	}

	if _, err := e.client.Collection("posts").Doc(in.AnswerPostID).Delete(ctx); err != nil {
		t.Fatal(err)
	}
	l := NewLifecycle(e.client)
	l.now = e.op.now
	for want := 1; want >= 0; want-- {
		if n, err := l.AnswerDeleted(ctx, in.AnswerPostID); err != nil || n != want {
			t.Fatalf("took out %d notes (%v), want %d", n, err, want)
		}
	}
	if s := e.story(t, story); s.NodeCount != 1 || s.RejectedCount != 0 || s.PublishedNodeCount != 1 || s.Lead == nil || s.Lead.NodeID != note.Node.ID {
		t.Fatalf("after the deletion: %+v lead %+v", s, s.Lead)
	}
	if c, _ := e.totals(t, "writer"); c.All.Points != 0 || c.All.Helpful != 0 || c.All.NotHelpful != 0 {
		t.Fatalf("its author keeps %+v", c)
	}
	if left, _ := e.client.Collection(votesCollection).Where("nodeId", "==", in.NewNodeID).Documents(ctx).GetAll(); len(left) != 0 {
		t.Fatalf("%d ratings left", len(left))
	}
	// A join that comes after the deletion finds no post.
	if _, err := e.repo.add(ctx, func() addInput { late := in; late.IdemKey = "late"; return late }()); err == nil {
		t.Fatal("a deleted post joined the story")
	}
	if _, err := e.repo.add(ctx, e.seedAnswer(t, "writer", post)); err != nil {
		t.Fatalf("answering again: %v", err)
	}
}
