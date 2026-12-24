package beacons

// live_plan.go is the beacons half of a group chat's plan: whether someone may put a plan on a group. messaging reaches it
// through a consumer-side seam wired in apiserver.

import (
	"context"
	"fmt"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// InLivePlan reports whether uid hosts beaconID or is ACCEPTED to it while it is OPEN or FULL and not hidden. Everything
// else, a malformed or unknown id included, is false without a reason. At most 2 reads: uid's membership row, then the plan.
func (s *service) InLivePlan(ctx context.Context, uid, beaconID string) (bool, error) {
	if !ids.ValidPostID(beaconID) {
		return false, nil
	}
	rows, err := s.d.Repo.GetMemberships(ctx, uid, []string{beaconID})
	if err != nil {
		return false, logger.RedactErr(fmt.Errorf("beacons: live plan membership: %w", err), uid)
	}
	if m, ok := rows[beaconID]; !ok || !inPlan(m) {
		return false, nil
	}
	plans, err := s.d.Repo.GetBeacons(ctx, []string{beaconID})
	if err != nil {
		return false, logger.RedactErr(fmt.Errorf("beacons: live plan: %w", err), uid)
	}
	b, ok := plans[beaconID]
	if !ok || b.Hidden {
		return false, nil
	}
	st := b.EffectiveStatus(s.now())
	return st == StatusOpen || st == StatusFull, nil
}
