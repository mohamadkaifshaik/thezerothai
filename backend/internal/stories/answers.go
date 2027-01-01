package stories

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// An answer is a note that is a post: a quote its author published as the full story of the post it quotes, with photos
// or a video and under their own name (CreatePostRequest.full_story_reason). It is rated, published and taken down like
// any other note. Posts owns the post and creates it; the note is added once it is committed, by JoinAnswer.

// AnswerOutboxKind is the outbox kind of an answer that has not joined its story yet.
const AnswerOutboxKind = "story_answer"

// rpcAnswer names the idempotency records of JoinAnswer: one note per post, however often it runs.
const rpcAnswer = "dzeroth.stories.v1/Answer"

// AnswerWork is its payload: ids only, the words are read from the post.
type AnswerWork struct {
	AnswerID     string `json:"answerId"`
	UserID       string `json:"userId"`
	PostID       string `json:"postId"`
	PostAuthorID string `json:"postAuthorId"`
	Reason       string `json:"reason"`
	// NodeID and StoryID are drawn when the answer is checked; StoryID is used only if the post has no story yet.
	NodeID  string `json:"nodeId"`
	StoryID string `json:"storyId"`
	// Network is nodeDoc.AuthorNetwork.
	Network  string `json:"network,omitempty"`
	AtMillis int64  `json:"atMillis"`
}

func (w AnswerWork) validate() error {
	for _, id := range []string{w.AnswerID, w.PostID, w.NodeID, w.StoryID} {
		if !ids.ValidPostID(id) {
			return errors.New("stories: answer work: invalid post, note or story")
		}
	}
	if !ids.ValidUID(w.UserID) || titleOf(w.Reason) == "" {
		return errors.New("stories: answer work: invalid account or reason")
	}
	return nil
}

func (w AnswerWork) entry() (outbox.Entry, error) {
	if err := w.validate(); err != nil {
		return outbox.Entry{}, err
	}
	data, err := json.Marshal(w)
	if err != nil {
		return outbox.Entry{}, fmt.Errorf("stories: encode answer work: %w", err)
	}
	e := outbox.Entry{Kind: AnswerOutboxKind, Key: w.AnswerID, UID: w.UserID, Payload: data}
	return e, e.Validate()
}

// DecodeAnswerWork parses an outbox payload.
func DecodeAnswerWork(data []byte) (AnswerWork, error) {
	var w AnswerWork
	if err := json.Unmarshal(data, &w); err != nil {
		return w, fmt.Errorf("stories: decode answer work: %w", err)
	}
	return w, w.validate()
}

// input is the AddStoryNode of the answer, without its words.
func (w AnswerWork) input() addInput {
	phase, typ := placeOf(w.Reason)
	return addInput{
		UID: w.UserID, PostID: w.PostID, PostAuthorID: w.PostAuthorID, Phase: phase, Type: typ, Reason: w.Reason,
		ShowAuthor: true, Answer: true, AnswerPostID: w.AnswerID, AuthorNetwork: w.Network,
		NewStoryID: w.StoryID, NewNodeID: w.NodeID, Now: time.UnixMilli(w.AtMillis).UTC(),
		IdemKey: idempotency.Key(w.UserID, rpcAnswer, w.AnswerID), RequestHash: idempotency.HashRequest("answer=" + w.AnswerID + "|reason=" + w.Reason),
	}
}

// placeOf is where a note added for reason goes and what a story started with it is, as the app's form files them.
func placeOf(reason string) (phase, typ string) {
	switch reason {
	case whyOldClip:
		return phaseBefore, typeEvent
	case whyMisleading, whyEditedOrAI:
		return phaseBefore, typeClaim
	case whyScamOrFake:
		return phaseAfter, typeClaim
	}
	return phaseAfter, typeEvent
}

// excerpt is the note's text: the start of the post's, on one line.
func excerpt(text string) string {
	line := strings.Join(strings.Fields(text), " ")
	if utf8.RuneCountInString(line) <= MaxSummaryRunes {
		return line
	}
	return strings.TrimSpace(string([]rune(line)[:MaxSummaryRunes-1])) + "…"
}

// PrepareAnswer implements posts.StoryAnswers. It applies every rule of AddStoryNode to the answer, on the state as it is.
func (s *Server) PrepareAnswer(ctx context.Context, a posts.StoryAnswer) (posts.StoryJoin, error) {
	reason, err := reasonFromWire(a.Reason)
	if err != nil || reason == "" {
		return nil, apierr.Validation("full_story_reason", "pick what is wrong with the post")
	}
	if utf8.RuneCountInString(excerpt(a.Text)) < MinSummaryRunes {
		return nil, apierr.Validation("text", "say what is wrong in at least 15 characters")
	}
	if a.AuthorProtected {
		return nil, precondition(reasonAnswerProtected, "your posts are protected, so readers could not see this one")
	}
	if err = s.gate(ctx, a.UserID); err != nil {
		return nil, err
	}
	w := AnswerWork{
		UserID: a.UserID, PostID: a.Original.ID, PostAuthorID: a.Original.AuthorID, Reason: reason,
		NodeID: s.ids.Generate(), StoryID: s.ids.Generate(), AtMillis: s.now().UnixMilli(),
	}
	w.Network = s.hasher.subnet(w.NodeID, a.Header)
	in := w.input()
	in.DryRun = true
	if _, err = s.repo.add(ctx, in); err != nil {
		return nil, err
	}
	return answerJoin{s: s, w: w}, nil
}

