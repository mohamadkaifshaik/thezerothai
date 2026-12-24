// common_ground.go is ListCommonGround: what the caller shares with a few people, for the one line that helps place them
// on a list, a request or a profile. The plans and communities come through CommonSource, bound late because both modules
// are built on top of graph.
package graph

import (
	"context"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"golang.org/x/sync/errgroup"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

const (
	// commonNames is how many followers a line can name.
	commonNames = 3
	// commonFollowedMax is how many of several people get a followed_by query, commonWorkers how many run at once.
	commonFollowedMax = 20
	commonWorkers     = 5
)

// CommonPlan is a plan that links the caller to someone.
type CommonPlan struct {
	BeaconID, Title string
	StartAt         time.Time
	// Asked: they asked to join it and the caller, its organiser, has not answered.
	Asked bool
}

// CommonCommunity is a community both are in.
type CommonCommunity struct{ ID, Name string }

// CommonGround is what the caller shares with one person.
type CommonGround struct {
	UserID          string
	Plan            *CommonPlan
	Community       *CommonCommunity
	FollowedBy      []identity.Profile
	FollowedByCount int
	Hosting         *CommonPlan
}

func (c CommonGround) empty() bool {
	return c.Plan == nil && c.Community == nil && len(c.FollowedBy) == 0 && c.Hosting == nil
}

// CommonSource answers, for people the caller may see, what other modules know. Each map holds only those with an answer.
type CommonSource interface {
	// PlansWith is the next plan each of peers shares with viewer.
	PlansWith(ctx context.Context, viewer string, peers []string) (map[string]CommonPlan, error)
	// HostingSoon is the public plan each of hosts holds next.
	HostingSoon(ctx context.Context, viewer string, hosts []string) (map[string]CommonPlan, error)
	// CommunitiesWith is the newest of viewer's communities each of peers is in.
	CommunitiesWith(ctx context.Context, viewer string, peers []string) (map[string]CommonCommunity, error)
}

// SetCommonSource binds the source once, before any request is served.
func (s *service) SetCommonSource(src CommonSource) { s.common = src }

// ListCommonGround implements Service (the proto doc comment is the contract).
func (s *service) ListCommonGround(ctx context.Context, callerUID string, targetUIDs []string, hosting bool) (_ []CommonGround, err error) {
	defer begin(ctx, "common_ground")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return nil, err
	}
	if field, reason := relationshipIDsIssue(targetUIDs); field != "" {
		return nil, apierr.Validation(field, reason)
	}
	people, err := s.commonPeople(ctx, callerUID, targetUIDs)
	if err != nil {
		return nil, s.internalErr("common ground", err, append([]string{callerUID}, targetUIDs...)...)
	}
	if len(people) == 0 {
		return nil, nil
	}
	var plans, hosted map[string]CommonPlan
	var communities map[string]CommonCommunity
	if src := s.common; src != nil {
		var g errgroup.Group
		part := func(name string, load func() error) {
			g.Go(mw.RecoverGo(ctx, slog.Default(), "graph/common_"+name, func() error {
				s.commonPart(ctx, callerUID, name, load())
				return nil
			}))
		}
		part("plans", func() (err error) { plans, err = src.PlansWith(ctx, callerUID, people); return })
		part("communities", func() (err error) { communities, err = src.CommunitiesWith(ctx, callerUID, people); return })
		if hosting {
			part("hosting", func() (err error) { hosted, err = src.HostingSoon(ctx, callerUID, people); return })
		}
		if err := g.Wait(); err != nil { // only a recovered panic
			return nil, err
		}
	}
	rows := make([]CommonGround, len(people))
	var asked []*CommonGround
	for i, uid := range people {
		row := &rows[i]
		row.UserID = uid
		if p, ok := plans[uid]; ok {
			row.Plan = &p
		}
		if c, ok := communities[uid]; ok {
			row.Community = &c
		}
		if p, ok := hosted[uid]; ok {
			row.Hosting = &p
		}
		if len(people) == 1 || (row.Plan == nil && row.Community == nil && len(asked) < commonFollowedMax) {
			asked = append(asked, row)
		}
	}
	s.commonPart(ctx, callerUID, "followed_by", s.commonFollowers(ctx, callerUID, asked, len(people) == 1))
	return slices.DeleteFunc(rows, CommonGround.empty), nil
}

