// beacons_wiring.go adapts beacons.Events to notifications.Emitter (docs/beacons-plan.md PR 5): the composition root
// is the one place that knows both the beacon seam and the notification types, like messaging_wiring.go.
package apiserver

import (
	"context"
	"errors"
	"net/http"
	"slices"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1/beaconsv1connect"
	apimoderation "github.com/dzeroth/dzeroth/backend/internal/apiserver/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
)

// beaconNotifier implements beacons.Events: a join request notifies the organiser, an acceptance the requester, a
// cancellation and a change of start, duration or cost every accepted participant. beacons calls it only after a commit that wrote, except Cancelled, which the
// cancellation outbox also re-runs (sweep or replay); the deterministic row id makes that repeat a no-op per recipient.
type beaconNotifier struct{ slot *emitterSlot }

var _ beacons.Events = beaconNotifier{}

func (n beaconNotifier) JoinRequested(ctx context.Context, e beacons.ParticipationEvent) {
	n.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeBeaconRequest, ActorID: e.ParticipantUID, RecipientIDs: []string{e.OrganiserUID}, BeaconID: e.BeaconID, At: e.At,
	})
}

func (n beaconNotifier) RequestAccepted(ctx context.Context, e beacons.ParticipationEvent) {
	n.slot.emit(ctx, notifications.Event{
		Type: notifications.TypeBeaconAccepted, ActorID: e.OrganiserUID, RecipientIDs: []string{e.ParticipantUID}, BeaconID: e.BeaconID, At: e.At,
	})
}

// Cancelled splits the accepted participants into events of at most notifications.MaxRecipientsPerEvent (R24), so each
// chunk's error is its own (the emitter now splits a longer list too, but reports one joined error). Nobody accepted means no event. The type is
// exempt from the per-actor daily recipient cap (notifications.capExempt, B07), so no chunk is dropped for budget.
// Every chunk is emitted even when an earlier one failed; the error joins the failures, so the cancellation outbox
// item stays and a later run emits every chunk again. That re-run is harmless for the chunks that did go out: the row
// id is beacon_cancelled_<beacon> in each recipient's subtree, so the fan-out answers AlreadyExists (no second row and
// no second push).
func (n beaconNotifier) Cancelled(ctx context.Context, e beacons.CancelEvent) error {
	return n.chunked(ctx, notifications.Event{
		Type: notifications.TypeBeaconCancelled, ActorID: e.OrganiserUID, ActorGone: e.HostGone, BeaconID: e.BeaconID, At: e.At,
	}, e.ParticipantUIDs)
}

// Updated (F28) is Cancelled's shape for a change of start, duration or cost: chunks of at most MaxRecipientsPerEvent,
// cap-exempt like the cancellation. The row id is beacon_updated_<beacon>_<edit millis>, so a redelivered chunk is
// AlreadyExists while a later edit is a new row.
func (n beaconNotifier) Updated(ctx context.Context, e beacons.UpdateEvent) error {
	return n.chunked(ctx, notifications.Event{
		Type: notifications.TypeBeaconUpdated, ActorID: e.OrganiserUID, BeaconID: e.BeaconID, At: e.At,
		PreviousStartAt: e.PreviousStartAt, StartAt: e.StartAt,
	}, e.ParticipantUIDs)
}

// chunked emits e to uids, MaxRecipientsPerEvent at a time.
func (n beaconNotifier) chunked(ctx context.Context, e notifications.Event, uids []string) error {
	var errs []error
	for start := 0; start < len(uids); start += notifications.MaxRecipientsPerEvent {
		end := min(start+notifications.MaxRecipientsPerEvent, len(uids))
		e.RecipientIDs = slices.Clone(uids[start:end])
		if err := n.slot.emitErr(ctx, e); err != nil {
			errs = append(errs, err)
		}
	}
	return errors.Join(errs...)
}

// registerBeacons binds the moderation and messaging readers before serving Beacon RPCs.
func registerBeacons(routes *routeTable, reports *apimoderation.LateBeaconLookup, suggestions *latePlanMates, deps beacons.Deps) (beacons.Service, error) {
	svc := beacons.New(deps)
	reporter, ok := svc.(beacons.BeaconReporter)
	if !ok {
		return nil, errors.New("beacons service does not implement BeaconReporter")
	}
	mates, ok := svc.(planCoParticipants)
	if !ok {
		return nil, errors.New("beacons service does not implement RecentCoParticipants and InLivePlan")
	}
	reports.R = reporter
	suggestions.src = mates
	server := beacons.NewServer(deps.Flags, svc)
	routes.connect(func(o ...connect.HandlerOption) (string, http.Handler) {
		return beaconsv1connect.NewBeaconServiceHandler(server, o...)
	})
	return svc, nil
}
