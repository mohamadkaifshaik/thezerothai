// poll_vote_sweep.go is the daily step that removes expired userLikes.pollVotes entries from accounts that never come back (security L-2).
// It rides the daily-maintenance cron (no new Cloud Scheduler job: the free tier holds 3 per
// billing account) as a step before the trends refresh, under the same status rule: its outcome is for the logs, never the HTTP
// status. The trends step keeps its own window: the chain gets min(10 s, time left) and the sweep takes at most pollVoteSweepMax of
// it; a partial run resumes the next day.
//
// It is deliberately NOT behind FEATURE_POLLS or any flag: like the poll_votes eraser and export section, it handles documents that
// outlive the flag, and the retention promise must hold with the flag off. DEGRADED_MODE=readonly skips it (it only writes).
package apiserver

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

const (
	// pollVoteSweepMax bounds the sweep inside the maintenance request, so a slow sweep cannot starve the trends refresh.
	pollVoteSweepMax = 3 * time.Second
	pollVoteSweepOp  = "cron/daily-maintenance/poll-vote-sweep"
)

// pollVoteSweepStep runs engagement.PollVoteSweeper once per call.
type pollVoteSweepStep struct {
	sweeper  engagement.PollVoteSweeper
	ttl      time.Duration
	readOnly bool
	log      *slog.Logger
	now      func() time.Time
}

// Refresh implements trendsStep. It returns nil whatever happens and never panics out (the trends step must still run): a failure
// is logged as poll_vote_sweep_failed and reported to Error Reporting under its own op.
func (s pollVoteSweepStep) Refresh(ctx context.Context) error {
	if s.readOnly {
		s.log.InfoContext(ctx, "poll_vote_sweep", "outcome", "skipped_readonly")
		return nil
	}
	ctx, cancel := context.WithTimeout(ctx, pollVoteSweepMax)
	defer cancel()
	defer func() {
		if v := recover(); v != nil {
			mw.ReportError(ctx, s.log.With(logger.TraceAttrs(ctx)...), pollVoteSweepOp, logger.ScrubErr(panicError{v}))
		}
	}()
	res, err := s.sweeper.SweepPollVotes(ctx, s.now(), s.ttl)
	attrs := []any{
		"docs", res.Docs, "pruned", res.Pruned, "entries", res.Entries, "skipped", res.Skipped, "more", res.More,
	}
	if err != nil {
		s.log.ErrorContext(ctx, "poll_vote_sweep_failed", append(attrs, "error", logger.ScrubErr(err).Error())...)
		mw.ReportError(ctx, s.log.With(logger.TraceAttrs(ctx)...), pollVoteSweepOp, logger.ScrubErr(err))
		return nil
	}
	s.log.InfoContext(ctx, "poll_vote_sweep", append(attrs, "outcome", "ok")...)
	return nil
}

// stepChain runs its steps in order, whatever the ones before them returned, and returns every error joined. The
// maintenance wrapper drops that error, so a step reports its own failures or is wrapped in reportedStep.
type stepChain []trendsStep

// stepReserve is what a step leaves for each one after it, so a slow one never starves the last.
const stepReserve = 2 * time.Second

// Refresh implements trendsStep. Each step gets at most trendsStepMax of what is left, less stepReserve for each step
// after it. When that much is not left, the steps still to run share the rest evenly, so none starts already expired.
func (c stepChain) Refresh(ctx context.Context) error {
	var err error
	for i, s := range c {
		err = errors.Join(err, c.run(ctx, i, s))
	}
	return err
}

func (c stepChain) run(ctx context.Context, i int, s trendsStep) error {
	budget := trendsStepMax
	if deadline, ok := ctx.Deadline(); ok {
		left, after := time.Until(deadline), time.Duration(len(c)-1-i)
		budget = min(budget, max(left-after*stepReserve, left/(after+1)))
	}
	ctx, cancel := context.WithTimeout(ctx, budget)
	defer cancel()
	return s.Refresh(ctx)
}

// reportedStep logs and reports the error of a step that does neither itself. Without it such a step could fail on
// every run and leave no trace.
type reportedStep struct {
	op   string // the Error Reporting operation, "cron/daily-maintenance/<step>"
	step trendsStep
	log  *slog.Logger
}

// Refresh implements trendsStep.
func (s reportedStep) Refresh(ctx context.Context) error {
	err := s.step.Refresh(ctx)
	if err != nil {
		mw.ReportError(ctx, s.log.With(logger.TraceAttrs(ctx)...), s.op, logger.ScrubErr(err))
	}
	return err
}
