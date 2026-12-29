package apiserver

import (
	"context"
	"fmt"

	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// withDevPlus wraps the billing hooks so the BILLING_DEV_PLUS_UIDS allowlist (dev/local only, enforced by config.Load)
// gets Plus capabilities without RevenueCat. Every other uid gets exactly the answer it got before: the inner hook's,
// or, where billing is not configured, the same answer as a nil hook (280 runes; publishing and scheduling
// SUBSCRIPTION_REQUIRED). granted is
// nil when the allowlist is empty, and then m is returned unchanged.
func withDevPlus(m billingModule, uids []string) (billingModule, func(string) bool, error) {
	if len(uids) == 0 {
		return m, nil, nil
	}
	set := make(map[string]struct{}, len(uids))
	for _, uid := range uids {
		if identity.ValidPublicID(uid) {
			return billingModule{}, nil, fmt.Errorf("BILLING_DEV_PLUS_UIDS lists a public id; it takes Firebase uids")
		}
		set[uid] = struct{}{}
	}
	granted := func(uid string) bool { _, ok := set[uid]; return ok }
	plus := billing.CapabilitiesFor(billing.TierPlus, billing.LaunchFeatures)

	postLimit, publish, schedule := m.postLimit, m.publishArticle, m.schedulePosts
	m.postLimit = func(ctx context.Context, uid string) (int, error) {
		switch {
		case granted(uid):
			return plus.MaxPostRunes, nil
		case postLimit == nil:
			return billing.CapabilitiesFor(billing.TierFree, billing.LaunchFeatures).MaxPostRunes, nil
		}
		return postLimit(ctx, uid)
	}
	m.publishArticle = func(ctx context.Context, uid string) error {
		switch {
		case granted(uid):
			return nil
		case publish == nil:
			return apierr.SubscriptionRequired("articles")
		}
		return publish(ctx, uid)
	}
	m.schedulePosts = func(ctx context.Context, uid string) error {
		switch {
		case granted(uid):
			return nil
		case schedule == nil:
			return apierr.SubscriptionRequired(posts.ScheduledPostsPlusFeature)
		}
		return schedule(ctx, uid)
	}
	return m, granted, nil
}
