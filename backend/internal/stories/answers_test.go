package stories

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	sv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const answerPost = "1000000000000000021"

// memBox is the outbox of a test.
type memBox struct {
	staged map[string]outbox.Entry
	done   []string
}

func (b *memBox) Stage(_ store.Batch, e outbox.Entry) error {
	b.staged[e.Key] = e
	return nil
}

func (b *memBox) Done(_ context.Context, e outbox.Entry) error {
	b.done = append(b.done, e.Key)
	return nil
}

func answerServer(t *testing.T) (*Server, *memRepo, *memBox) {
	t.Helper()
	s, repo := newTestServer(t)
	box := &memBox{staged: map[string]outbox.Entry{}}
	s.answers = box
	s.hasher = NewVoteHasher([]byte("test-secret"), 0)
	repo.posts[postA].text, repo.posts[postA].author = "The bridge is down! https://clicks.example.net/bridge", "u9"
	return s, repo, box
}

// publish is CreatePost as posts runs it: prepared, staged with the post, joined after it.
func publish(t *testing.T, s *Server, repo *memRepo, uid, id, text string, why sv.StoryReason) error {
	t.Helper()
	h := http.Header{}
	h.Set("X-Forwarded-For", "203.0.113.20")
	join, err := s.PrepareAnswer(context.Background(), posts.StoryAnswer{UserID: uid, Text: text, Reason: why, Header: h,
		Original: &posts.Post{ID: postA, AuthorID: "u9", Kind: posts.KindPost}})
	if err != nil {
		return err
	}
	repo.posts[id] = &memPost{kind: posts.KindQuote, author: uid, text: text, quoteOf: postA}
	if err = join.Stage(nil, id); err != nil {
		t.Fatal(err)
	}
	join.Join(context.Background(), id)
	return nil
}

func answerOf(repo *memRepo, postID string) *nodeDoc {
	for _, n := range repo.byNode {
		if n.AnswerPostID == postID {
			return n
		}
	}
	return nil
}

// A post that answers becomes one note of the story: rated like any other, and shown as the post, never as its words.
func TestAnswerJoinsTheStory(t *testing.T) {
	s, repo, box := answerServer(t)
	text := "Here is the full 2019 video. You can see the repair crew. https://news.example.org/2019/bridge"
	if err := publish(t, s, repo, "u1", answerPost, text, sv.StoryReason_STORY_REASON_OLD_CLIP); err != nil {
		t.Fatal(err)
	}
	n := answerOf(repo, answerPost)
	if n == nil || n.AuthorID != "u1" || n.PostID != postA || n.PostAuthorID != "u9" || n.Status != nodePending || n.Phase != phaseBefore ||
		n.Reason != whyOldClip || !n.ShowAuthor || n.SourceURL != "https://news.example.org/2019/bridge" || len(n.AuthorNetwork) != 64 || n.Summary != text {
		t.Fatalf("note = %+v", n)
	}
	if _, ok := box.staged[answerPost]; !ok || len(box.done) != 1 || repo.posts[postA].storyID != n.StoryID {
		t.Fatalf("staged %v done %v story %q", box.staged, box.done, repo.posts[postA].storyID)
	}
	// A second run, as the sweep makes, adds nothing.
	w, err := DecodeAnswerWork(box.staged[answerPost].Payload)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(box.staged[answerPost].Payload), "repair crew") {
		t.Fatal("the outbox keeps the post's words")
	}
	if err = s.JoinAnswer(context.Background(), w); err != nil || len(repo.byNode) != 1 {
		t.Fatalf("second run: %v, %d notes", err, len(repo.byNode))
	}

	// Raters get the post; its author's own copy keeps the words.
	seen := getStory(t, s, "u2", n.StoryID).Pending[0]
	if seen.AnswerPostId != answerPost || seen.Summary != "" || seen.Author != nil {
		t.Fatalf("a rater sees %v", seen)
	}
	if own := getStory(t, s, "u1", n.StoryID).Pending[0]; own.Summary != text || !own.AuthoredByViewer {
		t.Fatalf("its author sees %v", own)
	}
	s.hasher = nil // these ratings name no device
	rate(t, s, n.ID, PromoteMinHelpful)
	lead := summaryToWire(repo.stories[n.StoryID]).LeadNote
	if lead.GetAnswerPostId() != answerPost || lead.Summary != "" || lead.Reason != sv.StoryReason_STORY_REASON_OLD_CLIP || lead.SourceDomain != "example.org" {
		t.Fatalf("under the post: %v", lead)
	}
}

