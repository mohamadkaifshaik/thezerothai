package apiserver

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const noticeCommunity = "0000000000000000077"

func newTestEventRetry(st outboxStager, commitErr error, logs *bytes.Buffer, now time.Time) *notificationEventRetry {
	return &notificationEventRetry{
		ob:  st,
		log: slog.New(slog.NewJSONHandler(logs, nil)),
		now: func() time.Time { return now },
		commit: func(_ context.Context, build func(store.Batch) error) error {
			if err := build(nil); err != nil {
				return err
			}
			return commitErr
		},
	}
}

// TestEmitterSlot_StagesAFailedRowBearingEvent (P1-1): a follow whose publish fails is staged with its original time;
// one whose publish succeeds stages nothing.
func TestEmitterSlot_StagesAFailedRowBearingEvent(t *testing.T) {
	at := time.Date(2026, 12, 17, 9, 0, 0, 0, time.UTC)
	em := &failingEmitter{fail: 1}
	st := &recordStager{}
	slot := &emitterSlot{em: em, retry: newTestEventRetry(st, nil, &bytes.Buffer{}, at.Add(time.Hour))}
	f := followNotifier{slot: slot}

	f.Followed(context.Background(), noticeActor, noticeOwner, at) // fails: staged
	f.Followed(context.Background(), noticeOwner, noticeActor, at) // succeeds: nothing staged

	if len(st.entries) != 1 {
		t.Fatalf("staged = %d, want 1", len(st.entries))
	}
	e := st.entries[0]
	if e.Kind != notificationEventOutboxKind || e.UID != noticeActor || !strings.HasPrefix(e.Key, "follow_") {
		t.Fatalf("entry = %+v", e)
	}
	var w notificationEventNotice
	if err := json.Unmarshal(e.Payload, &w); err != nil {
		t.Fatal(err)
	}
	if w.Type != string(notifications.TypeFollow) || w.ActorUID != noticeActor || len(w.RecipientUIDs) != 1 || w.RecipientUIDs[0] != noticeOwner || w.AtMillis != at.UnixMilli() {
		t.Fatalf("payload = %+v", w)
	}
	if strings.Contains(string(e.Payload), "text") {
		t.Fatalf("payload must carry ids only: %s", e.Payload)
	}
}

// TestNotificationEventEntry_KeepsThePlansMove: a retried "plan changed" still says from when to when; other events
// carry no times.
func TestNotificationEventEntry_KeepsThePlansMove(t *testing.T) {
	at := time.Date(2026, 12, 17, 9, 0, 0, 0, time.UTC)
	ev := notifications.Event{
		Type: notifications.TypeBeaconUpdated, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, BeaconID: beaconNotifID,
		At: at, PreviousStartAt: at.Add(8 * time.Hour), StartAt: at.Add(9 * time.Hour),
	}
	for _, moved := range []bool{true, false} {
		if !moved {
			ev.PreviousStartAt, ev.StartAt = time.Time{}, time.Time{}
		}
		entry, err := notificationEventEntry(ev, at)
		if err != nil {
			t.Fatal(err)
		}
		if got := strings.Contains(string(entry.Payload), "tartMillis"); got != moved {
			t.Fatalf("payload = %s, times present = %v, want %v", entry.Payload, got, moved)
		}
		var w notificationEventNotice
		if err := json.Unmarshal(entry.Payload, &w); err != nil {
			t.Fatal(err)
		}
		if got := w.event(); !got.PreviousStartAt.Equal(ev.PreviousStartAt) || !got.StartAt.Equal(ev.StartAt) {
			t.Errorf("moved %v: times = %v -> %v", moved, got.PreviousStartAt, got.StartAt)
		}
	}
}

// TestEmitterSlot_NeverStagesMessagingEvents: a late message push is noise, so push-only types stay best effort.
func TestEmitterSlot_NeverStagesMessagingEvents(t *testing.T) {
	st := &recordStager{}
	slot := &emitterSlot{em: &failingEmitter{fail: 5}, retry: newTestEventRetry(st, nil, &bytes.Buffer{}, time.Now())}
	for _, typ := range []notifications.Type{notifications.TypeMessage, notifications.TypeGroupMessage, notifications.TypeMessageSync, notifications.TypeMessageRead, notifications.TypeGroupSync} {
		slot.emit(context.Background(), notifications.Event{Type: typ, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, ConversationID: "0123456789abcdef0123456789abcdef", At: time.Now()})
	}
	if len(st.entries) != 0 {
		t.Fatalf("staged = %d, want 0", len(st.entries))
	}
}

