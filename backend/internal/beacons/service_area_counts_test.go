package beacons

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

func TestRoundCount(t *testing.T) {
	t.Parallel()
	for n, want := range map[int]NearbyCount{
		0: {}, 1: {Few: true}, 4: {Few: true}, 5: {Plans: 5}, 19: {Plans: 19},
		20: {Plans: 20}, 24: {Plans: 20}, 25: {Plans: 30}, 38: {Plans: 40}, 1000: {Plans: 1000},
	} {
		if got := roundCount(kAnon(n, 5)); got != want {
			t.Errorf("roundCount(%d) = %+v, want %+v", n, got, want)
		}
	}
}

func TestListAreaPlanCounts(t *testing.T) {
	t.Parallel()
	ctx := context.Background()

	t.Run("a city, its areas, none left out but the empty and the retired", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countBy = map[string]int64{areaCity: 41, areaAlpha: 12, areaBeta: 2, areaGamma: 0, areaRetired: 9}
		got, err := e.svc.ListAreaPlanCounts(ctx, testViewer)
		if err != nil {
			t.Fatal(err)
		}
		want := []AreaPlanCount{
			{AreaID: areaCity, Count: NearbyCount{Plans: 40}},
			{AreaID: areaAlpha, Count: NearbyCount{Plans: 12}},
			{AreaID: areaBeta, Count: NearbyCount{Few: true}},
		}
		if fmt.Sprint(got) != fmt.Sprint(want) {
			t.Errorf("counts = %+v, want %+v", got, want)
		}
		for _, q := range e.repo.cqueries {
			if !q.From.Equal(e.now.Add(-StartedGrace)) || q.Limit != nearbyCountCap || (q.AreaID == "") == (q.CityID == "") {
				t.Errorf("query = %+v", q)
			}
		}
	})

	t.Run("a city without plans: its areas are not asked about", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countBy = map[string]int64{}
		got, err := e.svc.ListAreaPlanCounts(ctx, testViewer)
		if err != nil || len(got) != 0 {
			t.Fatalf("counts = %v, %v", got, err)
		}
		for _, q := range e.repo.cqueries {
			if q.AreaID != "" {
				t.Errorf("area query = %+v", q)
			}
		}
	})

	t.Run("one count for everyone until it is ten minutes old", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countBy = map[string]int64{areaCity: 6}
		var wg sync.WaitGroup
		for i := range 8 {
			wg.Go(func() {
				if _, err := e.svc.ListAreaPlanCounts(ctx, fmt.Sprintf("viewer-%d", i)); err != nil {
					t.Error(err)
				}
			})
		}
		wg.Wait()
		asked := len(e.repo.cqueries)
		e.now = e.now.Add(areaCountsTTL - time.Second)
		if _, err := e.svc.ListAreaPlanCounts(ctx, testViewer); err != nil || len(e.repo.cqueries) != asked {
			t.Fatalf("asked %d then %d, %v", asked, len(e.repo.cqueries), err)
		}
		e.now = e.now.Add(time.Second)
		e.repo.countBy[areaCity] = 7
		got, err := e.svc.ListAreaPlanCounts(ctx, testViewer)
		if err != nil || len(got) != 1 || got[0].Count.Plans != 7 {
			t.Fatalf("after ten minutes: %+v, %v", got, err)
		}
	})

	t.Run("a failed refresh keeps the last answer; a first failure is an error", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countErr = errors.New("down")
		if _, err := e.svc.ListAreaPlanCounts(ctx, testViewer); err == nil {
			t.Fatal("no error")
		}
		e.repo.countErr, e.repo.countBy = nil, map[string]int64{areaCity: 6}
		if _, err := e.svc.ListAreaPlanCounts(ctx, testViewer); err != nil {
			t.Fatal(err)
		}
		e.repo.countErr = errors.New("down")
		e.now = e.now.Add(areaCountsTTL)
		got, err := e.svc.ListAreaPlanCounts(ctx, testViewer)
		if err != nil || len(got) != 1 {
			t.Fatalf("counts = %+v, %v", got, err)
		}
	})

	t.Run("an index that is not ready: no counts, no error", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countErr = fmt.Errorf("x: %w", ErrNearbyIndex)
		got, err := e.svc.ListAreaPlanCounts(ctx, testViewer)
		if err != nil || len(got) != 0 {
			t.Fatalf("counts = %+v, %v", got, err)
		}
	})

	t.Run("a caller who gives up does not spoil it for the others", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		e.repo.countBy = map[string]int64{areaCity: 6}
		gone, cancel := context.WithCancel(ctx)
		cancel()
		_, _ = e.svc.ListAreaPlanCounts(gone, testViewer) // answered or cancelled, whichever came first
		if got, err := e.svc.ListAreaPlanCounts(ctx, testViewer); err != nil || len(got) != 1 {
			t.Fatalf("counts = %+v, %v", got, err)
		}
	})

	t.Run("the gates (handler)", func(t *testing.T) {
		t.Parallel()
		e, _ := newAreaEnv(t)
		srv := NewServer(e.flags, e.svc)
		call := func() (*connect.Response[beaconsv1.ListAreaPlanCountsResponse], error) {
			return srv.ListAreaPlanCounts(authn.WithClaims(ctx, authn.Claims{UID: testViewer}), connect.NewRequest(&beaconsv1.ListAreaPlanCountsRequest{}))
		}
		e.repo.countBy = map[string]int64{areaCity: 6, areaAlpha: 1}
		res, err := call()
		if err != nil {
			t.Fatal(err)
		}
		if c := res.Msg.GetCounts(); len(c) != 2 || c[0].GetAreaId() != areaCity || c[0].GetCount().GetPlans() != 6 || !c[1].GetCount().GetFew() {
			t.Errorf("counts = %v", c)
		}
		asked := len(e.repo.cqueries)
		e.now = e.now.Add(time.Hour)
		e.flags.on[location.FlagName] = false
		_, err = call()
		assertDisabled(t, err, location.FlagName)
		e.flags.off[FlagName] = true
		_, err = call()
		assertDisabled(t, err, FlagName)
		if len(e.repo.cqueries) != asked {
			t.Error("a read ran")
		}
	})
}
