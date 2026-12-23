// service_area_counts.go is ListAreaPlanCounts (the area picker): how many public OPEN and FULL plans every catalogue area
// has, K-anonymous, one answer for every caller that this instance keeps for areaCountsTTL. It is about places, never
// about a person: no caller, stored area or area id is read or logged.
package beacons

import (
	"context"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/errgroup"
	"golang.org/x/sync/singleflight"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

const (
	// areaCountsTTL is how old the shared answer may be.
	areaCountsTTL = 10 * time.Minute
	// areaCountsParallel bounds the count aggregations in flight; one refill runs one per city, then one per area of the
	// cities that have plans (1 read each).
	areaCountsParallel = 16
	// areaCountsDeadline bounds a refill, which runs apart from the caller that started it.
	areaCountsDeadline = 8 * time.Second
	// roundFrom is the count from which a number is given in tens.
	roundFrom = 20
	areaPage  = 500
)

// AreaPlanCount is one area with its count, never empty.
type AreaPlanCount struct {
	AreaID string
	Count  NearbyCount
}

// areaCounts is the shared answer.
type areaCounts struct {
	mu     sync.Mutex
	counts []AreaPlanCount
	at     time.Time
	sf     singleflight.Group
}

func (c *areaCounts) get() ([]AreaPlanCount, time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.counts, c.at
}

// roundCount gives a number of roundFrom or more in tens.
func roundCount(c NearbyCount) NearbyCount {
	if c.Plans >= roundFrom {
		c.Plans = (c.Plans + 5) / 10 * 10
	}
	return c
}

// ListAreaPlanCounts implements Service (the proto doc comment is the contract). Concurrent callers of a stale answer share
// one refill; when it fails the last answer stands, whatever its age.
func (s *service) ListAreaPlanCounts(ctx context.Context, viewer string) ([]AreaPlanCount, error) {
	const op = "area_plan_counts"
	begin(ctx, op)
	if err := location.Guard(ctx, s.d.Flags, viewer); err != nil {
		return nil, mapErr(ctx, op, viewer, "", err)
	}
	if s.d.Areas == nil {
		return nil, nil
	}
	now := s.now()
	last, at := s.counts.get()
	if !at.IsZero() && now.Sub(at) < areaCountsTTL {
		return last, nil
	}
	done := s.counts.sf.DoChan("", func() (any, error) {
		if fresh, at := s.counts.get(); !at.IsZero() && now.Sub(at) < areaCountsTTL {
			return fresh, nil // a refill ended between the look above and here
		}
		run, cancel := context.WithTimeout(context.WithoutCancel(ctx), areaCountsDeadline)
		defer cancel()
		counts, err := s.countAreas(run, now)
		if err != nil {
			return nil, err
		}
		s.counts.mu.Lock()
		s.counts.counts, s.counts.at = counts, now
		s.counts.mu.Unlock()
		return counts, nil
	})
	select {
	case <-ctx.Done():
		return nil, mapErr(ctx, op, viewer, "", ctx.Err())
	case r := <-done:
		if r.Err == nil {
			return r.Val.([]AreaPlanCount), nil
		}
		if errors.Is(r.Err, ErrNearbyIndex) {
			slog.WarnContext(ctx, "beacons_nearby_index_not_ready", "query", op)
			return last, nil
		}
		if !at.IsZero() {
			slog.WarnContext(ctx, "beacons_area_counts_stale", "error", r.Err)
			return last, nil
		}
		return nil, mapErr(ctx, op, viewer, "", r.Err)
	}
}

// countAreas counts the cities, then the areas of those with plans (an area's neighbours are of its own city, so the areas
// of a city without plans have none).
func (s *service) countAreas(ctx context.Context, now time.Time) ([]AreaPlanCount, error) {
	var cities, areas []location.Area
	for after, more := "", true; more; {
		var page []location.Area
		page, more = s.d.Areas.Page(after, areaPage)
		for _, a := range page {
			after = a.ID
			switch {
			case a.Retired:
			case a.Kind == location.KindCity:
				cities = append(cities, a)
			default:
				areas = append(areas, a)
			}
		}
	}
	counted, err := s.countEach(ctx, now, cities)
	if err != nil {
		return nil, err
	}
	inside := areas[:0]
	for _, a := range areas {
		if counted[a.CityID] > 0 {
			inside = append(inside, a)
		}
	}
	more, err := s.countEach(ctx, now, inside)
	if err != nil {
		return nil, err
	}
	out := make([]AreaPlanCount, 0, len(counted)+len(more))
	for id, n := range counted {
		out = append(out, AreaPlanCount{AreaID: id, Count: roundCount(kAnon(n, s.kMin()))})
	}
	for id, n := range more {
		out = append(out, AreaPlanCount{AreaID: id, Count: roundCount(kAnon(n, s.kMin()))})
	}
	slices.SortFunc(out, func(a, b AreaPlanCount) int { return strings.Compare(a.AreaID, b.AreaID) })
	return out, nil
}

// countEach is one aggregation per area, those without plans left out.
func (s *service) countEach(ctx context.Context, now time.Time, of []location.Area) (map[string]int, error) {
	var mu sync.Mutex
	out := map[string]int{}
	g, ctx := errgroup.WithContext(ctx)
	g.SetLimit(areaCountsParallel)
	for _, a := range of {
		g.Go(func() error {
			q := NearbyQuery{From: listFloor(now), Limit: nearbyCountCap}
			if a.Kind == location.KindCity {
				q.CityID = a.ID
			} else {
				q.AreaID = a.ID
			}
			n, err := s.d.Repo.CountNearby(ctx, q)
			if err != nil || n <= 0 {
				return err
			}
			mu.Lock()
			defer mu.Unlock()
			out[a.ID] = int(n)
			return nil
		})
	}
	return out, g.Wait()
}
