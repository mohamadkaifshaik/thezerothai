// engagement_notice_outbox.go keeps a like's or repost's notification when its Pub/Sub publish fails (E-03). The
// publish runs after the like commits, so a failed publish used to lose the notice for good: a client retry is a
// replay and never notifies. Now a failed publish stages one engagement_notice outbox item in its own small commit;
// the outbox sweep re-emits it with the original time (so it lands in the same hourly like row). A publish that
// succeeds writes nothing extra.
package apiserver

import (
	"context"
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

// engagementNoticeOutboxKind is the outbox kind of a like or repost notice whose publish failed.
const engagementNoticeOutboxKind = "engagement_notice"

// engagementNoticeStageTimeout bounds the one commit that stages a failed notice (the like has already committed).
const engagementNoticeStageTimeout = 3 * time.Second

// engagementNotice is the outbox payload: who did what to whose post, and when. Only ids, never content.
type engagementNotice struct {
	Type         string `json:"type"`
	ActorUID     string `json:"actorUid"`
	RecipientUID string `json:"recipientUid"`
	PostID       string `json:"postId"`
	AtMillis     int64  `json:"atMillis"`
}

func (w engagementNotice) validate() error {
	t := notifications.Type(w.Type)
	if t != notifications.TypeLike && t != notifications.TypeRepost {
		return errors.New("engagement notice: type must be like or repost")
	}
	if !platformids.ValidUID(w.ActorUID) || !platformids.ValidUID(w.RecipientUID) || !platformids.ValidPostID(w.PostID) || w.AtMillis <= 0 {
		return errors.New("engagement notice: invalid actor, recipient, post or time")
	}
	return nil
}

func (w engagementNotice) event() notifications.Event {
	return notifications.Event{
		Type: notifications.Type(w.Type), ActorID: w.ActorUID, RecipientIDs: []string{w.RecipientUID}, PostID: w.PostID,
		At: time.UnixMilli(w.AtMillis).UTC(),
	}
}

// engagementNoticeEntry builds the outbox entry of a failed notice. The key is type, post and actor, so a second
// failure of the same notice re-arms the one item instead of adding another.
func engagementNoticeEntry(e notifications.Event) (outbox.Entry, error) {
	if len(e.RecipientIDs) != 1 {
		return outbox.Entry{}, errors.New("engagement notice: want exactly one recipient")
	}
	w := engagementNotice{Type: string(e.Type), ActorUID: e.ActorID, RecipientUID: e.RecipientIDs[0], PostID: e.PostID, AtMillis: e.At.UnixMilli()}
	if err := w.validate(); err != nil {
		return outbox.Entry{}, err
	}
	data, err := json.Marshal(w)
	if err != nil {
		return outbox.Entry{}, fmt.Errorf("engagement notice: encode: %w", err)
	}
	return outbox.Entry{Kind: engagementNoticeOutboxKind, Key: w.Type + "_" + w.PostID + "_" + w.ActorUID, UID: w.ActorUID, Payload: data}, nil
}

// outboxStager is the one method of *outbox.Outbox the retry needs.
type outboxStager interface {
	Stage(b store.Batch, e outbox.Entry) error
}

// engagementNoticeRetry stages a failed notice. A nil *engagementNoticeRetry stages nothing (readonly mode, tests).
type engagementNoticeRetry struct {
	ob     outboxStager
	commit func(ctx context.Context, build func(store.Batch) error) error
	log    *slog.Logger
}

// newEngagementNoticeRetry builds the retry over client's batches. readOnly returns nil (DEGRADED_MODE=readonly writes
// nothing).
func newEngagementNoticeRetry(client *firestore.Client, ob outboxStager, readOnly bool, log *slog.Logger) *engagementNoticeRetry {
	if readOnly || client == nil || ob == nil {
		return nil
	}
	return &engagementNoticeRetry{ob: ob, log: log, commit: func(ctx context.Context, build func(store.Batch) error) error {
		b := store.NewFirestoreBatch(client)
		if err := build(b); err != nil {
			return err
		}
		return b.Commit(ctx)
	}}
}

// stage records e for the sweep. Its failure is logged: the notice is then lost, as it was before the outbox.
func (r *engagementNoticeRetry) stage(ctx context.Context, e notifications.Event) {
	if r == nil {
		return
	}
	entry, err := engagementNoticeEntry(e)
	if err == nil {
		ctx, cancel := context.WithTimeout(ctx, engagementNoticeStageTimeout)
		defer cancel()
		err = r.commit(ctx, func(b store.Batch) error { return r.ob.Stage(b, entry) })
	}
	if err != nil {
		r.log.WarnContext(ctx, "engagement_notice_stage_failed", append([]any{"type", string(e.Type), "actor_hash", logger.HashUID(e.ActorID), "err", logger.ScrubErr(err, e.ActorID)}, logger.TraceAttrs(ctx)...)...)
		return
	}
	r.log.InfoContext(ctx, "engagement_notice_staged", append([]any{"type", string(e.Type), "actor_hash", logger.HashUID(e.ActorID)}, logger.TraceAttrs(ctx)...)...)
}

// engagementNoticeOutboxHandler re-emits a staged notice. The fan-out is idempotent per (type, actor, post, hour), so
// a notice that did reach Pub/Sub after all is a harmless duplicate. A malformed payload is logged and dropped.
func engagementNoticeOutboxHandler(slot *emitterSlot, log *slog.Logger) outbox.Handler {
	return func(ctx context.Context, it outbox.Item) error {
		var w engagementNotice
		if err := json.Unmarshal(it.Payload, &w); err != nil || w.validate() != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		if err := slot.emitErr(ctx, w.event()); err != nil {
			return logger.RedactErr(fmt.Errorf("engagement notice re-emit: %w", err), w.ActorUID)
		}
		return nil
	}
}