// commonPart logs the failure of one part, which is then left out: the line is an extra, never the reason a page fails.
func (s *service) commonPart(ctx context.Context, callerUID, part string, err error) {
	if err != nil && ctx.Err() == nil {
		slog.WarnContext(ctx, "common ground part failed", "part", part, "error", logger.RedactErr(err, callerUID).Error())
	}
}

// commonPeople is targetUIDs once each, in order, without the caller and anyone the caller could not open.
func (s *service) commonPeople(ctx context.Context, callerUID string, targetUIDs []string) ([]string, error) {
	seen := map[string]bool{callerUID: true}
	people := make([]string, 0, len(targetUIDs))
	for _, uid := range targetUIDs {
		if !seen[uid] {
			seen[uid] = true
			people = append(people, uid)
		}
	}
	if len(people) == 0 {
		return nil, nil
	}
	hidden, err := s.HiddenByBlock(ctx, callerUID, people)
	if err != nil {
		return nil, err
	}
	profiles, err := s.directory.GetProfiles(ctx, people)
	if err != nil {
		return nil, err
	}
	return slices.DeleteFunc(people, func(uid string) bool {
		_, ok := profiles[uid]
		return !ok || hidden[uid]
	}), nil
}

// commonFollowers fills FollowedBy of rows: who, among the caller's newest follows, follows each. single looks at all of
// them for one person's count; otherwise each query stops at the names a line can hold.
func (s *service) commonFollowers(ctx context.Context, callerUID string, rows []*CommonGround, single bool) error {
	snap, err := s.Snapshot(ctx, callerUID)
	if err != nil || len(snap.RecentFollowing) == 0 {
		return err
	}
	rows = slices.DeleteFunc(rows, func(r *CommonGround) bool {
		return s.refuseProtectedList(ctx, callerUID, r.UserID, snap) != nil
	})
	limit := commonNames
	if single {
		limit = mutualsChunk
	}
	followers := make([][]string, len(rows))
	var g errgroup.Group
	g.SetLimit(commonWorkers)
	for i, r := range rows {
		g.Go(mw.RecoverGo(ctx, slog.Default(), "graph/common_followed_by", func() error {
			among := slices.DeleteFunc(slices.Clone(snap.RecentFollowing), func(uid string) bool { return uid == r.UserID })
			edges, err := s.repo.ListEdgesToAmong(ctx, r.UserID, among, limit)
			if err != nil {
				return fmt.Errorf("graph: common followers: %w", err)
			}
			for _, e := range edges {
				followers[i] = append(followers[i], e.FollowerID)
			}
			slices.SortFunc(followers[i], func(a, b string) int { return slices.Index(among, a) - slices.Index(among, b) })
			return nil
		}))
	}
	if err := g.Wait(); err != nil {
		return err
	}
	var all []string
	for _, f := range followers {
		all = append(all, f...)
	}
	if len(all) == 0 {
		return nil
	}
	slices.Sort(all)
	all = slices.Compact(all)
	hidden, err := s.HiddenByBlock(ctx, callerUID, all)
	if err != nil {
		return err
	}
	profiles, err := s.directory.GetProfiles(ctx, all)
	if err != nil {
		return err
	}
	for i, r := range rows {
		for _, uid := range followers[i] {
			p, ok := profiles[uid]
			if !ok || hidden[uid] {
				continue
			}
			r.FollowedByCount++
			if len(r.FollowedBy) < commonNames {
				r.FollowedBy = append(r.FollowedBy, p)
			}
		}
	}
	return nil
}
