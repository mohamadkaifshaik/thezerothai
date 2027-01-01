// engagement_wiring.go composes the engagement module: its lifecycle registration, its
// notification adapter and the composite post_delete job handler. Consumer-side adapters live here
// (the BlockChecker pattern): engagement imports posts' seams only, never media or notifications.
package apiserver

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// engagementNotifier implements engagement.Events: a like notifies the post's author, a repost the original's
// author. Self-actions are never announced. Replays never reach it (engagement
// calls it only for effects that were written).
type engagementNotifier struct {
	slot *emitterSlot
	// retry stages a notice whose publish failed in the outbox (E-03). Nil keeps the old best effort.
	retry *engagementNoticeRetry
}

var _ engagement.Events = engagementNotifier{}

func (n engagementNotifier) Liked(ctx context.Context, actorUID string, post *posts.Post, at time.Time) {
	if post == nil || post.AuthorID == actorUID {
		return
	}
	n.notify(ctx, notifications.Event{
		Type: notifications.TypeLike, ActorID: actorUID, RecipientIDs: []string{post.AuthorID}, PostID: post.ID, At: at,
	})
}

func (n engagementNotifier) Reposted(ctx context.Context, actorUID string, original *posts.Post, _ string, at time.Time) {
	if original == nil || original.AuthorID == actorUID {
		return
	}
	n.notify(ctx, notifications.Event{
		Type: notifications.TypeRepost, ActorID: actorUID, RecipientIDs: []string{original.AuthorID}, PostID: original.ID, At: at,
	})
}

// notify emits e; a failed emit (already logged by the emitter) is staged for the outbox sweep, never returned.
func (n engagementNotifier) notify(ctx context.Context, e notifications.Event) {
	if err := n.slot.emitErr(ctx, e); err != nil {
		n.retry.stage(ctx, e)
	}
}

// jobHandler is the shape identity.JobHandler has (kept local: it is one method of someone else's package).
type jobHandler interface {
	Handle(ctx context.Context, data []byte) (string, error)
}

// postDeleteChain is the composite post_delete handler: the media step (a message without
// images is a noop), the engagement step, the identity pin step (it writes only when the deleted post was the
// author's pin), then the articles step (it writes only when the deleted post was an article's root, so the
// library keeps no orphan published body). All steps always run, so a failure of one never leaves
// the others' work undone for a delivery; any error nacks the message and every step is idempotent. articles may be
// nil (tests that predate it).
type postDeleteChain struct {
	rankings jobHandler
	media    jobHandler
	eng      jobHandler
	pins     jobHandler
	articles jobHandler
	// counters finishes a deleted reply's or quote's pending replyCount or quoteCount release (posts.CounterReleaseJobs).
	counters jobHandler
	// stories takes the note out of the Full Story that the deleted post was (storyAnswerDeleteJob).
	stories jobHandler
}

func (c postDeleteChain) Handle(ctx context.Context, data []byte) (string, error) {
	mo, merr := c.media.Handle(ctx, data)
	eo, eerr := c.eng.Handle(ctx, data)
	po, perr := c.pins.Handle(ctx, data)
	var ao string
	var aerr error
	if c.articles != nil {
		ao, aerr = c.articles.Handle(ctx, data)
	}
	var co string
	var cerr error
	if c.counters != nil {
		co, cerr = c.counters.Handle(ctx, data)
	}
	var rerr error
	if c.rankings != nil {
		_, rerr = c.rankings.Handle(ctx, data)
	}
	var so string
	var serr error
	if c.stories != nil {
		so, serr = c.stories.Handle(ctx, data)
	}
	if err := errors.Join(merr, eerr, perr, aerr, cerr, rerr, serr); err != nil {
		return "", err
	}
	out := mo + "+" + eo
	if mo == "noop" {
		out = eo
	}
	// Only a cleared pin is news: the other pin outcomes (noop, refused, dropped) repeat what the media and engagement
	// steps already report for the same message.
	if po == "pin_cleared" {
		out += "+" + po
	}
	// Likewise only a deleted article is news.
	if ao == "article_deleted" {
		out += "+" + ao
	}
	// A Full Story that lost an answer is, too.
	if so == storyAnswerRemoved {
		out += "+" + so
	}
	// And only a release the inline attempt left behind.
	if co == "counts_released" {
		out += "+" + co
	}
	return out, nil
}
