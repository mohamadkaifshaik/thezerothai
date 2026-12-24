package apiserver

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

type activityPlans struct {
	rows []beacons.Beacon
	err  error
	got  beacons.ListQuery
}

func (p *activityPlans) ListByAudience(_ context.Context, q beacons.ListQuery) ([]beacons.Beacon, error) {
	p.got = q
	return p.rows, p.err
}

func TestCommunityActivity_ComingPlansLeavesHiddenOnesOut(t *testing.T) {
	plans := &activityPlans{rows: []beacons.Beacon{{ID: "1"}, {ID: "2", Hidden: true}, {ID: "3"}}}
	a := communityActivity{plans: plans}
	from := time.Date(2026, 12, 24, 9, 0, 0, 0, time.UTC)
	n, err := a.ComingPlans(context.Background(), "c", from, from.Add(time.Hour), 20)
	if err != nil || n != 2 {
		t.Errorf("= %d, %v; want 2", n, err)
	}
	if want := (beacons.ListQuery{CommunityID: "c", From: from, Before: from.Add(time.Hour), Limit: 20}); plans.got != want {
		t.Errorf("query = %+v", plans.got)
	}
	plans.err = errors.New("down")
	if _, err := a.ComingPlans(context.Background(), "c", from, from, 20); err == nil {
		t.Error("the failure was lost")
	}
}

func TestCommunityActivity_PlansForFollowsTheFlag(t *testing.T) {
	for _, mode := range []flags.Mode{flags.On, flags.Off} {
		a := communityActivity{flags: flags.NewRegistry(flags.Spec{Name: beacons.FlagName, Mode: mode})}
		if got := a.PlansFor("u"); got != (mode == flags.On) {
			t.Errorf("%v = %v", mode, got)
		}
	}
}
