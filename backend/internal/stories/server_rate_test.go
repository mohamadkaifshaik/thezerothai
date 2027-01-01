package stories

import (
	"context"
	"fmt"
	"testing"

	"connectrpc.com/connect"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

func notesToRate(t *testing.T, s *Server, ctx context.Context, size int32, token string) *sv.ListNotesToRateResponse {
	t.Helper()
	r, err := s.ListNotesToRate(ctx, connect.NewRequest(&sv.ListNotesToRateRequest{PageSize: size, PageToken: token}))
	if err != nil {
		t.Fatal(err)
	}
	return r.Msg
}

// The list holds what the caller can still rate: notes in review on posts they may see, none of their own and none they
// dealt with. It says what the post is, and never who wrote the note.
func TestListNotesToRate(t *testing.T) {
	s, repo := newTestServer(t)
	repo.posts[postA].text, repo.posts[postA].author = "Free phones for everyone", "u9"
	scam, hidden, gone := "1000000000000000011", "1000000000000000012", "1000000000000000013"
	for _, id := range []string{scam, hidden, gone} {
		repo.posts[id] = &memPost{kind: posts.KindPost, author: "u9"}
	}
	s.audience = fakeAudience{repo: repo, hidden: map[string]bool{"u2|" + hidden: true}}
	note := func(uid, post string, k int) *sv.AddStoryNodeResponse {
		t.Helper()
		r, err := s.AddStoryNode(as(uid), addReq(post, "Giveaway", sv.StoryPhase_STORY_PHASE_BEFORE, k))
		if err != nil {
			t.Fatal(err)
		}
		return r.Msg
	}
	first := note("u1", postA, 1)
	note("u2", postB, 2) // the caller's own
	inScam := note("u1", scam, 3)
	repo.stories[inScam.Story.StoryId].Status = storyScam
	note("u1", hidden, 4)
	note("u1", gone, 5)
	delete(repo.posts, gone)
	rated := note("u3", postA, 6)
	published := note("u4", postB, 7)
	repo.byNode[published.Node.NodeId].Status = nodePublished
	if _, err := s.VoteStoryNode(as("u2"), connect.NewRequest(&sv.VoteStoryNodeRequest{PostId: postA, NodeId: rated.Node.NodeId, Vote: sv.StoryVote_STORY_VOTE_HELPFUL, IdempotencyKey: key(50)})); err != nil {
		t.Fatal(err)
	}

	got := notesToRate(t, s, as("u2"), 0, "")
	if len(got.Notes) != 1 || got.NextPageToken != "" {
		t.Fatalf("notes = %v", got)
	}
	n := got.Notes[0]
	if n.Node.NodeId != first.Node.NodeId || n.StoryId != first.Story.StoryId || n.PostId != postA || n.PostText != "Free phones for everyone" || n.PostAuthor.GetUserId() != "u9" {
		t.Fatalf("note = %v", n)
	}
	if n.Node.Author != nil || n.Node.AuthoredByViewer {
		t.Fatalf("the note names its author: %v", n.Node)
	}
	// Someone else sees the hidden post's note too, and the caller's.
	if got = notesToRate(t, s, as("u5"), 0, ""); len(got.Notes) != 4 || got.Notes[0].Node.NodeId != rated.Node.NodeId {
		t.Fatalf("u5: %v, want 4 notes, newest first", got.Notes)
	}
	// An account whose vote would not count yet is not asked for one.
	if got = notesToRate(t, s, as("newbie"), 0, ""); len(got.Notes) != 0 || got.NextPageToken != "" {
		t.Fatalf("a day-old account: %v", got)
	}
	if _, err := s.ListNotesToRate(as("u2"), connect.NewRequest(&sv.ListNotesToRateRequest{PageToken: "nope"})); !hasReason(err, "page_token") {
		t.Fatalf("bad token: %v", err)
	}
	s.flags = fakeFlags{}
	if _, err := s.ListNotesToRate(as("u2"), connect.NewRequest(&sv.ListNotesToRateRequest{})); err == nil {
		t.Fatal("served with the flag off")
	}
}

// Pages cover every note once, also when a whole scan holds nothing for the caller.
func TestListNotesToRatePages(t *testing.T) {
	s, repo := newTestServer(t)
	repo.stories["1500000000000000001"] = &storyDoc{ID: "1500000000000000001", Status: storyDeveloping}
	const notes = rateScan + 15
	for i := range notes {
		id := fmt.Sprintf("%019d", 2000000000000000000+i)
		repo.byNode[id] = &nodeDoc{ID: id, StoryID: "1500000000000000001", AuthorID: "u1", PostID: postA, PostAuthorID: "u9", Status: nodePending, Phase: phaseBefore}
	}
	seen, last, token := map[string]bool{}, "9", ""
	for range notes {
		got := notesToRate(t, s, as("u2"), 7, token)
		if len(got.Notes) > 7 {
			t.Fatalf("a page of %d", len(got.Notes))
		}
		for _, n := range got.Notes {
			if seen[n.Node.NodeId] || n.Node.NodeId >= last {
				t.Fatalf("%s repeated or out of order after %s", n.Node.NodeId, last)
			}
			seen[n.Node.NodeId], last = true, n.Node.NodeId
		}
		if token = got.NextPageToken; token == "" {
			break
		}
	}
	if len(seen) != notes {
		t.Fatalf("saw %d notes, want %d", len(seen), notes)
	}
	got := notesToRate(t, s, as("u1"), 7, "") // all of them are u1's own
	if len(got.Notes) != 0 || got.NextPageToken == "" {
		t.Fatalf("an empty page must say there is more: %v", got)
	}
	if got = notesToRate(t, s, as("u1"), 7, got.NextPageToken); len(got.Notes) != 0 || got.NextPageToken != "" {
		t.Fatalf("the last page: %v", got)
	}
}