// TestEmitterSlot_NilRetryKeepsBestEffort: tests and readonly builds wire no retry; a failure is still not returned.
func TestEmitterSlot_NilRetryKeepsBestEffort(t *testing.T) {
	em := &failingEmitter{fail: 1}
	(&emitterSlot{em: em}).emit(context.Background(), notifications.Event{Type: notifications.TypeFollow, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}})
	if len(em.events) != 1 {
		t.Fatalf("emits = %d", len(em.events))
	}
	if r := newNotificationEventRetry(nil, &recordStager{}, true, slog.Default()); r != nil {
		t.Fatal("readonly mode must not stage")
	}
}

// TestNotificationEventEntry_SameEventSameKey: a second failure of the same event re-arms one item; a different
// event gets its own.
func TestNotificationEventEntry_SameEventSameKey(t *testing.T) {
	at := time.Date(2026, 12, 17, 9, 0, 0, 0, time.UTC)
	ev := notifications.Event{Type: notifications.TypeCommunityBanned, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, CommunityID: noticeCommunity, At: at}
	a, err := notificationEventEntry(ev, at)
	if err != nil {
		t.Fatal(err)
	}
	b, _ := notificationEventEntry(ev, at)
	ev.At = at.Add(time.Second)
	c, _ := notificationEventEntry(ev, at)
	if a.Key != b.Key || a.Key == c.Key {
		t.Fatalf("keys = %s %s %s", a.Key, b.Key, c.Key)
	}
	if err := a.Validate(); err != nil {
		t.Fatal(err)
	}
}

func TestNotificationEventRetry_StageFailureIsLogged(t *testing.T) {
	logs := &bytes.Buffer{}
	r := newTestEventRetry(&recordStager{}, errors.New("unavailable"), logs, time.Now())
	r.stage(context.Background(), notifications.Event{Type: notifications.TypeFollow, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, At: time.Now()})
	if !strings.Contains(logs.String(), "notification_event_stage_failed") || strings.Contains(logs.String(), noticeOwner) {
		t.Fatalf("logs = %s (want the failure, no raw recipient)", logs.String())
	}
}

// TestNotificationEventRetry_StagesAfterTheProducerContextEnded: a publish that failed on the request deadline must
// still be staged.
func TestNotificationEventRetry_StagesAfterTheProducerContextEnded(t *testing.T) {
	st := &recordStager{}
	r := newTestEventRetry(st, nil, &bytes.Buffer{}, time.Now())
	r.commit = func(ctx context.Context, build func(store.Batch) error) error {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return build(nil)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	r.stage(ctx, notifications.Event{Type: notifications.TypeMention, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, PostID: noticePost, At: time.Now()})
	if len(st.entries) != 1 {
		t.Fatalf("staged = %d, want 1", len(st.entries))
	}
}

func TestNotificationEventOutboxHandler(t *testing.T) {
	at := time.Date(2026, 12, 17, 9, 0, 0, 0, time.UTC)
	entry, err := notificationEventEntry(notifications.Event{Type: notifications.TypeMention, ActorID: noticeActor, RecipientIDs: []string{noticeOwner, "other-1"}, PostID: noticePost, At: at}, at)
	if err != nil {
		t.Fatal(err)
	}
	logs := &bytes.Buffer{}
	em := &failingEmitter{fail: 1}
	h := notificationEventOutboxHandler(&emitterSlot{em: em}, slog.New(slog.NewJSONHandler(logs, nil)))
	if err := h(context.Background(), outbox.Item{Entry: entry}); err == nil {
		t.Fatal("a failed re-emit must return an error")
	}
	if err := h(context.Background(), outbox.Item{Entry: entry}); err != nil {
		t.Fatal(err)
	}
	got := em.events[1]
	if got.Type != notifications.TypeMention || got.PostID != noticePost || !got.At.Equal(at) || strings.Join(got.RecipientIDs, ",") != noticeOwner+",other-1" {
		t.Fatalf("re-emitted = %+v", got)
	}
	for _, payload := range []string{`{"type":"message","actorUid":"a","recipientUids":["b"],"atMillis":1}`, `{"type":"follow"}`, `not json`} {
		bad := outbox.Item{Entry: outbox.Entry{Kind: notificationEventOutboxKind, Key: "x", UID: noticeActor, Payload: []byte(payload)}}
		if err := h(context.Background(), bad); err != nil {
			t.Fatalf("malformed payload %s err = %v, want nil", payload, err)
		}
	}
	if !strings.Contains(logs.String(), "malformed_payload") {
		t.Fatalf("logs = %s", logs.String())
	}
}
