// notification_event_outbox.go keeps a notification whose Pub/Sub publish failed (audit P1-1). Every producer that goes
// through emitterSlot.emit (follows, mentions, replies, quotes, follow requests and accepts, beacon requests and accepts,
// the community types) used to lose the notice for good on a publish error or timeout: the producer had already
// committed, and a client retry is a replay that never notifies. Now a failed publish stages one notification_event
// outbox item in its own small commit, and the outbox sweep re-emits it with the original time.
//
// Re-emitting is safe because the fan-out is idempotent per row id (deterministic per type, actor and subject, and per
// hour or commit time where the id says so): a notice that did reach Pub/Sub after all is a duplicate that writes and
// pushes nothing. The push-only messaging types are never staged (a late "new message" push is noise; the app syncs on
// open), and like and repost keep their own engagement_notice kind (engagement_notice_outbox.go). Only ids are stored,
// never content.
package apiserver

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	platformids "github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// notificationEventOutboxKind is the outbox kind of a row-bearing notification event whose publish failed.
const notificationEventOutboxKind = "notification_event"

// notificationEventStageTimeout bounds the one commit that stages a failed event (the producer has already committed).
const notificationEventStageTimeout = 3 * time.Second

// notificationEventNotice is the outbox payload: who did what to whom, about which subject, and when. Ids and times only.
type notificationEventNotice struct {
	Type          string   `json:"type"`
	ActorUID      string   `json:"actorUid"`
	RecipientUIDs []string `json:"recipientUids"`
	PostID        string   `json:"postId,omitempty"`
	BeaconID      string   `json:"beaconId,omitempty"`
	CommunityID   string   `json:"communityId,omitempty"`
	// The start of a plan before and after an edit that moved it (Unix ms); absent on every other event.
	PreviousStartMillis int64 `json:"previousStartMillis,omitempty"`
	StartMillis         int64 `json:"startMillis,omitempty"`
	AtMillis            int64 `json:"atMillis"`
}

func (w notificationEventNotice) validate() error {
	t := notifications.Type(w.Type)
	switch {
	case !t.Valid() || t.PushOnly():
		return errors.New("notification event: type must be a known row-bearing type")
	case !platformids.ValidUID(w.ActorUID) || w.AtMillis <= 0:
		return errors.New("notification event: invalid actor or time")
	case len(w.RecipientUIDs) == 0 || len(w.RecipientUIDs) > notifications.MaxRecipientsPerEmit:
		return errors.New("notification event: invalid recipient count")
	case w.PostID != "" && !platformids.ValidPostID(w.PostID),
		w.BeaconID != "" && !platformids.ValidBeaconID(w.BeaconID),
		w.CommunityID != "" && !platformids.ValidPostID(w.CommunityID):
		return errors.New("notification event: invalid subject id")
	}
	for _, r := range w.RecipientUIDs {
		if !platformids.ValidUID(r) {
			return errors.New("notification event: invalid recipient")
		}
	}
	return nil
}

func (w notificationEventNotice) event() notifications.Event {
	e := notifications.Event{
		Type: notifications.Type(w.Type), ActorID: w.ActorUID, RecipientIDs: w.RecipientUIDs, PostID: w.PostID,
		BeaconID: w.BeaconID, CommunityID: w.CommunityID, At: time.UnixMilli(w.AtMillis).UTC(),
	}
	if w.PreviousStartMillis != 0 && w.StartMillis != 0 {
		e.PreviousStartAt, e.StartAt = time.UnixMilli(w.PreviousStartMillis).UTC(), time.UnixMilli(w.StartMillis).UTC()
	}
	return e
}

