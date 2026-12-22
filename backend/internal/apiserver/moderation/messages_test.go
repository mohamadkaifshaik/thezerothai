package moderation

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// TestMessageReportFlagName_IsMessagingsOwn: moderation checks "messaging" is not globally off under
// the name moderation declares, because it cannot import messaging. The two must stay the same string, or a report would
// be gated on a flag nobody sets.
func TestMessageReportFlagName_IsMessagingsOwn(t *testing.T) {
	if moderation.MessagingFlagName != messaging.FlagName {
		t.Fatalf("moderation.MessagingFlagName = %q, messaging.FlagName = %q", moderation.MessagingFlagName, messaging.FlagName)
	}
}

// TestMessagePayloadLimit_IsTheCiphertextLimit: a payload is the plaintext of one ciphertext, so moderation's bound
// (declared without importing messaging) is the ciphertext's.
func TestMessagePayloadLimit_IsTheCiphertextLimit(t *testing.T) {
	if moderation.MaxMessagePayloadBytes != messaging.MaxCiphertextBytes {
		t.Fatalf("moderation.MaxMessagePayloadBytes = %d, messaging.MaxCiphertextBytes = %d", moderation.MaxMessagePayloadBytes, messaging.MaxCiphertextBytes)
	}
}

type fakeReporter struct {
	m   messaging.ReportedMessage
	err error
}

func (f fakeReporter) ReportableMessage(context.Context, string, string, string) (messaging.ReportedMessage, error) {
	return f.m, f.err
}

func (f fakeReporter) ReportableGroupMessage(context.Context, string, string, string) (messaging.ReportedMessage, error) {
	return f.m, f.err
}

func (f fakeReporter) ReportableMessageEdit(context.Context, string, string, string) (messaging.ReportedMessage, error) {
	return f.m, f.err
}

func (f fakeReporter) ReportableGroupMessageEdit(context.Context, string, string, string) (messaging.ReportedMessage, error) {
	return f.m, f.err
}

// TestLateMessageLookup: messaging's sentinels become moderation's (which builds the one wire answer), the evidence is
// copied field by field, an encrypted message crosses as Encrypted plus the verdict over the payload (never the
// commitment), an unbound adapter is an error and not a panic, and anything else passes through.
func TestLateMessageLookup(t *testing.T) {
	boom := errors.New("boom")
	at := time.Date(2026, 10, 29, 9, 0, 0, 0, time.UTC)
	payload := []byte("\x0a\x02hi")
	sum := messaging.ReportCommitment(payload)
	enc := messaging.ReportedMessage{SenderUID: "u", SenderHandle: "h", CreatedAt: at, Encrypted: true, Commitment: sum[:]}
	swept := enc
	swept.Commitment = nil
	// A plaintext message never verifies, even when a commitment were somehow present.
	plainWithBytes := messaging.ReportedMessage{SenderUID: "u", Text: "t", CreatedAt: at, Commitment: sum[:]}
	tests := []struct {
		name    string
		l       *LateMessageLookup
		payload []byte
		want    moderation.ReportedMessage
		wantErr error
	}{
		{"evidence copied", &LateMessageLookup{R: fakeReporter{m: messaging.ReportedMessage{SenderUID: "u", SenderHandle: "h", Text: "t", CreatedAt: at}}}, nil,
			moderation.ReportedMessage{SenderUID: "u", SenderHandle: "h", Text: "t", CreatedAt: at}, nil},
		{"encrypted, payload matches", &LateMessageLookup{R: fakeReporter{m: enc}}, payload,
			moderation.ReportedMessage{SenderUID: "u", SenderHandle: "h", CreatedAt: at, Encrypted: true, Verified: true}, nil},
		{"encrypted, one byte changed", &LateMessageLookup{R: fakeReporter{m: enc}}, []byte("\x0a\x02hj"),
			moderation.ReportedMessage{SenderUID: "u", SenderHandle: "h", CreatedAt: at, Encrypted: true}, nil},
		{"encrypted, no payload", &LateMessageLookup{R: fakeReporter{m: enc}}, nil,
			moderation.ReportedMessage{SenderUID: "u", SenderHandle: "h", CreatedAt: at, Encrypted: true}, nil},
		{"encrypted, commitment swept", &LateMessageLookup{R: fakeReporter{m: swept}}, payload,
			moderation.ReportedMessage{SenderUID: "u", SenderHandle: "h", CreatedAt: at, Encrypted: true}, nil},
		{"plaintext never verifies", &LateMessageLookup{R: fakeReporter{m: plainWithBytes}}, payload,
			moderation.ReportedMessage{SenderUID: "u", Text: "t", CreatedAt: at}, nil},
		{"not found", &LateMessageLookup{R: fakeReporter{err: messaging.ErrNotFound}}, payload, moderation.ReportedMessage{}, moderation.ErrMessageNotFound},
		{"own message", &LateMessageLookup{R: fakeReporter{err: messaging.ErrOwnMessage}}, payload, moderation.ReportedMessage{}, moderation.ErrOwnMessage},
		{"other error", &LateMessageLookup{R: fakeReporter{err: boom}}, payload, moderation.ReportedMessage{}, boom},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := tt.l.ReportableMessage(context.Background(), "caller", "c", "m", tt.payload)
			if !errors.Is(err, tt.wantErr) || got != tt.want {
				t.Errorf("got %+v, %v; want %+v, %v", got, err, tt.want, tt.wantErr)
			}
		})
	}
	if _, err := (&LateMessageLookup{}).ReportableMessage(context.Background(), "caller", "c", "m", nil); err == nil {
		t.Error("an unbound lookup answered without an error")
	}
}

// The edit lookups map answers and verdicts exactly as the message lookups do.
func TestLateMessageLookup_Edits(t *testing.T) {
	payload := []byte("\x0a\x02hi")
	sum := messaging.ReportCommitment(payload)
	r := fakeReporter{m: messaging.ReportedMessage{SenderUID: "u-peer", Encrypted: true, Commitment: sum[:]}}
	for name, lookup := range map[string]func(*LateMessageLookup) func(context.Context, string, string, string, []byte) (moderation.ReportedMessage, error){
		"one to one": func(l *LateMessageLookup) func(context.Context, string, string, string, []byte) (moderation.ReportedMessage, error) {
			return l.ReportableMessageEdit
		},
		"group": func(l *LateMessageLookup) func(context.Context, string, string, string, []byte) (moderation.ReportedMessage, error) {
			return l.ReportableGroupMessageEdit
		},
	} {
		if m, err := lookup(&LateMessageLookup{R: r})(context.Background(), "u", "c", "m", payload); err != nil || !m.Verified || m.SenderUID != "u-peer" {
			t.Errorf("%s: %+v %v", name, m, err)
		}
		if m, err := lookup(&LateMessageLookup{R: r})(context.Background(), "u", "c", "m", []byte("other")); err != nil || m.Verified {
			t.Errorf("%s, other bytes: %+v %v", name, m, err)
		}
		if _, err := lookup(&LateMessageLookup{R: fakeReporter{err: messaging.ErrNotFound}})(context.Background(), "u", "c", "m", payload); !errors.Is(err, moderation.ErrMessageNotFound) {
			t.Errorf("%s: not found = %v", name, err)
		}
		if _, err := lookup(&LateMessageLookup{})(context.Background(), "u", "c", "m", payload); err == nil {
			t.Errorf("%s: an unbound lookup answered", name)
		}
	}
}
