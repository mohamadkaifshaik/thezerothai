// account_backstop_hourly.go runs the account-lifecycle backstop (identity.Lifecycle.HourlyBackstop) on the hourly
// trends-refresh tick, right after the refresh (audit P2-4). The Cloud Scheduler free tier is used up, so it rides
// the one hourly job of dev and prod instead of having its own: a deletion or export whose publish was lost then
// resumes within about two hours instead of at the next 03:00 daily-maintenance run. It runs before the ciphertext
// sweep and the rankings rollup, on what the refresh left: min(accountBackstopHourlyMax 5 s, accountBackstopHourlyCutoff
// 24 s - elapsed), skipped below accountBackstopHourlyMin. It never changes the route's response; the daily run stays
// the heartbeat and the one that reports to Error Reporting.
package apiserver

import (
	"context"
	"log/slog"
	"net/http"
	"time"
)

const (
	accountBackstopHourlyEvent  = "account_backstop_hourly"
	accountBackstopHourlyCutoff = 24 * time.Second
	accountBackstopHourlyMax    = 5 * time.Second
	accountBackstopHourlyMin    = 2 * time.Second
)

// withAccountBackstop runs run (the lifecycle's HourlyBackstop) after inner on the same request, under the hourly
// budget. run logs its own account_job line.
func withAccountBackstop(inner http.Handler, run func(context.Context) error, log *slog.Logger, projectID string, now func() time.Time) http.Handler {
	return withCronStep(inner, cronStepBudget{
		event: accountBackstopHourlyEvent, cutoff: accountBackstopHourlyCutoff, max: accountBackstopHourlyMax,
		min: accountBackstopHourlyMin, skipLevel: slog.LevelWarn,
	}, run, log, projectID, now)
}
