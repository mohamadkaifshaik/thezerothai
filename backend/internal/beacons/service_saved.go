package beacons

import (
	"cmp"
	"context"
	"fmt"
	"maps"
	"slices"
	"strconv"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

func savedHash(beaconID string, saved bool) string {
	return idempotency.HashRequest("beacon_id=" + beaconID + "|saved=" + strconv.FormatBool(saved))
}

// SetSaved implements Service. Saving proves the caller may see the plan; taking off does not, so a plan that went out of
// reach never stays on the list.
func (s *service) SetSaved(ctx context.Context, uid, key, beaconID string, saved bool) error {
	const op = "save"
	begin(ctx, op)
	if err := validateKey(key); err != nil {
		return err
	}
	if err := validateBeaconID(beaconID); err != nil {
		return err
	}
	p := SavedParams{
		UID: uid, BeaconID: beaconID, Saved: saved, Now: s.now(),
		IdemKey: idempotency.Key(uid, rpcSetSaved, key), RequestHash: savedHash(beaconID, saved),
	}
	if saved {
		a, err := s.resolve(ctx, uid, beaconID)
		if err != nil {
			return mapErr(ctx, op, uid, beaconID, err)
		}
		p.EndAt = a.beacon.EndAt
	}
	if err := s.d.Repo.SetSaved(ctx, p); err != nil {
		return mapErr(ctx, op, uid, beaconID, err)
	}
	return nil
}

// ListSaved implements Service: the list (1 read), its plans in one batch, then who may see what, as ListMyBeacons.
func (s *service) ListSaved(ctx context.Context, uid string) ([]View, error) {
	const op = "saved"
	begin(ctx, op)
	views, err := s.savedViews(ctx, uid)
	if err != nil {
		return nil, mapErr(ctx, op, uid, "", err)
	}
	return views, nil
}

func (s *service) savedViews(ctx context.Context, uid string) ([]View, error) {
	saved, err := s.d.Repo.Saved(ctx, uid)
	if err != nil || len(saved) == 0 {
		return nil, err
	}
	found, err := s.d.Repo.GetBeacons(ctx, slices.Sorted(maps.Keys(saved)))
	if err != nil {
		return nil, err
	}
	bc, err := s.blocks(ctx, uid)
	if err != nil {
		return nil, err
	}
	now := s.now()
	var shown []Beacon
	communities, organisers := map[string]bool{}, map[string]bool{}
	for _, b := range found {
		if (b.Status != StatusOpen && b.Status != StatusFull) || !b.EndAt.After(now) {
			continue
		}
		cause, err := visibleRow(ctx, bc, uid, b)
		if err != nil {
			return nil, err
		}
		if cause != "" {
			continue
		}
		if b.CommunityID != "" && b.OrganiserID != uid {
			communities[b.CommunityID] = true
		}
		shown = append(shown, b)
	}
	verdicts, err := s.communityVerdicts(ctx, uid, slices.Collect(maps.Keys(communities)))
	if err != nil {
		return nil, err
	}
	shown = slices.DeleteFunc(shown, func(b Beacon) bool { return communities[b.CommunityID] && !verdicts[b.CommunityID] })
	if len(shown) == 0 {
		return nil, nil
	}
	for _, b := range shown {
		organisers[b.OrganiserID] = true
	}
	who := slices.Collect(maps.Keys(organisers))
	profs, err := s.d.Directory.GetProfiles(ctx, who)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("beacons: load organiser profiles: %w", err), who...)
	}
	shown = slices.DeleteFunc(shown, func(b Beacon) bool {
		p, ok := profs[b.OrganiserID]
		return !ok || p.Status != identity.AccountStatusActive
	})
	slices.SortFunc(shown, func(a, b Beacon) int {
		return cmp.Or(a.StartAt.Compare(b.StartAt), cmp.Compare(a.ID, b.ID))
	})
	views, err := s.renderRows(ctx, uid, shown, profs)
	for i := range views {
		views[i].Viewer.Saved = true
	}
	return views, err
}
