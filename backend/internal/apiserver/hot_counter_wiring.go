// hot_counter_wiring.go composes the hot social counters (pkg/platform/hotcount): follower, member and list-follower counts
// of very popular accounts, communities and lists, and the cron step that folds their pending changes back.
package apiserver

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/lists"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// The fold rides the publish-scheduled tick (every 5 minutes, prod only) before the view rollup, and the hourly
// trends-refresh tick (dev and prod) before the ciphertext sweep. Both leave the steps after it at least the last 5 of the
// 28 s they share.
const (
	hotCounterCutoff  = 23 * time.Second
	hotCounterStepMax = 5 * time.Second
	hotCounterStepMin = time.Second
	hotCounterOp      = "cron/hot-counter-fold"
)

// hotFamilies are the counters the fold knows. A family that writes pending documents must be here, or they never fold.
var hotFamilies = []hotcount.Family{identity.FollowersFamily, communities.MembersFamily, lists.FollowersFamily}

// knownFollowers is the follower count of uid in the profile cache's view, 0 when it cannot be read (the plain path).
func knownFollowers(dir identity.Directory) func(context.Context, string) int64 {
	return func(ctx context.Context, uid string) int64 {
		got, err := dir.GetProfiles(ctx, []string{uid})
		if err != nil {
			return 0
		}
		return got[uid].FollowersCount
	}
}

// hotCounterStep folds the pending changes and writes its one `hot_counter_fold` line (counts only), plus an Error Reporting
// entry for a failure or a panic. It runs whatever the threshold is, so turning it off strands nothing.
type hotCounterStep struct {
	fold     func(ctx context.Context) (hotcount.Result, error)
	readOnly bool
	log      *slog.Logger
}

func newHotCounterStep(client *firestore.Client, readOnly bool, log *slog.Logger) hotCounterStep {
	return hotCounterStep{readOnly: readOnly, log: log, fold: func(ctx context.Context) (hotcount.Result, error) {
		return hotcount.Fold(ctx, client, hotFamilies...)
	}}
}

func (s hotCounterStep) run(ctx context.Context) (err error) {
	if s.readOnly {
		return nil
	}
	reporter := s.log.With(logger.TraceAttrs(ctx)...)
	defer func() {
		if v := recover(); v != nil {
			err = panicError{v}
			mw.ReportError(ctx, reporter, hotCounterOp, err)
		}
	}()
	started := time.Now()
	res, err := s.fold(ctx)
	attrs := append([]any{"folded", res.Folded, "gone", res.Gone, "contended", res.Contended, "more", res.More,
		"latency_ms", time.Since(started).Milliseconds()}, logger.TraceAttrs(ctx)...)
	if err != nil {
		s.log.WarnContext(ctx, "hot_counter_fold", append(attrs, "error", true)...)
		mw.ReportError(ctx, reporter, hotCounterOp, logger.ScrubErr(err))
		return err
	}
	s.log.InfoContext(ctx, "hot_counter_fold", attrs...)
	return nil
}

func withHotCounterFold(inner http.Handler, step hotCounterStep, projectID string, now func() time.Time) http.Handler {
	return withCronStep(inner, cronStepBudget{event: "hot_counter_fold", cutoff: hotCounterCutoff, max: hotCounterStepMax, min: hotCounterStepMin}, step.run, step.log, projectID, now)
}
