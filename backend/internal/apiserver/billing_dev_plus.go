package apiserver

import (
	"context"
	"errors"
	"fmt"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// withDevPlus wraps the billing hooks so the BILLING_DEV_PLUS_UIDS allowlist (dev/local only, enforced by config.Load)
// gets Plus capabilities without RevenueCat. Every other uid gets exactly the answer it got before: the inner hook's,
// or, where billing is not configured, the same answer as a nil hook (280 runes; publishing Unavailable). granted is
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
	plus := billing.CapabilitiesFor(billing.TierPlus, billing.FeatureAvailability{LongPosts: true, Articles: true})

	postLimit, publish := m.postLimit, m.publishArticle
	m.postLimit = func(ctx context.Context, uid string) (int, error) {
		switch {
		case granted(uid):
			return plus.MaxPostRunes, nil
		case postLimit == nil:
			return billing.CapabilitiesFor(billing.TierFree, billing.FeatureAvailability{}).MaxPostRunes, nil
		}
		return postLimit(ctx, uid)
	}
	m.publishArticle = func(ctx context.Context, uid string) error {
		switch {
		case granted(uid):
			return nil
		case publish == nil:
			return connect.NewError(connect.CodeUnavailable, errors.New("article subscription verification unavailable"))
		}
		return publish(ctx, uid)
	}
	return m, granted, nil
}
