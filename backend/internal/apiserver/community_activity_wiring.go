package apiserver

import (
	"context"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// communityActivity implements communities.ActivitySource over the posts and beacons storage.
type communityActivity struct {
	flags *flags.Registry
	posts interface {
		CountCommunityPostsAfter(ctx context.Context, cid, after string, limit int) (int, error)
	}
	plans interface {
		ListByAudience(ctx context.Context, q beacons.ListQuery) ([]beacons.Beacon, error)
	}
}

var _ communities.ActivitySource = communityActivity{}

func (a communityActivity) NewPosts(ctx context.Context, cid, after string, limit int) (int, error) {
	return a.posts.CountCommunityPostsAfter(ctx, cid, after, limit)
}

func (a communityActivity) PlansFor(uid string) bool { return a.flags.Enabled(uid, beacons.FlagName) }

// ComingPlans reads the plans themselves, not a count: a hidden one must not be told.
func (a communityActivity) ComingPlans(ctx context.Context, cid string, from, before time.Time, limit int) (int, error) {
	rows, err := a.plans.ListByAudience(ctx, beacons.ListQuery{CommunityID: cid, From: from, Before: before, Limit: limit})
	if err != nil {
		return 0, err
	}
	n := 0
	for _, b := range rows {
		if !b.Hidden {
			n++
		}
	}
	return n, nil
}
