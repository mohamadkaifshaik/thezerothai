package communities

import (
	"context"
	"log/slog"
	"time"

	"golang.org/x/sync/errgroup"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Activity is what is going on in a community, as numbers for its row.
type Activity struct {
	// NewPosts is how many posts its feed gained since the one the caller last saw, at most NewPostsMax.
	NewPosts int
	// PlansThisWeek is its live plans starting within PlansWindow, at most PlansWeekMax.
	PlansThisWeek int
}

const (
	// NewPostsMax and PlansWeekMax bound the two numbers; a client shows the bound as "99+" and "20+" would.
	NewPostsMax  = 100
	PlansWeekMax = 20
	// PlansWindow is the "week" of PlansThisWeek.
	PlansWindow = 7 * 24 * time.Hour

	// plansTTL is the staleness bound of a community's number of plans, shared by everyone who may see it.
	plansTTL = 5 * time.Minute
	// activityReads is how many communities of one answer are counted at the same time.
	activityReads = 8
)

// ActivitySource is the consumer-side seam to posts and plans (apiserver adapts both; communities imports neither).
type ActivitySource interface {
	// NewPosts counts the posts listed in cid after post id after, at most limit.
	NewPosts(ctx context.Context, cid, after string, limit int) (int, error)
	// PlansFor reports whether uid has plans at all.
	PlansFor(uid string) bool
	// ComingPlans counts cid's plans that are not hidden, are open or full and start in [from, before), at most limit.
	ComingPlans(ctx context.Context, cid string, from, before time.Time, limit int) (int, error)
}

// WithActivity implements Service. Costs, per view: 1 count for the posts when the caller has seen one, and the plans of the week when
// this instance has not read them in 5 min. A PRIVATE community tells its members only, and one that is not ACTIVE has none of either.
func (s *service) WithActivity(ctx context.Context, uid string, views []View, seen map[string]string) {
	src := s.d.Activity
	if src == nil {
		return
	}
	plansOn, now := src.PlansFor(uid), s.now()
	var g errgroup.Group
	g.SetLimit(activityReads)
	for i := range views {
		v := &views[i]
		c := v.Community
		in := v.Role == RoleMember || v.Role == RoleModerator || v.Role == RoleOwner
		if c.Status != StatusActive || (c.Private() && !in) {
			continue
		}
		after := seen[c.ID]
		g.Go(func() error {
			if in && ids.ValidPostID(after) {
				n, err := src.NewPosts(ctx, c.ID, after, NewPostsMax)
				if err != nil {
					noteActivityFailure(ctx, "posts", err, c.ID, after)
				}
				v.Activity.NewPosts = n
			}
			if plansOn {
				v.Activity.PlansThisWeek = s.plansThisWeek(ctx, src, c.ID, now)
			}
			return nil
		})
	}
	_ = g.Wait() // the functions above never return an error
}

func (s *service) plansThisWeek(ctx context.Context, src ActivitySource, cid string, now time.Time) int {
	if n, ok := s.cache.plans.Get(cid); ok {
		return n
	}
	n, err := src.ComingPlans(ctx, cid, now, now.Add(PlansWindow), PlansWeekMax)
	if err != nil {
		noteActivityFailure(ctx, "plans", err, cid)
		return 0
	}
	s.cache.plans.Set(cid, n)
	return n
}

func noteActivityFailure(ctx context.Context, what string, err error, redact ...string) {
	if ctx.Err() != nil { // the caller left
		return
	}
	slog.WarnContext(ctx, "community_activity", "what", what, "error", logger.RedactErr(err, redact...))
}
