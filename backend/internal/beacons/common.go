package beacons

// common.go is the beacons half of graph's ListCommonGround: the plan the caller shares with each of a few people, and the
// one each of them hosts next. graph reaches it through a consumer-side seam wired in apiserver, and has already left out
// anyone blocked either way. Read-only.

import (
	"context"
	"log/slog"
	"slices"
	"time"

	"golang.org/x/sync/errgroup"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

const (
	// commonPlans is how many of the caller's next plans PlansWith looks into.
	commonPlans = 5
	// amongMax is the Firestore limit of one `in` query.
	amongMax = 30
	// hostingSoon is how far ahead HostingSoon looks; hostsPerQuery keeps its two `in` filters within amongMax pairs.
	hostingSoon   = 7 * 24 * time.Hour
	hostsPerQuery = 15
	hostingMax    = 50
)

// PlansWith returns, for each of peers in one of viewer's next plans, the first of them: both going, else one of viewer's
// own that they asked to join (asked). The rules are ListShared's: not hidden, cancelled or over, no block with the
// organiser, and for a community plan both still members. Reads: viewer's next 10 memberships, a GetAll of at most 5
// plans, and one participants query per plan and 30 peers, billed as its matches (minimum 1).
func (s *service) PlansWith(ctx context.Context, viewer string, peers []string) (plans map[string]Beacon, asked map[string]bool, err error) {
	now := s.now()
	rows, err := s.d.Repo.ListMemberships(ctx, MembershipQuery{UID: viewer, Roles: []string{RoleOrganiser, RoleParticipant}, Now: now, Limit: sharedScanRows})
	if err != nil {
		return nil, nil, err
	}
	var ids []string
	for _, m := range rows {
		if inPlan(m) && len(ids) < commonPlans {
			ids = append(ids, m.BeaconID)
		}
	}
	if len(ids) == 0 {
		return nil, nil, nil
	}
	docs, err := s.d.Repo.GetBeacons(ctx, ids)
	if err != nil {
		return nil, nil, err
	}
	bc, err := s.blocks(ctx, viewer)
	if err != nil {
		return nil, nil, err
	}
	var shown []Beacon
	for _, id := range ids {
		b, ok := docs[id]
		if !ok || b.Hidden {
			continue
		}
		if st := b.EffectiveStatus(now); st != StatusOpen && st != StatusFull {
			continue
		}
		cause, err := visibleRow(ctx, bc, viewer, b)
		if err != nil {
			return nil, nil, err
		}
		if cause == "" {
			shown = append(shown, b)
		}
	}
	slices.SortStableFunc(shown, func(a, b Beacon) int { return a.StartAt.Compare(b.StartAt) })
	states := make([]map[string]string, len(shown))
	g, gctx := errgroup.WithContext(ctx)
	for i, b := range shown { // at most commonPlans, at the same time
		g.Go(mw.RecoverGo(ctx, slog.Default(), "beacons/plans_with", func() (err error) {
			states[i], err = s.d.Repo.ParticipantStates(gctx, b.ID, peers)
			return err
		}))
	}
	if err := g.Wait(); err != nil {
		return nil, nil, err
	}
	plans, asked = map[string]Beacon{}, map[string]bool{}
	for i, b := range shown {
		for _, peer := range peers {
			if _, ok := plans[peer]; ok {
				continue
			}
			if b.OrganiserID != peer && states[i][peer] != PStateAccepted {
				continue
			}
			both, err := s.bothMembers(ctx, b.CommunityID, viewer, peer)
			if err != nil {
				return nil, nil, err
			}
			if both {
				plans[peer] = b
			}
		}
	}
	for i, b := range shown {
		for _, peer := range peers {
			if _, ok := plans[peer]; !ok && b.OrganiserID == viewer && states[i][peer] == PStateRequested {
				plans[peer], asked[peer] = b, true
			}
		}
	}
	return plans, asked, nil
}

// bothMembers reports whether a and b may both see a plan of community cid ("" is public).
func (s *service) bothMembers(ctx context.Context, cid, a, b string) (bool, error) {
	if cid == "" {
		return true, nil
	}
	for _, uid := range []string{a, b} {
		ok, err := s.communityVerdicts(ctx, uid, []string{cid})
		if err != nil || !ok[cid] {
			return false, err
		}
	}
	return true, nil
}

// HostingSoon returns the public plan each of hosts holds next, when it starts within hostingSoon. Reads: one query of at
// most hostingMax plans per hostsPerQuery hosts, billed as its matches (minimum 1); when very busy hosts fill it, the
// plans that end last are missing.
func (s *service) HostingSoon(ctx context.Context, hosts []string) (map[string]Beacon, error) {
	now := s.now()
	out := map[string]Beacon{}
	for chunk := range slices.Chunk(hosts, hostsPerQuery) {
		rows, err := s.d.Repo.ListHostedAmong(ctx, chunk, now, hostingMax)
		if err != nil {
			return nil, logger.RedactErr(err, hosts...)
		}
		for _, b := range rows {
			if b.CommunityID != "" || b.Hidden || !b.StartAt.After(now) || b.StartAt.After(now.Add(hostingSoon)) {
				continue
			}
			if best, ok := out[b.OrganiserID]; !ok || b.StartAt.Before(best.StartAt) {
				out[b.OrganiserID] = b
			}
		}
	}
	return out, nil
}
