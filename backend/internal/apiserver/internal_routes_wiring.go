package apiserver

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
	"github.com/dzeroth/dzeroth/backend/internal/realtime"
	"github.com/dzeroth/dzeroth/backend/internal/search"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

// internal_routes_wiring.go registers the /internal/* routes: the Pub/Sub push endpoints (jobs, notifications fan-out,
// realtime fan-out) and the Cloud Scheduler cron ticks with the sweeps that ride them. Every route here goes through
// routeTable.internal, so the OIDC verifier always wraps it. Extracted from build (review 2026-12-09); the order of
// registration and of the steps inside each tick is unchanged.

// internalRouteDeps is what the internal routes read from the modules build has already wired.
type internalRouteDeps struct {
	fsClient        *firestore.Client
	lifecycle       *identity.Lifecycle
	messagingRepo   *messaging.FirestoreRepo
	engagementRepo  *engagement.FirestoreRepo
	trendsRefresher *search.Refresher
	mediaMod        *mediaModule
	rankingsSvc     *rankings.Service
	ob              *outbox.Outbox
	postsRepo       *posts.FirestoreRepo
	featureFlags    *flags.Registry
	postsCache      *posts.Cache
	postsSvc        posts.Service
	billingMod      billingModule
	notifRepo       *notifications.FirestoreRepo
	notifFanout     *notifications.Fanout
	beaconsRepo     *beacons.FirestoreRepo
	beaconsSvc      beacons.Service
	postingBlocked  func(ctx context.Context, uid string) (bool, error)
	realtimeHub     *realtime.Hub
	notifSlot       *emitterSlot
	storyOutcomes   *stories.Outcomes
}

