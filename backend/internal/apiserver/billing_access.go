package apiserver

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"connectrpc.com/connect"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// verificationRetryAfter is when an action refused because the subscription could not be checked is worth trying again.
const verificationRetryAfter = 5 * time.Second

type billingVerificationSource interface {
	Refresh(context.Context, string) (billing.Snapshot, error)
}

// The same verification policy protects Test Store and real-store mutations.
// A provider outage is never silently converted into a confirmed Free account.
type verifiedBillingAccess struct {
	bindings    billing.SubscriptionReader
	verifier    billingVerificationSource
	now         func() time.Time
	environment billing.Environment
	log         *slog.Logger
}

// observe writes one billing_verification line per paid check of an account that has a subscription record: how the
// answer was found, and nothing about who asked or what for. The log metric of the same name and its production alert
// read it (infra/terraform/modules/monitoring). An account that never subscribed is checked against nothing: no line.
func (a verifiedBillingAccess) observe(ctx context.Context, outcome string) {
	if a.log == nil {
		return
	}
	level := slog.LevelInfo
	if outcome == verificationUnavailable {
		level = slog.LevelWarn
	}
	a.log.LogAttrs(ctx, level, "billing_verification", slog.String("outcome", outcome))
}

const (
	verificationReused      = "reused"      // the last committed verification is still fresh
	verificationVerified    = "verified"    // read back from the provider now
	verificationUnavailable = "unavailable" // neither: the person is told to try again
)

func (a verifiedBillingAccess) tier(ctx context.Context, uid string) (billing.Tier, error) {
	unavailable := func() (billing.Tier, error) {
		a.observe(ctx, verificationUnavailable)
		// The mark lets the app say "couldn't check your subscription" instead of "you may be offline"; nothing was written.
		return billing.TierFree, apierr.ToConnect(apierr.New(connect.CodeUnavailable,
			commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "subscription verification unavailable").
			WithMeta("unavailable", "subscription").WithRetryAfter(verificationRetryAfter))
	}
	ctx, cancel := context.WithTimeout(ctx, billing.RecoveryAttemptBudget)
	defer cancel()
	b, snapshot, err := billing.LookupWithSnapshot(ctx, a.bindings, uid)
	if errors.Is(err, billing.ErrNotFound) {
		return billing.TierFree, nil
	}
	if err != nil || b.UID != uid || b.Environment != a.environment || a.verifier == nil {
		return unavailable()
	}
	outcome := verificationReused
	// A committed verification under billing.FreshFor old answers without a provider call (Premium audit P2-1).
	if !billing.Reusable(b, snapshot, a.now()) {
		if snapshot, err = a.verifier.Refresh(ctx, uid); err != nil {
			return unavailable()
		}
		outcome = verificationVerified
	}
	tier, err := billing.EffectiveTier(b, snapshot, a.now())
	if err != nil {
		return unavailable()
	}
	a.observe(ctx, outcome)
	return tier, nil
}

// schedulePosts guards SchedulePost and UpdateScheduledPost (posts.Deps.ScheduleAccess).
func (a verifiedBillingAccess) schedulePosts(ctx context.Context, uid string) error {
	tier, err := a.tier(ctx, uid)
	if err != nil {
		return err
	}
	if !billing.CapabilitiesFor(tier, billing.LaunchFeatures).SchedulePosts {
		return apierr.SubscriptionRequired(posts.ScheduledPostsPlusFeature)
	}
	return nil
}

func (a verifiedBillingAccess) postTextLimit(ctx context.Context, uid string) (int, error) {
	tier, err := a.tier(ctx, uid)
	if err != nil {
		return 0, err
	}
	return billing.CapabilitiesFor(tier, billing.LaunchFeatures).MaxPostRunes, nil
}

func (a verifiedBillingAccess) publishArticle(ctx context.Context, uid string) error {
	tier, err := a.tier(ctx, uid)
	if err != nil {
		return err
	}
	if !billing.CapabilitiesFor(tier, billing.LaunchFeatures).PublishArticle {
		return apierr.SubscriptionRequired("articles")
	}
	return nil
}