// One answer an account, beside its notes. A written note does not take an answer's place, nor the other way round.
func TestOneAnswerPerAccount(t *testing.T) {
	s, repo, _ := answerServer(t)
	mustAdd(t, s, "u1", quick(postA, sv.StoryReason_STORY_REASON_MISLEADING, sv.StoryPhase_STORY_PHASE_BEFORE, 1))
	const why = sv.StoryReason_STORY_REASON_MISLEADING
	if err := publish(t, s, repo, "u1", answerPost, "This is not what happened there.", why); err != nil {
		t.Fatalf("an answer beside a note: %v", err)
	}
	for _, reason := range []sv.StoryReason{why, sv.StoryReason_STORY_REASON_LATER_UPDATE} {
		if err := publish(t, s, repo, "u1", "1000000000000000022", "This is not what happened there either.", reason); !hasReason(err, reasonAlreadyAdded) {
			t.Fatalf("a second answer (%v): %v", reason, err)
		}
	}
	if err := publish(t, s, repo, "u2", "1000000000000000023", "I was there, and the bridge stands.", why); err != nil {
		t.Fatalf("somebody else's answer: %v", err)
	}
	if got := repo.stories[repo.posts[postA].storyID].NodeCount; got != 3 {
		t.Fatalf("%d notes, want 3", got)
	}
}

// What could not join is refused while nothing is written yet.
func TestPrepareAnswerRefuses(t *testing.T) {
	s, repo, box := answerServer(t)
	ask := func(a posts.StoryAnswer) error {
		t.Helper()
		if a.UserID == "" {
			a.UserID = "u1"
		}
		if a.Text == "" {
			a.Text = "This is not what happened there."
		}
		if a.Reason == 0 {
			a.Reason = sv.StoryReason_STORY_REASON_SCAM_OR_FAKE
		}
		a.Original = &posts.Post{ID: postA, AuthorID: "u9"}
		_, err := s.PrepareAnswer(context.Background(), a)
		return err
	}
	if err := ask(posts.StoryAnswer{Text: "  too   short  "}); !hasReason(err, "text") {
		t.Errorf("a short text: %v", err)
	}
	if err := ask(posts.StoryAnswer{Reason: sv.StoryReason(99)}); !hasReason(err, "full_story_reason") {
		t.Errorf("an unknown reason: %v", err)
	}
	if err := ask(posts.StoryAnswer{AuthorProtected: true}); !hasReason(err, reasonAnswerProtected) {
		t.Errorf("a protected account: %v", err)
	}
	if err := ask(posts.StoryAnswer{UserID: "newbie"}); !hasReason(err, reasonAccountTooNew) {
		t.Errorf("a day-old account: %v", err)
	}
	repo.stories["1500000000000000001"] = &storyDoc{ID: "1500000000000000001", Status: storyScam}
	repo.posts[postA].storyID = "1500000000000000001"
	if err := ask(posts.StoryAnswer{}); !hasReason(err, reasonStoryLocked) {
		t.Errorf("a scam warning: %v", err)
	}
	if len(repo.byNode) != 0 || len(box.staged) != 0 {
		t.Errorf("a refusal wrote %d notes and %d outbox items", len(repo.byNode), len(box.staged))
	}
}

