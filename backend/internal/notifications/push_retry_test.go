package notifications

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
)

// envelopeAt is envelope with an explicit Pub/Sub delivery attempt.
func envelopeAt(t *testing.T, data []byte, attempt int) *http.Request {
	t.Helper()
	body, err := json.Marshal(map[string]any{
		"message":         map[string]any{"data": base64.StdEncoding.EncodeToString(data), "messageId": "m-1"},
		"deliveryAttempt": attempt,
	})
	mustNoErr(t, err)
	return httptest.NewRequest(http.MethodPost, "/internal/pubsub/notifications-fanout", bytes.NewReader(body))
}

func followEvent(t *testing.T) []byte {
	t.Helper()
	b, err := encodeEvent(Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0})
	mustNoErr(t, err)
	return b
}

// TestPushRetry_TransientFailureIsRedeliveredAndPushedOnce (P1-2): a push that reached no device because FCM was
// unavailable marks the row and asks for a redelivery; the redelivery finds the duplicate row, pushes, and clears the
// marker; a third delivery pushes nothing.
func TestPushRetry_TransientFailureIsRedeliveredAndPushedOnce(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	r.sender.coded = map[string]string{"tok-1": "UNAVAILABLE"}

	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 1))
	if w.Code != http.StatusInternalServerError {
		t.Fatalf("attempt 1: code = %d, want a redelivery", w.Code)
	}
	if !r.repo.pending["bob/follow_alice"] || len(r.repo.rows["bob"]) != 1 {
		t.Fatalf("pending = %v rows = %v", r.repo.pending, r.repo.rows)
	}

	r.sender.coded = nil // FCM is back
	w = httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 2))
	if w.Code != http.StatusNoContent {
		t.Fatalf("attempt 2: code = %d", w.Code)
	}
	if len(r.sender.sent) != 1 || r.repo.pending["bob/follow_alice"] {
		t.Fatalf("sent = %d pending = %v, want one push and the marker cleared", len(r.sender.sent), r.repo.pending)
	}

	w = httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 3))
	if w.Code != http.StatusNoContent || len(r.sender.sent) != 1 {
		t.Fatalf("attempt 3: code = %d sent = %d, want no second push", w.Code, len(r.sender.sent))
	}
}

// TestPushRetry_TimeRunningOutStillOwesThePush: when the delivery's time runs out during the send, the row is there but
// the push is not, so the mark that owes it must be written all the same. Without it the redelivery sees only a
// duplicate row and nobody is ever told.
func TestPushRetry_TimeRunningOutStillOwesThePush(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	ctx, cancel := context.WithCancel(context.Background())
	r.sender.coded = map[string]string{"tok-1": "UNKNOWN"}
	r.sender.onSend = cancel

	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 1).WithContext(ctx))
	if w.Code != http.StatusInternalServerError || !r.repo.pending["bob/follow_alice"] {
		t.Fatalf("code = %d pending = %v, want a redelivery that owes the push", w.Code, r.repo.pending)
	}

	r.sender.coded, r.sender.onSend = nil, nil
	w = httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 2))
	if w.Code != http.StatusNoContent || len(r.sender.sent) != 1 {
		t.Fatalf("redelivery: code = %d sent = %d, want the push", w.Code, len(r.sender.sent))
	}
}

// TestPushRetry_NoRetryWhenAnyDeviceGotIt: one device reached means no redelivery (no device may see it twice).
func TestPushRetry_NoRetryWhenAnyDeviceGotIt(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	r.addDevice("bob", "dev-2", "tok-2")
	r.sender.coded = map[string]string{"tok-1": "UNAVAILABLE"}
	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 1))
	if w.Code != http.StatusNoContent || len(r.repo.pending) != 0 || len(r.sender.sent) != 1 {
		t.Fatalf("code = %d pending = %v sent = %d", w.Code, r.repo.pending, len(r.sender.sent))
	}
}

// TestPushRetry_ConfigErrorsAreNotRetried: INVALID_ARGUMENT or an auth error fails every attempt the same way.
func TestPushRetry_ConfigErrorsAreNotRetried(t *testing.T) {
	for _, code := range []string{"INVALID_ARGUMENT", "THIRD_PARTY_AUTH_ERROR", "PERMISSION_DENIED", "UNAUTHENTICATED"} {
		t.Run(code, func(t *testing.T) {
			r := newRig(t, nil)
			r.addDevice("bob", "dev-1", "tok-1")
			r.sender.coded = map[string]string{"tok-1": code}
			w := httptest.NewRecorder()
			r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 1))
			if w.Code != http.StatusNoContent || len(r.repo.pending) != 0 {
				t.Fatalf("code = %d pending = %v", w.Code, r.repo.pending)
			}
		})
	}
}

// TestPushRetry_LastAttemptAcknowledges: from MaxPushRetryAttempts on, an FCM outage never dead-letters the event; a
// still-owed push is given up and its marker cleared.
func TestPushRetry_LastAttemptAcknowledges(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	r.sender.coded = map[string]string{"tok-1": "UNAVAILABLE"}
	for attempt := 1; attempt < MaxPushRetryAttempts; attempt++ {
		w := httptest.NewRecorder()
		r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), attempt))
		if w.Code != http.StatusInternalServerError {
			t.Fatalf("attempt %d: code = %d, want a redelivery", attempt, w.Code)
		}
	}
	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), MaxPushRetryAttempts))
	if w.Code != http.StatusNoContent || len(r.repo.pending) != 0 {
		t.Fatalf("last attempt: code = %d pending = %v", w.Code, r.repo.pending)
	}
}

// TestPushRetry_InlineAndLikesNeverRetry: inline delivery (Deliver) has nothing to redeliver it, and a like's duplicate
// is a fold, which never reads the marker.
func TestPushRetry_InlineAndLikesNeverRetry(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	r.sender.coded = map[string]string{"tok-1": "UNAVAILABLE"}
	_, err := r.f.Deliver(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0})
	mustNoErr(t, err)
	if len(r.repo.pending) != 0 {
		t.Fatalf("pending = %v", r.repo.pending)
	}
	like := Event{Type: TypeLike, ActorID: "carol", RecipientIDs: []string{"bob"}, PostID: postA, At: t0}
	_, err = r.f.Deliver(context.Background(), like)
	mustNoErr(t, err)
	_, err = r.f.Deliver(context.Background(), like)
	mustNoErr(t, err)
	if r.repo.pendingReads != 0 {
		t.Fatalf("pending reads = %d, want 0 for like folds", r.repo.pendingReads)
	}
}

// TestPushRetry_HappyPathCostsNothing: a delivered push writes and reads no marker.
func TestPushRetry_HappyPathCostsNothing(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelopeAt(t, followEvent(t), 1))
	if w.Code != http.StatusNoContent || r.repo.pendingReads != 0 || len(r.repo.pending) != 0 || len(r.sender.sent) != 1 {
		t.Fatalf("code = %d reads = %d pending = %v sent = %d", w.Code, r.repo.pendingReads, r.repo.pending, len(r.sender.sent))
	}
}

// TestPushRetry_MarkerReadFailureIsARetry: an unknown marker never silently drops an owed push.
func TestPushRetry_MarkerReadFailureIsARetry(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "dev-1", "tok-1")
	_, err := r.f.Deliver(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0})
	mustNoErr(t, err)
	r.repo.pendingErr = errBoom
	_, err = r.f.deliver(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}, true)
	if !errors.Is(err, errBoom) {
		t.Fatalf("err = %v, want the read failure", err)
	}
}
