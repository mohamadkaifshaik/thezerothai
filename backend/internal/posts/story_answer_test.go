package posts

import (
	"context"
	"slices"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	storiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// fakeAnswers records what the service asks of the stories module.
type fakeAnswers struct {
	asked  []StoryAnswer
	refuse error
	steps  []string // "stage <post>", "join <post>"
}

func (f *fakeAnswers) PrepareAnswer(_ context.Context, a StoryAnswer) (StoryJoin, error) {
	f.asked = append(f.asked, a)
	if f.refuse != nil {
		return nil, f.refuse
	}
	return fakeJoin{f}, nil
}

type fakeJoin struct{ f *fakeAnswers }

func (j fakeJoin) Stage(_ store.Batch, postID string) error {
	j.f.steps = append(j.f.steps, "stage "+postID)
	return nil
}

func (j fakeJoin) Join(_ context.Context, postID string) {
	j.f.steps = append(j.f.steps, "join "+postID)
}

func answerInput(key string) CreateInput {
	return CreateInput{IdempotencyKey: key, Text: "Here is the full video", QuoteOfPostID: pidOther, QuotesEnabled: true,
		FullStoryReason: storiesv1.StoryReason_STORY_REASON_OLD_CLIP, FullStoryEnabled: true}
}

// A quote with a reason joins the quoted post's story: staged with the post, joined after it, once however often the
// request is repeated, and a repeat is never refused for what its first call did.
func TestCreate_FullStoryAnswer(t *testing.T) {
	e := newDeleteEnv()
	f := &fakeAnswers{}
	e.svc.SetStoryAnswers(f)
	p, err := e.create(answerInput(key1))
	if err != nil {
		t.Fatal(err)
	}
	if want := []string{"stage " + p.ID, "join " + p.ID}; !slices.Equal(f.steps, want) || p.Kind != KindQuote || p.QuoteOfID != pidOther {
		t.Fatalf("steps %v, want %v; post %+v", f.steps, want, p)
	}
	a := f.asked[0]
	if a.UserID != testUID || a.Original.ID != pidOther || a.Text != "Here is the full video" || a.Reason != storiesv1.StoryReason_STORY_REASON_OLD_CLIP || a.AuthorProtected {
		t.Fatalf("asked %+v", a)
	}
	f.refuse = apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "already").WithMeta("reason", "already_added")
	again, err := e.create(answerInput(key1))
	if err != nil || again.ID != p.ID || len(f.steps) != 2 {
		t.Fatalf("a replay: %v %v, steps %v", again, err, f.steps)
	}
	// The reason is part of the request.
	other := answerInput(key1)
	other.FullStoryReason = storiesv1.StoryReason_STORY_REASON_MISLEADING
	_, err = e.create(other)
	_ = wantAPIError(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED)

	// A new answer the stories module refuses creates nothing.
	before := e.repo.postsCount
	_, err = e.create(answerInput(key2))
	if ae := wantAPIError(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED); ae.Metadata["reason"] != "already_added" {
		t.Fatalf("refusal %+v", ae)
	}
	if e.repo.postsCount != before || len(f.steps) != 2 {
		t.Fatalf("a refused answer left a post: %d, steps %v", e.repo.postsCount, f.steps)
	}
}

func TestCreate_FullStoryAnswerShape(t *testing.T) {
	for name, c := range map[string]struct {
		change  func(*CreateInput)
		unwired bool
		code    connect.Code
		reason  commonv1.ErrorReason
	}{
		"flag off":       {change: func(in *CreateInput) { in.FullStoryEnabled = false }, code: connect.CodeFailedPrecondition, reason: commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED},
		"no seam":        {unwired: true, change: func(*CreateInput) {}, code: connect.CodeFailedPrecondition, reason: commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED},
		"no quote":       {change: func(in *CreateInput) { in.QuoteOfPostID = "" }, code: connect.CodeInvalidArgument, reason: commonv1.ErrorReason_ERROR_REASON_VALIDATION},
		"in a community": {change: func(in *CreateInput) { in.CommunityID, in.CommunitiesEnabled = pidMine, true }, code: connect.CodeInvalidArgument, reason: commonv1.ErrorReason_ERROR_REASON_VALIDATION},
	} {
		e := newDeleteEnv()
		f := &fakeAnswers{}
		if !c.unwired {
			e.svc.SetStoryAnswers(f)
		}
		e.svc.SetCommunityGate(&fakeGate{})
		in := answerInput(key1)
		c.change(&in)
		_, err := e.create(in)
		if err == nil {
			t.Errorf("%s: created", name)
			continue
		}
		_ = wantAPIError(t, err, c.code, c.reason)
		if len(f.asked) != 0 || e.repo.createCalls != 0 {
			t.Errorf("%s: read or wrote something", name)
		}
	}
	// The stories module hears that the account protects its posts, and an ordinary quote never asks it.
	e := newDeleteEnv()
	f := &fakeAnswers{}
	e.svc.SetStoryAnswers(f)
	pr := e.dir.profiles[testUID]
	pr.IsPrivate = true
	e.dir.profiles = map[string]identity.Profile{testUID: pr, "uid-bob": e.dir.profiles["uid-bob"], authorOf(e, pidOther): e.dir.profiles[authorOf(e, pidOther)]}
	if _, err := e.create(answerInput(key1)); err != nil || !f.asked[0].AuthorProtected {
		t.Fatalf("protected account: %v %+v", err, f.asked)
	}
	plain := answerInput(key2)
	plain.FullStoryReason = storiesv1.StoryReason_STORY_REASON_UNSPECIFIED
	if _, err := e.create(plain); err != nil || len(f.asked) != 1 {
		t.Fatalf("an ordinary quote: %v, asked %d times", err, len(f.asked))
	}
}

func authorOf(e *createEnv, postID string) string { return e.repo.docs[postID].AuthorID }