func registerInternalRoutes(routes *routeTable, cfg config.Config, log *slog.Logger, d internalRouteDeps) {
	lifecycle, messagingRepo, engagementRepo, trendsRefresher := d.lifecycle, d.messagingRepo, d.engagementRepo, d.trendsRefresher
	mediaMod, rankingsSvc, ob, postsRepo, featureFlags := d.mediaMod, d.rankingsSvc, d.ob, d.postsRepo, d.featureFlags
	postsCache, postsSvc, billingMod, notifFanout, realtimeHub := d.postsCache, d.postsSvc, d.billingMod, d.notifFanout, d.realtimeHub

	// Fail-closed /internal/ catch-all behind OIDC so unauthenticated callers
	// receive 401 rather than 404 when probing internal paths (routes_integration_test.go).
	routes.internal("/internal/", http.NotFoundHandler())

	// The shared jobs topic's push endpoint and the daily-maintenance backstop. Never behind the
	// account_lifecycle flag or DEGRADED_MODE (Q8, Q9): an accepted deletion must finish.
	routes.internal("/internal/pubsub/jobs", lifecycle.JobsHandler())
	// The same route also runs the trends refresh after the backstop, but its status is the
	// backstop's alone. The poll vote sweep runs first, then trends, the media orphan sweep and, last, the ciphertext
	// retention sweep (each of the last two takes only what is left). The
	// standalone route is for dev (no Scheduler jobs there) and a later hourly job.
	// The ciphertext sweep also rides the hourly trends-refresh tick (the one hourly job in dev AND prod), after the
	// refresh and on its leftover time only, never changing the route's response (ciphertext_sweep.go).
	ciphertextStep := ciphertextSweepStep{sweeper: messaging.RetentionSweep{Repo: messagingRepo}, limit: messaging.CiphertextSweepPage, readOnly: cfg.Degraded == config.DegradedReadonly, log: log, now: time.Now}
	routes.internal("/internal/cron/daily-maintenance", dailyMaintenanceHandler(lifecycle.CronHandler(), stepChain{
		pollVoteSweepStep{sweeper: engagementRepo, ttl: cfg.Composer.PollVoteTTLAfterClose, readOnly: cfg.Degraded == config.DegradedReadonly, log: log, now: time.Now},
		trendsRefresher,
		mediaOrphanSweepStep{sweeper: mediaMod.orphans, mode: cfg.MediaOrphanSweep, limit: media.OrphanSweepPage, readOnly: cfg.Degraded == config.DegradedReadonly, log: log, now: time.Now},
		ciphertextStep,
		reportedStep{op: "cron/daily-maintenance/digest", log: log, step: notifications.DigestSweep{
			Lister:      d.notifRepo,
			GloballyOff: func() bool { return featureFlags.GloballyOff(notifications.EthicalEngagementFlagName) },
			ReadOnly:    cfg.Degraded == config.DegradedReadonly,
			Log:         log,
			Now:         time.Now,
		}},
		reportedStep{op: "cron/daily-maintenance/recurring_beacons", log: log, step: beacons.RecurringSweep{
			Store:       beacons.OccurrenceStore{Repo: d.beaconsRepo, Service: d.beaconsSvc, Flags: featureFlags, OrganiserBlocked: d.postingBlocked},
			GloballyOff: func() bool { return featureFlags.GloballyOff(beacons.EthicalEngagementFlagName) },
			ReadOnly:    cfg.Degraded == config.DegradedReadonly,
			Log:         log,
			Now:         time.Now,
		}},
	}, log, cfg.ProjectID, time.Now))
	// The daily rankings rollup rides the same hourly tick last, at most once a day from 02:30 IST (rankings_wiring.go).
	rankingsStep := rankingsRollupStep{svc: rankingsSvc, readOnly: cfg.Degraded == config.DegradedReadonly, log: log}
	// The account-lifecycle backstop runs first after the refresh, every hour (account_backstop_hourly.go).
	trendsTick := withAccountBackstop(search.NewRefreshHandler(trendsRefresher, log, cfg.ProjectID), lifecycle.HourlyBackstop, log, cfg.ProjectID, time.Now)
	// The fold of the hot social counters (hot_counter_wiring.go) rides this hourly tick too: it is the only job dev has.
	hotStep := newHotCounterStep(d.fsClient, cfg.Degraded == config.DegradedReadonly, log)
	trendsTick = withHotCounterFold(trendsTick, hotStep, cfg.ProjectID, time.Now)
	// So does the fold of Full Story opens into its contributors' totals (story_rewards_wiring.go), for the same reason.
	storyStep := newStoryReadsStep(d.fsClient, ob, d.storyOutcomes, d.notifSlot, featureFlags, cfg.Degraded == config.DegradedReadonly, log)
	trendsTick = withStoryReads(trendsTick, storyStep, cfg.ProjectID, time.Now)
	routes.internal("/internal/cron/trends-refresh", withRankingsRollup(withCiphertextSweep(trendsTick, ciphertextStep, cfg.ProjectID, time.Now), rankingsStep, cfg.ProjectID, time.Now))
	routes.internal("/internal/cron/rankings-rollup", rankingsRollupHandler(rankingsSvc, cfg.Degraded == config.DegradedReadonly, log, cfg.ProjectID))
	// The scheduled-post publish sweep (Cloud Scheduler every 5 min, prod). POST only, 25 s deadline and panic
	// recovery. The kill switch (FEATURE_SCHEDULED_POSTS / FEATURE_POSTS globally off) and
	// DEGRADED_MODE=readonly are checked inside the sweep, which then answers 204.
	// The outbox sweep rides the same tick, after the publish sweep and never changing its status (outbox_wiring.go);
	// /internal/cron/outbox-sweep runs it alone (dev has no Scheduler jobs).
	outboxStep := outboxSweepStep{sweeper: ob, readOnly: cfg.Degraded == config.DegradedReadonly, log: log}
	// The view rollup (F1 post views) rides the same tick last, under its own 15-minute gate (view_rollup_wiring.go);
	// /internal/cron/view-rollup runs it alone. Skipped while FEATURE_POST_VIEWS is globally off or under DEGRADED_MODE=readonly.
	viewRollupTick, viewRollupRoute := newViewRollups(postsRepo, func() bool { return featureFlags.GloballyOff(posts.ViewsFlagName) }, cfg.Degraded == config.DegradedReadonly, postsCache.DeletePost)
	// The fold of the hot social counters runs before the view rollup, 5 s at most.
	// Cap the chained scheduled-post sweep at 10 s (out of the 28 s total cutoff) so a burst of due posts
	// cannot starve the downstream outbox sweep (6 s max), billing webhook recovery (12 s max, >10 s provider budget),
	// and view rollup steps.
	const chainedPublishSweepDeadline = 10 * time.Second
	routes.internal("/internal/cron/publish-scheduled", withViewRollup(withStoryReads(withHotCounterFold(withBillingRecovery(withOutboxSweep(posts.NewSweepHandlerWithDeadline(postsSvc.(posts.Sweeper), log, cfg.ProjectID, chainedPublishSweepDeadline), outboxStep, cfg.ProjectID, time.Now), billingMod.recover, log), hotStep, cfg.ProjectID, time.Now), storyStep, cfg.ProjectID, time.Now), viewRollupStep{rollup: viewRollupTick, log: log}, cfg.ProjectID, time.Now))
	routes.internal("/internal/cron/outbox-sweep", outboxSweepHandler(outboxStep, log, cfg.ProjectID))
	routes.internal("/internal/cron/view-rollup", viewRollupHandler(viewRollupStep{rollup: viewRollupRoute, log: log}, log, cfg.ProjectID))
	// The fold of the hot social counters alone, for an operator (dev folds only once an hour otherwise).
	routes.internal("/internal/cron/hot-counter-fold", cronStepHandler(hotStep.run, hotCounterOp, viewRollupRouteDeadline, log, cfg.ProjectID))
	routes.internal("/internal/cron/story-reads", cronStepHandler(storyStep.run, storyReadsOp, storyReadsRouteDeadline, log, cfg.ProjectID))
	routes.internal("/internal/cron/ciphertext-sweep", ciphertextSweepHandler(ciphertextStep, log, cfg.ProjectID))
	// The notifications-fanout push endpoint. Behind the OIDC verifier like every /internal/* route; the
	// FEATURE_NOTIFICATIONS flag and DEGRADED_MODE=readonly are checked per event inside the handler, which then
	// acknowledges and drops (never a 5xx, so a switched-off feature cannot fill the DLQ).
	routes.internal("/internal/pubsub/notifications-fanout", notifFanout.Handler())
	// The realtime socket and its fan-out push route are served only under REALTIME_WS=true (default off): no client uses
	// them yet, and as built they lack cross-instance delivery, per-frame authz and rate limits (review 2026-12-09).
	// While off the hub has no sockets, so messageNotifier's Broadcast is a no-op.
	// Typing frames are dropped even when on: no realtime.TypingAuthorizer is installed until one can check that sender
	// and peer share the conversation and neither blocks the other.
	if cfg.RealtimeWS {
		routes.internal("/internal/pubsub/realtime-fanout", realtimeHub.PubSubPushHandler())
		routes.realtimeWS(realtimeHub, func(token string, now time.Time) (string, error) {
			return messaging.VerifyRealtimeTicket(cfg.CursorHMACKey, token, now)
		})
	}
}
