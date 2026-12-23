package beacons

import (
	"cmp"
	"context"
	"fmt"
	"slices"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// HostedInput is a ListHostedBeacons request.
type HostedInput struct {
	UserID string
	Past   bool
}

// HostedPage is a ListHostedBeacons answer. Hosted is set for the upcoming ones only.
type HostedPage struct {
	Views  []View
	Hosted int64
}

// ListHosted implements Service (the proto doc comment is the contract). Order: the user id (pure), the viewer's graph
// (cached), the host's profile (cached), one query of their plans, and for the upcoming ones their number (1 read). The
// number holds every plan that counts from the moment it is created, so the live ones come off it: a plan is hosted once
// it is over.
func (s *service) ListHosted(ctx context.Context, viewer string, in HostedInput) (HostedPage, error) {
	const op = "hosted"
	begin(ctx, op)
	if !ids.ValidUID(in.UserID) {
		return HostedPage{}, mapErr(ctx, op, viewer, "", apierr.Validation("user_id", "user_id is not a valid user id"))
	}
	bc, err := s.blocks(ctx, viewer)
	if err != nil {
		return HostedPage{}, mapErr(ctx, op, viewer, "", err)
	}
	if in.UserID != viewer {
		blocked, err := bc.blocked(ctx, in.UserID)
		if err != nil {
			return HostedPage{}, mapErr(ctx, op, viewer, "", err)
		}
		if blocked {
			return HostedPage{}, mapErr(ctx, op, viewer, "", ErrNotFound)
		}
	}
	profs, err := s.d.Directory.GetProfiles(ctx, []string{in.UserID})
	if err != nil {
		return HostedPage{}, mapErr(ctx, op, viewer, "", logger.RedactErr(fmt.Errorf("beacons: load host profile: %w", err), viewer, in.UserID))
	}
	if p, ok := profs[in.UserID]; !ok || p.Status != identity.AccountStatusActive {
		return HostedPage{}, mapErr(ctx, op, viewer, "", ErrNotFound)
	}
	rows, err := s.d.Repo.ListHosted(ctx, HostedQuery{UID: in.UserID, Now: s.now(), Past: in.Past})
	if err != nil {
		return HostedPage{}, mapErr(ctx, op, viewer, "", err)
	}
	var out HostedPage
	live := int64(0)
	shown := make([]Beacon, 0, len(rows))
	for _, b := range rows {
		if b.Counted {
			live++
		}
		if b.CommunityID == "" && !b.Hidden {
			shown = append(shown, b)
		}
	}
	if !in.Past {
		n, err := s.d.Repo.HostedCount(ctx, in.UserID)
		if err != nil {
			return HostedPage{}, mapErr(ctx, op, viewer, "", err)
		}
		out.Hosted = max(n-live, 0)
		slices.SortStableFunc(shown, func(a, b Beacon) int {
			return cmp.Or(a.StartAt.Compare(b.StartAt), cmp.Compare(a.ID, b.ID))
		})
	}
	if out.Views, err = s.renderRows(ctx, viewer, shown, profs); err != nil {
		return HostedPage{}, mapErr(ctx, op, viewer, "", err)
	}
	return out, nil
}
