package apiserver

import (
	"context"
	"errors"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// commonPlans and commonCommunities are what beacons' and communities' services expose for ListCommonGround.
type commonPlans interface {
	PlansWith(ctx context.Context, viewer string, peers []string) (map[string]beacons.Beacon, map[string]bool, error)
	HostingSoon(ctx context.Context, hosts []string) (map[string]beacons.Beacon, error)
}

type commonCommunities interface {
	CommunitiesWith(ctx context.Context, viewer string, peers []string) (map[string]communities.Community, error)
}

// commonGround is graph.CommonSource over both modules; one whose flag is off for the caller answers nothing.
type commonGround struct {
	flags       graph.FlagChecker
	plans       commonPlans
	communities commonCommunities
}

var _ graph.CommonSource = commonGround{}

// wireCommonGround binds ListCommonGround's source, once both modules exist.
func wireCommonGround(set func(graph.CommonSource), flags graph.FlagChecker, plans beacons.Service, comms communities.Service) error {
	p, okPlans := plans.(commonPlans)
	c, okComms := comms.(commonCommunities)
	if !okPlans || !okComms {
		return errors.New("beacons or communities service does not implement the common ground source")
	}
	set(commonGround{flags: flags, plans: p, communities: c})
	return nil
}

func commonPlan(b beacons.Beacon, asked bool) graph.CommonPlan {
	return graph.CommonPlan{BeaconID: b.ID, Title: b.Title, StartAt: b.StartAt, Asked: asked}
}

func (g commonGround) PlansWith(ctx context.Context, viewer string, peers []string) (map[string]graph.CommonPlan, error) {
	if !g.flags.Enabled(viewer, beacons.FlagName) {
		return nil, nil
	}
	rows, asked, err := g.plans.PlansWith(ctx, viewer, peers)
	out := make(map[string]graph.CommonPlan, len(rows))
	for uid, b := range rows {
		out[uid] = commonPlan(b, asked[uid])
	}
	return out, err
}

func (g commonGround) HostingSoon(ctx context.Context, viewer string, hosts []string) (map[string]graph.CommonPlan, error) {
	if !g.flags.Enabled(viewer, beacons.FlagName) {
		return nil, nil
	}
	rows, err := g.plans.HostingSoon(ctx, hosts)
	out := make(map[string]graph.CommonPlan, len(rows))
	for uid, b := range rows {
		out[uid] = commonPlan(b, false)
	}
	return out, err
}

func (g commonGround) CommunitiesWith(ctx context.Context, viewer string, peers []string) (map[string]graph.CommonCommunity, error) {
	if !g.flags.Enabled(viewer, communities.FlagName) {
		return nil, nil
	}
	rows, err := g.communities.CommunitiesWith(ctx, viewer, peers)
	out := make(map[string]graph.CommonCommunity, len(rows))
	for uid, c := range rows {
		out[uid] = graph.CommonCommunity{ID: c.ID, Name: c.Name}
	}
	return out, err
}
