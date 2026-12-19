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
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	noticePost  = "0000000000000000042"
	noticeActor = "actor-1"
	noticeOwner = "owner-1"
)

// failingEmitter fails its first `fail` calls and records every event.
type failingEmitter struct {
	fail   int
	events []notifications.Event
}

func (f *failingEmitter) Emit(_ context.Context, e notifications.Event) error {
	f.events = append(f.events, e)
	if len(f.events) <= f.fail {
		return errors.New("pubsub unavailable")
	}
	return nil
}

// recordStager records staged entries (the batch is not used).
type recordStager struct{ entries []outbox.Entry }

func (r *recordStager) Stage(_ store.Batch, e outbox.Entry) error {
	if err := e.Validate(); err != nil {
		return err
	}
	r.entries = append(r.entries, e)
	return nil
}

func newTestRetry(st outboxStager, commitErr error, logs *bytes.Buffer) *engagementNoticeRetry {
	return &engagementNoticeRetry{
		ob:  st,
		log: slog.New(slog.NewJSONHandler(logs, nil)),
		commit: func(_ context.Context, build func(store.Batch) error) error {
			if err := build(nil); err != nil {
				return err
			}
			return commitErr
		},
	}
}

func TestEngagementNotifier_StagesOnlyAFailedPublish(t *testing.T) {
	at := time.Date(2026, 12, 16, 10, 30, 0, 0, time.UTC)
	post := &posts.Post{ID: noticePost, AuthorID: noticeOwner}
	em := &failingEmitter{fail: 1}
	st := &recordStager{}
	n := engagementNotifier{slot: &emitterSlot{em: em}, retry: newTestRetry(st, nil, &bytes.Buffer{})}

	n.Liked(context.Background(), noticeActor, post, at)        // publish fails: staged
	n.Reposted(context.Background(), noticeActor, post, "", at) // publish succeeds: nothing staged
	n.Liked(context.Background(), noticeOwner, post, at)        // own post: no notice at all

	if len(em.events) != 2 {
		t.Fatalf("emits = %d, want 2", len(em.events))
	}
	if len(st.entries) != 1 {
		t.Fatalf("staged = %d, want 1 (only the failed publish)", len(st.entries))
	}
	e := st.entries[0]
	if e.Kind != engagementNoticeOutboxKind || e.Key != "like_"+noticePost+"_"+noticeActor || e.UID != noticeActor {
		t.Fatalf("entry = %+v", e)
	}
	var w engagementNotice
	if err := json.Unmarshal(e.Payload, &w); err != nil {
		t.Fatal(err)
	}
	if w.RecipientUID != noticeOwner || w.PostID != noticePost || w.AtMillis != at.UnixMilli() || w.Type != string(notifications.TypeLike) {
		t.Fatalf("payload = %+v", w)
	}
}

func TestEngagementNotifier_NilRetryKeepsBestEffort(t *testing.T) {
	em := &failingEmitter{fail: 1}
	n := engagementNotifier{slot: &emitterSlot{em: em}}
	n.Liked(context.Background(), noticeActor, &posts.Post{ID: noticePost, AuthorID: noticeOwner}, time.Now())
	if len(em.events) != 1 {
		t.Fatalf("emits = %d, want 1", len(em.events))
	}
}

func TestEngagementNoticeRetry_StageFailureIsLogged(t *testing.T) {
	logs := &bytes.Buffer{}
	r := newTestRetry(&recordStager{}, errors.New("unavailable"), logs)
	r.stage(context.Background(), notifications.Event{Type: notifications.TypeLike, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, PostID: noticePost, At: time.Now()})
	if !strings.Contains(logs.String(), "engagement_notice_stage_failed") {
		t.Fatalf("logs = %s", logs.String())
	}
	// An event that cannot be an engagement notice is logged, not staged.
	logs.Reset()
	st := &recordStager{}
	r = newTestRetry(st, nil, logs)
	r.stage(context.Background(), notifications.Event{Type: notifications.TypeFollow, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, At: time.Now()})
	if len(st.entries) != 0 || !strings.Contains(logs.String(), "engagement_notice_stage_failed") {
		t.Fatalf("staged = %d, logs = %s", len(st.entries), logs.String())
	}
}

func TestNewEngagementNoticeRetry_ReadOnlyStagesNothing(t *testing.T) {
	if r := newEngagementNoticeRetry(nil, &recordStager{}, true, slog.Default()); r != nil {
		t.Fatal("readonly mode must not stage")
	}
	var r *engagementNoticeRetry
	r.stage(context.Background(), notifications.Event{}) // a nil retry is a no-op
}

func TestEngagementNoticeOutboxHandler(t *testing.T) {
	at := time.Date(2026, 12, 16, 10, 30, 0, 0, time.UTC)
	entry, err := engagementNoticeEntry(notifications.Event{Type: notifications.TypeRepost, ActorID: noticeActor, RecipientIDs: []string{noticeOwner}, PostID: noticePost, At: at})
	if err != nil {
		t.Fatal(err)
	}
	logs := &bytes.Buffer{}

	// A failed re-emit keeps the item for the next backoff step.
	em := &failingEmitter{fail: 1}
	h := engagementNoticeOutboxHandler(&emitterSlot{em: em}, slog.New(slog.NewJSONHandler(logs, nil)))
	if err := h(context.Background(), outbox.Item{Entry: entry}); err == nil {
		t.Fatal("a failed re-emit must return an error")
	}
	// The next sweep delivers it with the original time (the same hourly row).
	if err := h(context.Background(), outbox.Item{Entry: entry}); err != nil {
		t.Fatal(err)
	}
	got := em.events[1]
	if got.Type != notifications.TypeRepost || got.ActorID != noticeActor || got.PostID != noticePost || !got.At.Equal(at) || len(got.RecipientIDs) != 1 || got.RecipientIDs[0] != noticeOwner {
		t.Fatalf("re-emitted = %+v", got)
	}

	// A malformed payload is logged and dropped (nil), never retried.
	bad := outbox.Item{Entry: outbox.Entry{Kind: engagementNoticeOutboxKind, Key: "x", UID: noticeActor, Payload: []byte(`{"type":"follow"}`)}}
	if err := h(context.Background(), bad); err != nil {
		t.Fatalf("malformed payload err = %v, want nil", err)
	}
	if !strings.Contains(logs.String(), "malformed_payload") {
		t.Fatalf("logs = %s", logs.String())
	}
}
