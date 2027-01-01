// story_rewards_wiring.go composes contributor recognition (FEATURE_STORY_REWARDS, internal/stories rewards.go and
// reads.go): who may see an author's name, the milestone notification and the cron step that folds counted opens.
package apiserver

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"cloud.google.com/go/firestore"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// storyPeople adapts identity.Directory and the social graph to stories.People.
type storyPeople struct {
	dir   identity.Directory
	graph graph.Reader
	// blocks answers for a viewer blocked by more accounts than their snapshot holds (nil: such a viewer sees no names).
	blocks graph.BlockLookup
}

// Visible leaves out accounts that are not active and any block or mute between the two.
func (p storyPeople) Visible(ctx context.Context, viewer string, uids []string) (map[string]*commonv1.AuthorSnapshot, error) {
	snap, err := p.graph.Snapshot(ctx, viewer)
	if err != nil {
		return nil, fmt.Errorf("story people: snapshot: %w", err)
	}
	blockers := map[string]bool{}
	if snap.BlockedByOverflow {
		if p.blocks == nil {
			return map[string]*commonv1.AuthorSnapshot{}, nil
		}
		if blockers, err = p.blocks.BlockersAmong(ctx, viewer, uids); err != nil {
			return nil, fmt.Errorf("story people: blockers: %w", err)
		}
	}
	profiles, err := p.dir.GetProfiles(ctx, uids)
	if err != nil {
		return nil, fmt.Errorf("story people: profiles: %w", err)
	}
	out := make(map[string]*commonv1.AuthorSnapshot, len(uids))
	for _, uid := range uids {
		pr, ok := profiles[uid]
		if !ok || blockers[uid] || (uid != viewer && (snap.Blocked[uid] || snap.BlockedBy[uid] || snap.Muted[uid])) {
			continue
		}
		out[uid] = &commonv1.AuthorSnapshot{
			UserId: pr.UserID, Handle: pr.Handle, DisplayName: pr.DisplayName, AvatarUrl: pr.AvatarThumbURL,
			Verified: pr.Verified, SubscriptionVerified: pr.SubscriptionVerified, IsPrivate: pr.IsPrivate,
		}
	}
	return out, nil
}

// tellMilestone hands one milestone to notifications. The row id is deterministic, so a repeat adds nothing.
func tellMilestone(slot *emitterSlot) func(context.Context, stories.MilestoneWork) error {
	return func(ctx context.Context, w stories.MilestoneWork) error {
		return slot.emitErr(ctx, notifications.Event{
			Type: notifications.TypeStoryImpact, ActorID: w.UserID, RecipientIDs: []string{w.UserID},
			Milestone: w.Milestone, At: time.UnixMilli(w.AtMillis),
		})
	}
}

// milestoneOutboxHandler re-tells a milestone whose hand-off failed. A malformed payload is logged and dropped.
func milestoneOutboxHandler(slot *emitterSlot, log *slog.Logger) outbox.Handler {
	tell := tellMilestone(slot)
	return func(ctx context.Context, it outbox.Item) error {
		w, err := stories.DecodeMilestoneWork(it.Payload)
		if err != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		return logger.RedactErr(tell(ctx, w), w.UserID)
	}
}

// The fold rides the publish-scheduled tick (every 5 minutes, prod) and the hourly trends-refresh tick (the only job dev
// has), after the hot counters; /internal/cron/story-reads runs it alone. The settling of the notes no vote will settle
// (story_outcomes_wiring.go) goes first in the same step: people wait for it.
const (
	storyReadsCutoff        = 23 * time.Second
	storyReadsStepMax       = 4 * time.Second
	storyReadsStepMin       = time.Second
	storyReadsRouteDeadline = 25 * time.Second
	storyReadsOp            = "cron/story-reads"
)

// storyReadsStep settles the due notes, then runs one fold and writes its one `story_reads` line (counts only).
type storyReadsStep struct {
	settle func(ctx context.Context) error
	fold   func(ctx context.Context) (stories.ReadRollupResult, error)
	log    *slog.Logger
}

func newStoryReadsStep(client *firestore.Client, ob *outbox.Outbox, outcomes *stories.Outcomes, slot *emitterSlot, fl *flags.Registry, readOnly bool, log *slog.Logger) storyReadsStep {
	r := stories.ReadRollup{
		Client: client, Outbox: ob, Tell: tellMilestone(slot), ReadOnly: readOnly,
		Enabled: func(uid string) bool { return fl.Enabled(uid, stories.RewardsFlagName) },
		Off:     func() bool { return fl.GloballyOff(stories.RewardsFlagName) || fl.GloballyOff(stories.FlagName) },
	}
	return storyReadsStep{settle: newStorySettle(client, outcomes, fl, readOnly, log), fold: r.Run, log: log}
}

func (s storyReadsStep) run(ctx context.Context) (err error) {
	reporter := s.log.With(logger.TraceAttrs(ctx)...)
	defer func() {
		if v := recover(); v != nil {
			err = panicError{v}
			mw.ReportError(ctx, reporter, storyReadsOp, err)
		}
	}()
	// A failure is reported there and does not hold up the fold.
	var settleErr error
	if s.settle != nil {
		settleErr = s.settle(ctx)
	}
	started := time.Now()
	res, err := s.fold(ctx)
	attrs := append([]any{"stories", res.Stories, "opens", res.Opens, "credited", res.Credited, "milestones", res.Milestones,
		"more", res.More, "latency_ms", time.Since(started).Milliseconds()}, logger.TraceAttrs(ctx)...)
	if err != nil {
		s.log.WarnContext(ctx, "story_reads", append(attrs, "error", true)...)
		mw.ReportError(ctx, reporter, storyReadsOp, logger.ScrubErr(err))
		return err
	}
	s.log.InfoContext(ctx, "story_reads", attrs...)
	return settleErr
}

func withStoryReads(inner http.Handler, step storyReadsStep, projectID string, now func() time.Time) http.Handler {
	return withCronStep(inner, cronStepBudget{event: "story_reads", cutoff: storyReadsCutoff, max: storyReadsStepMax, min: storyReadsStepMin}, step.run, step.log, projectID, now)
}
