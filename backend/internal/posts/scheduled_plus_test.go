package posts

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Scheduling is a Plus ability: creating and editing need it, everything that cleans up or publishes what was accepted
// does not.

func noPlus(context.Context, string) error {
	return apierr.SubscriptionRequired(ScheduledPostsPlusFeature)
}

func assertNeedsPlus(t *testing.T, err error) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodePermissionDenied ||
		ae.Reason != commonv1.ErrorReason_ERROR_REASON_SUBSCRIPTION_REQUIRED || ae.Metadata["feature"] != "scheduled_posts" {
		t.Fatalf("err = %v; want PERMISSION_DENIED + SUBSCRIPTION_REQUIRED, feature=scheduled_posts", err)
	}
}

func TestSchedule_NeedsPlus(t *testing.T) {
	outage := connect.NewError(connect.CodeUnavailable, errors.New("subscription verification unavailable"))
	for _, tc := range []struct {
		name   string
		access func(context.Context, string) error
		check  func(*testing.T, error)
		stored int
	}{
		{"Free", noPlus, assertNeedsPlus, 0},
		{"billing not configured", nil, assertNeedsPlus, 0},
		{"provider outage is not \"get Plus\"", func(context.Context, string) error { return outage }, func(t *testing.T, err error) {
			t.Helper()
			if errCode(err) != connect.CodeUnavailable {
				t.Fatalf("err = %v; want UNAVAILABLE", err)
			}
		}, 0},
		{"Plus", allowScheduling, func(t *testing.T, err error) {
			t.Helper()
			if err != nil {
				t.Fatal(err)
			}
		}, 1},
	} {
		t.Run(tc.name, func(t *testing.T) {
			e := newSchedSvcEnv()
			e.svc.scheduleAccess = tc.access
			_, err := e.schedule(e.validIn())
			tc.check(t, err)
			if got := len(e.repo.docs[schedUID]); got != tc.stored {
				t.Fatalf("stored %d items, want %d", got, tc.stored)
			}
		})
	}
}

func TestSchedule_AsksForTheCaller(t *testing.T) {
	e := newSchedSvcEnv()
	var asked []string
	e.svc.scheduleAccess = func(_ context.Context, uid string) error { asked = append(asked, uid); return nil }
	if _, err := e.schedule(e.validIn()); err != nil {
		t.Fatal(err)
	}
	if len(asked) != 1 || asked[0] != schedUID {
		t.Fatalf("asked for %v, want the caller once", asked)
	}
}

// A retry of a schedule that succeeded must find its item even if Plus ended, or the billing provider went down, meanwhile.
func TestSchedule_ReplayAfterALapseAnswersTheStoredItem(t *testing.T) {
	e := newSchedSvcEnv()
	in := e.validIn()
	first, err := e.schedule(in)
	if err != nil {
		t.Fatal(err)
	}
	e.svc.scheduleAccess = noPlus
	again, err := e.schedule(in)
	if err != nil || again.ID != first.ID || again.Draft == nil {
		t.Fatalf("replay after a lapse = %+v, %v; want the stored item", again, err)
	}
	in.IdempotencyKey = schedKeyFor(2)
	_, err = e.schedule(in)
	assertNeedsPlus(t, err)
}

func TestScheduledAfterALapse_EditIsRefusedAndTheRestWorks(t *testing.T) {
	e, pub := newEditEnv()
	publish, cancel := e.pendingAt(1, e.clock.Add(time.Hour)), e.pendingAt(2, e.clock.Add(2*time.Hour))
	e.repo.docs[schedUID] = append(e.repo.docs[schedUID], publish, cancel)
	e.svc.scheduleAccess = noPlus

	text := "edited"
	_, err := e.svc.UpdateScheduled(e.ctx(), schedUID, UpdateScheduledInput{IdempotencyKey: schedKeyFor(3), ScheduledID: publish.ID, Text: &text})
	assertNeedsPlus(t, err)
	if e.repo.updates != 0 || e.repo.stored(schedUID, publish.ID).Draft.Text != "x" {
		t.Fatal("a refused edit reached the store")
	}

	page, err := e.svc.ListScheduled(e.ctx(), schedUID, 0, "")
	if err != nil || len(page.Items) != 2 {
		t.Fatalf("list after a lapse = %d items, %v; want 2", len(page.Items), err)
	}
	if p, err := e.svc.CancelScheduled(e.ctx(), schedUID, schedKeyFor(4), cancel.ID); err != nil || p.Status != ScheduledCancelled {
		t.Fatalf("cancel after a lapse = %+v, %v", p, err)
	}
	if p, err := e.svc.PublishScheduledNow(e.ctx(), schedUID, schedKeyFor(5), publish.ID, true); err != nil || p.Status != ScheduledPublished || len(pub.calls) != 1 {
		t.Fatalf("post now after a lapse = %+v, %v", p, err)
	}
}

func TestUpdateScheduled_UnknownIDStaysNotFoundWithoutPlus(t *testing.T) {
	e, _ := newEditEnv()
	e.svc.scheduleAccess = noPlus
	text := "edited"
	_, err := e.svc.UpdateScheduled(e.ctx(), schedUID, UpdateScheduledInput{IdempotencyKey: schedKeyFor(1), ScheduledID: "0123456789abcdef0123456789abcdef", Text: &text})
	if errCode(err) != connect.CodeNotFound {
		t.Fatalf("err = %v; want NOT_FOUND", err)
	}
}

// The sweep never asks: a short post accepted while its author paid still goes out after Plus ends.
func TestSweep_PublishesAShortPostAfterALapse(t *testing.T) {
	e := newSweepEnv(t)
	e.svc.scheduleAccess = func(context.Context, string) error {
		t.Error("the sweep asked for scheduling access")
		return apierr.SubscriptionRequired(ScheduledPostsPlusFeature)
	}
	e.dueItem("uid-alice", 1, func(*ScheduledPost) {})
	res, err := e.sweep(context.Background())
	if err != nil || res.Published != 1 {
		t.Fatalf("sweep = %+v, %v; want 1 published", res, err)
	}
}
