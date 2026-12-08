package messaging

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestTombstoneOwnMessage(t *testing.T) {
	msgID := "0123456789abcdef0123456789abcdef"

	setup := func(t *testing.T) *rig {
		t.Helper()
		r := newRig(t, nil)
		r.repo.convs[aliceBobConv] = ConvDoc{
			Kind:         kindDirect,
			Participants: sortedPair(alice, bob),
			State:        stateAccepted,
			Encryption:   encMLS,
			MlsGen:       1,
			MlsEpoch:     1,
			UpdatedAt:    r.now.Add(-time.Minute),
		}
		r.repo.msgs = map[string][]MessageRow{
			aliceBobConv: {{
				ID: msgID,
				MsgDoc: MsgDoc{
					SenderID:   alice,
					State:      msgVisible,
					Ciphertext: []byte("opaque-ciphertext"),
					Commitment: make([]byte, 32),
					MlsGen:     1,
					MlsEpoch:   1,
					CreatedAt:  r.now.Add(-time.Minute),
				},
			}},
		}
		return r
	}

	t.Run("author can tombstone own message and emits silent sync", func(t *testing.T) {
		r := setup(t)
		_, err := r.svc.TombstoneOwnMessage(context.Background(), alice, &messagingv1.TombstoneOwnMessageRequest{
			IdempotencyKey: "del-key-00000001",
			ConversationId: aliceBobConv,
			MessageId:      msgID,
		})
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		got := r.repo.msgs[aliceBobConv][0]
		if got.State != msgRemoved || !got.CtRemoved || len(got.Ciphertext) != 0 {
			t.Fatalf("expected removed ciphertext, got state=%q ctRemoved=%v ctLen=%d", got.State, got.CtRemoved, len(got.Ciphertext))
		}
		if len(r.events.synced) != 1 {
			t.Fatalf("expected 1 sync event, got %d", len(r.events.synced))
		}
		// Replay is idempotent and emits no duplicate sync.
		_, err = r.svc.TombstoneOwnMessage(context.Background(), alice, &messagingv1.TombstoneOwnMessageRequest{
			IdempotencyKey: "del-key-00000002",
			ConversationId: aliceBobConv,
			MessageId:      msgID,
		})
		if err != nil {
			t.Fatalf("replay failed: %v", err)
		}
		if len(r.events.synced) != 1 {
			t.Fatalf("expected replay not to emit sync, got %d", len(r.events.synced))
		}
	})

	t.Run("peer cannot tombstone author message", func(t *testing.T) {
		r := setup(t)
		_, err := r.svc.TombstoneOwnMessage(context.Background(), bob, &messagingv1.TombstoneOwnMessageRequest{
			IdempotencyKey: "del-key-00000003",
			ConversationId: aliceBobConv,
			MessageId:      msgID,
		})
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeNotFound {
			t.Fatalf("expected apierr NotFound, got %v", err)
		}
		if r.repo.msgs[aliceBobConv][0].State != msgVisible {
			t.Fatalf("message should remain visible")
		}
		if len(r.events.synced) != 0 {
			t.Fatalf("expected no sync event")
		}
	})

	t.Run("realtime ticket mint and verify", func(t *testing.T) {
		r := setup(t)
		resp, err := r.svc.CreateRealtimeTicket(context.Background(), alice, &messagingv1.CreateRealtimeTicketRequest{})
		if err != nil {
			t.Fatalf("CreateRealtimeTicket failed: %v", err)
		}
		uid, err := VerifyRealtimeTicket(testCursorKey, resp.GetTicket(), r.now)
		if err != nil || uid != alice {
			t.Fatalf("VerifyRealtimeTicket got uid=%q err=%v", uid, err)
		}
		if _, err := VerifyRealtimeTicket(testCursorKey, resp.GetTicket(), r.now.Add(2*RealtimeTicketTTL)); err == nil {
			t.Fatalf("expected expired ticket error")
		}
	})
}
