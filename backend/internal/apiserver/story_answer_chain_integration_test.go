//go:build integration

package apiserver

// Full Story answers over the real Build chain (Firestore, Auth and Pub/Sub emulators): a quote with a reason joins the
// quoted post's story, a retry changes nothing, raters find it and put it under the post, and deleting it through the real
// post_delete job takes it out again.

import (
	"context"
	"fmt"
	"net/http"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	storiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1/storiesv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func TestStoryAnswerChain(t *testing.T) {
	ctx := context.Background()
	e := newLifecycleEnvCfg(t, nil, func(c *config.Config) {
		creatorStatsOn(c)
		c.FeatureFullStory = flags.Spec{Name: "full_story", Mode: flags.On}
		c.CacheTTL = time.Millisecond // the accounts below are made older than they are
	})
	st := storiesv1connect.NewStoryServiceClient(http.DefaultClient, e.url)
	must := func(what string, err error) {
		t.Helper()
		if err != nil {
			t.Fatalf("%s: %v", what, err)
		}
	}
	user := func() testUser {
		t.Helper()
		u, _ := e.emailUser(t) // a rating needs a verified address
		_, err := e.fs.Collection("users").Doc(u.uid).Update(ctx, []firestore.Update{{Path: "createdAt", Value: time.Now().Add(-30 * 24 * time.Hour)}})
		must("age the account", err)
		return u
	}
	author, writer := user(), user()
	cr, err := e.posts.CreatePost(ctx, authed(author.token, &postsv1.CreatePostRequest{IdempotencyKey: contractKey("sa-post"), Text: "The bridge is down!"}))
	must("the post", err)
	original := cr.Msg.Post.Post.PostId
	answer := func(key string) (*postsv1.Post, error) {
		r, err := e.posts.CreatePost(ctx, authed(writer.token, &postsv1.CreatePostRequest{IdempotencyKey: key, QuoteOfPostId: original,
			Text: "Here is the full 2019 video, with the repair crew in it.", FullStoryReason: storiesv1.StoryReason_STORY_REASON_OLD_CLIP}))
		if err != nil {
			return nil, err
		}
		return r.Msg.Post.Post, nil
	}
	first := contractKey("sa-answer")
	post, err := answer(first)
	must("the answer", err)
	if again, err := answer(first); err != nil || again.PostId != post.PostId {
		t.Fatalf("a retry: %v %v", again.GetPostId(), err)
	}
	if _, err = answer(contractKey("sa-second")); connect.CodeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("a second answer: %v", err)
	}

	raters := make([]testUser, stories.UnlinkedMinHelpful)
	var note *storiesv1.NoteToRate
	for i := range raters {
		raters[i] = user()
		list, err := st.ListNotesToRate(ctx, authed(raters[i].token, &storiesv1.ListNotesToRateRequest{}))
		must("notes to rate", err)
		note = nil
		for _, n := range list.Msg.Notes {
			if n.PostId == original {
				note = n
			}
		}
		if note == nil || note.Node.AnswerPostId != post.PostId || note.Node.Summary != "" {
			t.Fatalf("rater %d is offered %v", i, note)
		}
		req := authed(raters[i].token, &storiesv1.VoteStoryNodeRequest{PostId: original, NodeId: note.Node.NodeId, Vote: storiesv1.StoryVote_STORY_VOTE_HELPFUL,
			IdempotencyKey: contractKey(fmt.Sprintf("sa-vote-%d", i)), DeviceToken: fmt.Sprintf("phone-%d-%s", i, raters[i].uid)})
		req.Header().Set("X-Forwarded-For", fmt.Sprintf("198.51.%d.7", i))
		_, err = st.VoteStoryNode(ctx, req)
		must("a rating", err)
	}
	story := func() *storiesv1.GetStoryResponse {
		t.Helper()
		r, err := st.GetStory(ctx, authed(raters[0].token, &storiesv1.GetStoryRequest{StoryId: note.StoryId, PostId: original}))
		must("GetStory", err)
		return r.Msg
	}
	if s := story(); len(s.Published) != 1 || s.Story.Summary.GetLeadNote().GetAnswerPostId() != post.PostId {
		// Five quick ratings are one burst: the breaker holds the note, as it should, for an hour.
		if len(s.Pending) != 1 || s.Pending[0].Status != storiesv1.StoryNodeStatus_STORY_NODE_STATUS_FLAGGED_FOR_REVIEW || s.Pending[0].HelpfulCount != int32(len(raters)) {
			t.Fatalf("after %d ratings: %v", len(raters), s)
		}
	}

	_, err = e.posts.DeletePost(ctx, authed(writer.token, &postsv1.DeletePostRequest{IdempotencyKey: contractKey("sa-delete"), PostId: post.PostId}))
	must("delete the answer", err)
	delivered := false
	for _, msg := range e.pull(t) {
		if msg["kind"] == media.JobKindPostDelete && msg["postId"] == post.PostId {
			delivered = true
			if code := e.deliver(t, msg); code/100 != 2 {
				t.Fatalf("post_delete: status %d", code)
			}
		}
	}
	if s := story(); !delivered || len(s.Published)+len(s.Pending) != 0 || s.Story.Summary.GetLeadNote() != nil {
		t.Fatalf("after the deletion (job delivered %v): %v", delivered, s)
	}
	if _, err = answer(contractKey("sa-again")); err != nil {
		t.Fatalf("answering again: %v", err)
	}
}
