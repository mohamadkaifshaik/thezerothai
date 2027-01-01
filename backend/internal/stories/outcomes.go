package stories

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// What follows a note that was published or dismissed: the reposts and quotes made before it get the story on their
// embed, its author learns how it went, and the post's author that context now stands under the post. The work is staged
// in the transaction that moved the note, tried once the transaction committed, and left to the outbox sweep otherwise.

// OutcomeOutboxKind is the outbox kind of an outcome that was not followed up yet.
const OutcomeOutboxKind = "story_outcome"

// OutcomeWork is its payload.
type OutcomeWork struct {
	NodeID  string `json:"nodeId"`
	StoryID string `json:"storyId"`
	PostID  string `json:"postId"`
	// NoteAuthorID is the account the work is about; PostAuthorID is "" once that account is erased.
	NoteAuthorID string `json:"noteAuthorId"`
	PostAuthorID string `json:"postAuthorId,omitempty"`
	// Published is false for a note people did not find helpful.
	Published bool  `json:"published"`
	AtMillis  int64 `json:"atMillis"`
}

func (w OutcomeWork) validate() error {
	if !ids.ValidPostID(w.NodeID) || !ids.ValidPostID(w.StoryID) || !ids.ValidPostID(w.PostID) || !ids.ValidUID(w.NoteAuthorID) {
		return errors.New("stories: outcome work: invalid note, story, post or account")
	}
	return nil
}

func (w OutcomeWork) entry() (outbox.Entry, error) {
	if err := w.validate(); err != nil {
		return outbox.Entry{}, err
	}
	data, err := json.Marshal(w)
	if err != nil {
		return outbox.Entry{}, fmt.Errorf("stories: encode outcome work: %w", err)
	}
	// One item per note: a note published, withdrawn and dismissed within minutes is followed up once, as it ended.
	e := outbox.Entry{Kind: OutcomeOutboxKind, Key: w.NodeID, UID: w.NoteAuthorID, Payload: data}
	return e, e.Validate()
}

// DecodeOutcomeWork parses an outbox payload.
func DecodeOutcomeWork(data []byte) (OutcomeWork, error) {
	var w OutcomeWork
	if err := json.Unmarshal(data, &w); err != nil {
		return w, fmt.Errorf("stories: decode outcome work: %w", err)
	}
	return w, w.validate()
}

// stageOutcome stages the follow-up of a transition that published or dismissed n; nil for any other, without an
// outbox, and for a note whose author is gone.
func (r *firestoreRepo) stageOutcome(b store.Batch, n *nodeDoc, t transition, now time.Time) (*OutcomeWork, error) {
	if r.outbox == nil || n.AuthorID == "" || (t != transitionPromoted && t != transitionDismissed) {
		return nil, nil
	}
	w := OutcomeWork{NodeID: n.ID, StoryID: n.StoryID, PostID: n.PostID, NoteAuthorID: n.AuthorID, PostAuthorID: n.PostAuthorID,
		Published: t == transitionPromoted, AtMillis: now.UnixMilli()}
	e, err := w.entry()
	if err != nil {
		return nil, err
	}
	return &w, r.outbox.Stage(b, e)
}

// OutcomeNotice is one person to tell about an outcome.
type OutcomeNotice int

const (
	// NoticeContextOnPost tells the post's author that readers' context is shown under the post.
	NoticeContextOnPost OutcomeNotice = iota
	// NoticeNotePublished and NoticeNoteDeclined tell the note's author how it went.
	NoticeNotePublished
	NoticeNoteDeclined
)

// Outcomes follows outcomes up. Run is idempotent.
type Outcomes struct {
	Client *firestore.Client
	Outbox WorkOutbox
	// Links finds and marks the reposts and quotes (*posts.FirestoreRepo); one that cannot leaves them as they are.
	Links posts.StoryLinker
	// Tell hands one notification on. A repeat must add nothing.
	Tell func(ctx context.Context, to string, notice OutcomeNotice, w OutcomeWork) error
	// Enabled reports FEATURE_FULL_STORY for an account: one it is off for is told nothing.
	Enabled func(uid string) bool
}

// outcomeBudget bounds the try right after the commit: the vote that caused it waits for it.
const outcomeBudget = 3 * time.Second

// now tries w once and leaves a failure to the sweep. A nil o or w does nothing.
func (o *Outcomes) now(ctx context.Context, w *OutcomeWork) {
	if o == nil || w == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), outcomeBudget)
	defer cancel()
	if err := o.Run(ctx, *w); err != nil {
		logger.SetRequestField(ctx, "story_outcome_deferred", true)
		return
	}
	if e, err := w.entry(); err == nil {
		_ = o.Outbox.Done(ctx, e) // the sweep would only repeat it
	}
}

// Run follows w up.
func (o *Outcomes) Run(ctx context.Context, w OutcomeWork) error {
	if w.Published {
		if _, err := markCopies(ctx, o.Client, o.Links, w.PostID, w.StoryID); err != nil {
			return err
		}
	}
	tell := func(to string, notice OutcomeNotice) error {
		if to == "" || (o.Enabled != nil && !o.Enabled(to)) {
			return nil
		}
		return o.Tell(ctx, to, notice, w)
	}
	if !w.Published {
		return tell(w.NoteAuthorID, NoticeNoteDeclined)
	}
	if err := tell(w.NoteAuthorID, NoticeNotePublished); err != nil {
		return err
	}
	if w.PostAuthorID == w.NoteAuthorID {
		return nil
	}
	return tell(w.PostAuthorID, NoticeContextOnPost)
}

// markCopies gives the reposts and quotes of postID the story on their embed (storyCopies), in batches: a copy is frozen
// when it is made, and context usually comes later.
func markCopies(ctx context.Context, client *firestore.Client, links posts.StoryLinker, postID, storyID string) (int, error) {
	copies, ok := links.(storyCopies)
	if !ok {
		return 0, nil
	}
	ids, err := copies.RepostAndQuoteIDs(ctx, postID)
	if err != nil {
		return 0, fmt.Errorf("stories: find copies: %w", err)
	}
	n := 0
	for chunk := range slices.Chunk(ids, 400) {
		b := store.NewFirestoreBatch(client)
		for _, id := range chunk {
			copies.StageEmbeddedStory(b, id, storyID)
		}
		if err := b.Commit(ctx); err != nil {
			return n, fmt.Errorf("stories: mark copies: %w", err)
		}
		if c, ok := links.(interface{ ForgetPosts(ids ...string) }); ok {
			c.ForgetPosts(chunk...) // this instance's cache; another's forgets them within its TTL
		}
		n += len(chunk)
	}
	return n, nil
}