// notificationEventEntry builds the outbox entry of a failed event. The key is the type and a digest of the payload, so
// a second failure of the same event re-arms the one item instead of adding another. A zero event time is stamped now:
// the emitter would stamp it the same way, and the re-emit must keep the time the action happened.
func notificationEventEntry(e notifications.Event, now time.Time) (outbox.Entry, error) {
	at := e.At
	if at.IsZero() {
		at = now
	}
	w := notificationEventNotice{
		Type: string(e.Type), ActorUID: e.ActorID, RecipientUIDs: e.RecipientIDs, PostID: e.PostID, BeaconID: e.BeaconID,
		CommunityID: e.CommunityID, AtMillis: at.UnixMilli(),
	}
	if !e.PreviousStartAt.IsZero() && !e.StartAt.IsZero() {
		w.PreviousStartMillis, w.StartMillis = e.PreviousStartAt.UnixMilli(), e.StartAt.UnixMilli()
	}
	if err := w.validate(); err != nil {
		return outbox.Entry{}, err
	}
	data, err := json.Marshal(w)
	if err != nil {
		return outbox.Entry{}, fmt.Errorf("notification event: encode: %w", err)
	}
	sum := sha256.Sum256(data)
	return outbox.Entry{Kind: notificationEventOutboxKind, Key: w.Type + "_" + hex.EncodeToString(sum[:16]), UID: w.ActorUID, Payload: data}, nil
}

// notificationEventRetry stages a failed event. A nil *notificationEventRetry stages nothing (readonly mode, tests).
type notificationEventRetry struct {
	ob     outboxStager
	commit func(ctx context.Context, build func(store.Batch) error) error
	log    *slog.Logger
	now    func() time.Time
}

// newNotificationEventRetry builds the retry over client's batches. readOnly returns nil (DEGRADED_MODE=readonly writes
// nothing).
func newNotificationEventRetry(client *firestore.Client, ob outboxStager, readOnly bool, log *slog.Logger) *notificationEventRetry {
	if readOnly || client == nil || ob == nil {
		return nil
	}
	return &notificationEventRetry{ob: ob, log: log, now: time.Now, commit: func(ctx context.Context, build func(store.Batch) error) error {
		b := store.NewFirestoreBatch(client)
		if err := build(b); err != nil {
			return err
		}
		return b.Commit(ctx)
	}}
}

// stage records e for the sweep. A push-only type is not staged. Its failure is logged: the event is then lost, as it
// was before the outbox. The commit runs on a context detached from the producer's cancellation (a publish that failed
// on the request deadline would otherwise fail the stage too), bounded by notificationEventStageTimeout.
func (r *notificationEventRetry) stage(ctx context.Context, e notifications.Event) {
	if r == nil || e.Type.PushOnly() {
		return
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), notificationEventStageTimeout)
	defer cancel()
	entry, err := notificationEventEntry(e, r.now())
	if err == nil {
		err = r.commit(ctx, func(b store.Batch) error { return r.ob.Stage(b, entry) })
	}
	if err != nil {
		r.log.WarnContext(ctx, "notification_event_stage_failed", append([]any{"type", string(e.Type), "actor_hash", logger.HashUID(e.ActorID), "err", logger.ScrubErr(err, append([]string{e.ActorID}, e.RecipientIDs...)...)}, logger.TraceAttrs(ctx)...)...)
		return
	}
	r.log.InfoContext(ctx, "notification_event_staged", append([]any{"type", string(e.Type), "actor_hash", logger.HashUID(e.ActorID), "recipients", len(e.RecipientIDs)}, logger.TraceAttrs(ctx)...)...)
}

// notificationEventOutboxHandler re-emits a staged event through emitErr (never emit, which would stage it again). A
// malformed payload is logged and dropped.
func notificationEventOutboxHandler(slot *emitterSlot, log *slog.Logger) outbox.Handler {
	return func(ctx context.Context, it outbox.Item) error {
		var w notificationEventNotice
		if err := json.Unmarshal(it.Payload, &w); err != nil || w.validate() != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		if err := slot.emitErr(ctx, w.event()); err != nil {
			return logger.RedactErr(fmt.Errorf("notification event re-emit: %w", err), append([]string{w.ActorUID}, w.RecipientUIDs...)...)
		}
		return nil
	}
}
