package messaging

// groups_plan.go is the plan a group is about: an id on the group, set by a member who is in that plan. Only members
// ever receive it, and each of them loads the plan with their own access, so nothing about a plan is stored or sent here.

import (
	"context"
	"errors"
	"fmt"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// LivePlans is the beacons seam of a group's plan (beacons.InLivePlan, bound late by apiserver).
type LivePlans interface {
	// InLivePlan: uid hosts beaconID or is accepted to it, and it has not ended, been cancelled or hidden.
	InLivePlan(ctx context.Context, uid, beaconID string) (bool, error)
}

// checkGroupPlan is the rule for putting beaconID on a group; "" (none) needs nothing. One answer for an unknown plan, one
// that is over and one the caller is not in, so it tells nobody that a plan exists. 2 reads.
func (s *service) checkGroupPlan(ctx context.Context, uid, beaconID string) error {
	if beaconID == "" {
		return nil
	}
	if err := s.guardFlag(ctx, uid, beaconsFlagName); err != nil {
		return err
	}
	if s.d.Plans == nil {
		return errors.New("messaging: the plan of a group is not configured")
	}
	in, err := s.d.Plans.InLivePlan(ctx, uid, beaconID)
	if err != nil {
		return s.failure(ctx, opGroupWrite, uid, "", fmt.Errorf("messaging: check a group's plan: %w", err))
	}
	if !in {
		return apierr.Validation("beacon_id", "beacon_id must be a plan you are in that has not ended")
	}
	return nil
}