// answerJoin implements posts.StoryJoin.
type answerJoin struct {
	s *Server
	w AnswerWork
}

func (j answerJoin) Stage(b store.Batch, postID string) error {
	j.w.AnswerID = postID
	e, err := j.w.entry()
	if err != nil || j.s.answers == nil {
		return err
	}
	return j.s.answers.Stage(b, e)
}

// answerBudget bounds the try right after the commit: the author's request waits for it.
const answerBudget = 5 * time.Second

func (j answerJoin) Join(ctx context.Context, postID string) {
	j.w.AnswerID = postID
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), answerBudget)
	defer cancel()
	if err := j.s.JoinAnswer(ctx, j.w); err != nil {
		logger.SetRequestField(ctx, "story_answer_deferred", true)
		return
	}
	if e, err := j.w.entry(); err == nil && j.s.answers != nil {
		_ = j.s.answers.Done(ctx, e) // the sweep would only repeat it
	}
}

// JoinAnswer adds the note of w's post. It is idempotent. An error is worth another try; an answer that cannot join any
// more (the post is gone, the story was closed meanwhile) is none: the post stays what it is, a quote.
func (s *Server) JoinAnswer(ctx context.Context, w AnswerWork) error {
	p, err := s.visible(ctx, w.UserID, w.AnswerID)
	if err != nil {
		return logger.RedactErr(fmt.Errorf("stories: answer: get post: %w", err), w.UserID)
	}
	if p == nil || p.AuthorID != w.UserID || p.Kind != posts.KindQuote || p.QuoteOfID != w.PostID {
		logger.SetRequestField(ctx, "story_answer_joined", false)
		return nil
	}
	in := w.input()
	in.Summary = excerpt(p.Text)
	original := ""
	if p.Embedded != nil {
		original = p.Embedded.Text
	}
	if in.SourceURL, err = s.answerSource(ctx, p.Text, original); err != nil {
		return err
	}
	_, err = s.repo.add(ctx, in)
	var refused *apierr.Error
	if errors.As(err, &refused) && refused.Code != connect.CodeUnavailable {
		logger.SetRequestField(ctx, "story_answer_joined", false)
		return nil
	}
	if err == nil {
		logger.SetRequestField(ctx, "story_answer_joined", true)
	}
	return err
}

// ownDomains are not evidence: a link to another post here leads to what somebody says.
var ownDomains = map[string]bool{"dzeroth.com": true, "dzeroth.app": true}

// answerSource is the first web link of an answer as its source, "" when it has none or the link fails a source check:
// the post is already written, so a bad link makes it a note without one, never an error.
func (s *Server) answerSource(ctx context.Context, text, original string) (string, error) {
	for _, l := range posts.ExtractLinks(text) {
		if ownDomains[RootDomain(l)] {
			continue
		}
		link, err := validateSourceURL(l)
		if err == nil {
			link, err = s.resolveSource(ctx, link)
		}
		if err == nil {
			err = s.checkSource(ctx, link, original)
		}
		if err != nil && apierr.ToConnect(err).Code() == connect.CodeUnavailable {
			return "", err
		}
		if err != nil {
			return "", nil
		}
		return link, nil
	}
	return "", nil
}

// AnswerDeleted takes the note of a post that was deleted or taken down out of its story, with its ratings: it loses its context points and
// does not count against its author. It answers how many notes it took out (0 or 1).
func (l *Lifecycle) AnswerDeleted(ctx context.Context, postID string) (int, error) {
	docs, err := l.client.Collection(nodesCollection).Where("answerPostId", "==", postID).Limit(2).Documents(ctx).GetAll()
	if err != nil {
		return 0, fmt.Errorf("stories: find the note of a removed post: %w", err)
	}
	r, op := &firestoreRepo{client: l.client}, &Operator{client: l.client, now: l.now}
	for _, d := range docs {
		if _, err := op.rejectNode(ctx, r, d.Ref.ID); err != nil {
			return 0, err
		}
		if err := l.deleteNode(ctx, r, d.Ref.ID, l.now().UTC()); err != nil {
			return 0, err
		}
	}
	return len(docs), nil
}

var _ posts.StoryAnswers = (*Server)(nil)