// A post that is gone, or no longer what was prepared, joins nothing and is not tried again.
func TestJoinAnswerDropsWhatCannotJoin(t *testing.T) {
	s, repo, _ := answerServer(t)
	w := AnswerWork{AnswerID: answerPost, UserID: "u1", PostID: postA, PostAuthorID: "u9", Reason: whyMisleading,
		NodeID: "3000000000000000901", StoryID: "3000000000000000902", AtMillis: t0.UnixMilli()}
	for name, p := range map[string]*memPost{
		"deleted":            nil,
		"someone else's":     {kind: posts.KindQuote, author: "u2", text: "This is not what happened.", quoteOf: postA},
		"a quote of another": {kind: posts.KindQuote, author: "u1", text: "This is not what happened.", quoteOf: postB},
		"not a quote":        {kind: posts.KindPost, author: "u1", text: "This is not what happened."},
	} {
		delete(repo.posts, answerPost)
		if p != nil {
			repo.posts[answerPost] = p
		}
		if err := s.JoinAnswer(context.Background(), w); err != nil || len(repo.byNode) != 0 {
			t.Errorf("%s: %v, %d notes", name, err, len(repo.byNode))
		}
	}
	if _, err := DecodeAnswerWork([]byte(`{"answerId":"x"}`)); err == nil {
		t.Error("a malformed payload was decoded")
	}
}

// Its first web link is an answer's source, when it is one.
func TestAnswerSource(t *testing.T) {
	s, _, _ := answerServer(t)
	s.domains = fakeDomains{"fresh.example": t0.Add(-24 * time.Hour)}
	const original = "The bridge is down! https://clicks.example.net/bridge"
	for text, want := range map[string]string{
		"No link here at all":                                             "",
		"See https://news.example.org/a.":                                 "https://news.example.org/a",
		"Mine: https://dzeroth.com/post/1 and https://news.example.org/a": "https://news.example.org/a",
		"The same site https://www.example.net/proof":                     "",
		"A new site https://fresh.example/x":                              "",
		"A short link https://bit.ly/x and https://news.example.org/a":    "",
	} {
		if got, err := s.answerSource(context.Background(), text, original); err != nil || got != want {
			t.Errorf("%q: %q %v, want %q", text, got, err, want)
		}
	}
	s.scam = brokenScams{}
	if _, err := s.answerSource(context.Background(), "See https://news.example.org/a", original); connect.CodeOf(err) == 0 || err == nil {
		t.Errorf("a failed scam check must be tried again: %v", err)
	}
}

type brokenScams struct{}

func (brokenScams) MatchScam(context.Context, []string) (string, error) {
	return "", errors.New("firestore down")
}

func TestExcerpt(t *testing.T) {
	if got := excerpt("  two\n\nlines\tand  more "); got != "two lines and more" {
		t.Errorf("excerpt = %q", got)
	}
	long := excerpt(strings.Repeat("é ", 400))
	if _, err := validateSummary(long); err != nil || !strings.HasSuffix(long, "…") {
		t.Errorf("a long text: %q %v", long, err)
	}
}

// The list of notes to rate leaves out an answer its reader may not see.
func TestNotesToRateSkipAnswersOutOfSight(t *testing.T) {
	s, repo, _ := answerServer(t)
	if err := publish(t, s, repo, "u1", answerPost, "This is not what happened there.", sv.StoryReason_STORY_REASON_MISLEADING); err != nil {
		t.Fatal(err)
	}
	if got := notesToRate(t, s, as("u2"), 0, ""); len(got.Notes) != 1 || got.Notes[0].Node.AnswerPostId != answerPost || got.Notes[0].PostId != postA {
		t.Fatalf("notes = %v", got)
	}
	s.audience = fakeAudience{repo: repo, hidden: map[string]bool{"u2|" + answerPost: true}}
	if got := notesToRate(t, s, as("u2"), 0, ""); len(got.Notes) != 0 {
		t.Fatalf("an answer by someone who blocks the reader: %v", got)
	}
}
