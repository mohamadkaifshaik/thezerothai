// story_outcomes_wiring.go composes what follows a Full Story note that ratings published or dismissed
// (internal/stories outcomes.go) and the cron step that settles the notes no vote will settle (settler.go).
package apiserver

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	validids "github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// storyNoticeTypes is the notification of each notice.
var storyNoticeTypes = map[stories.OutcomeNotice]notifications.Type{
	stories.NoticeContextOnPost: notifications.TypeStoryContextOnPost,
	stories.NoticeNotePublished: notifications.TypeStoryNotePublished,
	stories.NoticeNoteDeclined:  notifications.TypeStoryNoteDeclined,
}

// newStoryOutcomes follows outcomes up: the copies of the post get the story, and the two authors are told. Row ids are
// deterministic, so a repeat tells nobody twice.
func newStoryOutcomes(client *firestore.Client, ob *outbox.Outbox, links posts.StoryLinker, slot *emitterSlot, fl *flags.Registry) *stories.Outcomes {
	return &stories.Outcomes{
		Client: client, Outbox: ob, Links: links,
		Enabled: func(uid string) bool { return fl.Enabled(uid, stories.FlagName) },
		Tell: func(ctx context.Context, to string, notice stories.OutcomeNotice, w stories.OutcomeWork) error {
			t, ok := storyNoticeTypes[notice]
			if !ok {
				return fmt.Errorf("story outcome: unknown notice %d", notice)
			}
			ev := notifications.Event{Type: t, ActorID: to, RecipientIDs: []string{to}, PostID: w.PostID, At: time.UnixMilli(w.AtMillis)}
			if notice != stories.NoticeContextOnPost {
				ev.NoteID = w.NodeID
			}
			return slot.emitErr(ctx, ev)
		},
	}
}

// storyOutcomeOutboxHandler follows up an outcome whose first try failed. A malformed payload is logged and dropped.
func storyOutcomeOutboxHandler(o *stories.Outcomes, log *slog.Logger) outbox.Handler {
	return func(ctx context.Context, it outbox.Item) error {
		w, err := stories.DecodeOutcomeWork(it.Payload)
		if err != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		return logger.RedactErr(o.Run(ctx, w), w.NoteAuthorID, w.PostAuthorID)
	}
}

// storyAnswerOutboxHandler joins an answer whose first try was cut short. A malformed payload is logged and dropped.
func storyAnswerOutboxHandler(join func(context.Context, stories.AnswerWork) error, log *slog.Logger) outbox.Handler {
	return func(ctx context.Context, it outbox.Item) error {
		w, err := stories.DecodeAnswerWork(it.Payload)
		if err != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		return logger.RedactErr(join(ctx, w), w.UserID, w.PostAuthorID)
	}
}

// storyAnswerRemoved is the outcome of a post_delete job whose post was an answer.
const storyAnswerRemoved = "story_answer_removed"

// storyAnswerDeleteJob is the Full Story step of the post_delete job. Like the other steps it checks that the post is gone
// before it touches anything.
type storyAnswerDeleteJob struct {
	lifecycle *stories.Lifecycle
	gone      postGone
}

func (j storyAnswerDeleteJob) Handle(ctx context.Context, data []byte) (string, error) {
	var msg media.PostDeleteMessage
	if json.Unmarshal(data, &msg) != nil || msg.Kind != media.JobKindPostDelete || !validids.ValidPostID(msg.PostID) {
		return "dropped:invalid_message", nil
	}
	if gone, err := j.gone.PostGone(ctx, msg.PostID); err != nil || !gone {
		return "noop", err
	}
	n, err := j.lifecycle.AnswerDeleted(ctx, msg.PostID)
	if err != nil {
		return "", logger.RedactErr(err, msg.UID)
	}
	if n == 0 {
		return "noop", nil
	}
	return storyAnswerRemoved, nil
}

const storySettleOp = "cron/story-settle"

// newStorySettle is the settler as a step: one `story_settle` line (counts only) whenever it did something or failed.
func newStorySettle(client *firestore.Client, o *stories.Outcomes, fl *flags.Registry, readOnly bool, log *slog.Logger) func(context.Context) error {
	s := stories.Settler{Client: client, Outcomes: o, ReadOnly: readOnly, Off: func() bool { return fl.GloballyOff(stories.FlagName) }}
	return func(ctx context.Context) error {
		res, err := s.Run(ctx)
		attrs := append([]any{"published", res.Published, "dismissed", res.Dismissed, "released", res.Released}, logger.TraceAttrs(ctx)...)
		switch {
		case err != nil:
			log.WarnContext(ctx, "story_settle", append(attrs, "error", true)...)
			mw.ReportError(ctx, log.With(logger.TraceAttrs(ctx)...), storySettleOp, logger.ScrubErr(err))
		case res != (stories.SettlerResult{}):
			log.InfoContext(ctx, "story_settle", attrs...)
		}
		return err
	}
}
