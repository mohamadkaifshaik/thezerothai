package messaging

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

const (
	ctlMsgID    = "0123456789abcdef0123456789abcdef"
	ctlStranger = "uid-ctl-stranger"
)

// ctlRig is a rig with one accepted plaintext conversation between alice and bob and one message alice sent sentAgo ago.
func ctlRig(t *testing.T, sentAgo time.Duration, mut func(*ConvDoc, *MsgDoc)) *rig {
	t.Helper()
	r := newRig(t, nil)
	conv := ConvDoc{Kind: kindDirect, Participants: sortedPair(alice, bob), State: stateAccepted, UpdatedAt: r.now.Add(-time.Hour)}
	msg := MsgDoc{SenderID: alice, Text: "helo", State: msgVisible, RequestHash: "h", CreatedAt: r.now.Add(-sentAgo)}
	if mut != nil {
		mut(&conv, &msg)
	}
	r.repo.convs[aliceBobConv] = conv
	r.repo.msgs = map[string][]MessageRow{aliceBobConv: {{ID: ctlMsgID, MsgDoc: msg}}}
	return r
}

func editReq(text string) *messagingv1.EditMessageRequest {
	return &messagingv1.EditMessageRequest{IdempotencyKey: "edit-key-0000001", ConversationId: aliceBobConv, MessageId: ctlMsgID, Text: text}
}

func wantReason(t *testing.T, err error, code connect.Code, reason commonv1.ErrorReason) *apierr.Error {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("err = %v, want an api error %v/%v", err, code, reason)
	}
	if ae.Code != code || ae.Reason != reason {
		t.Fatalf("err = %v/%v (%s), want %v/%v", ae.Code, ae.Reason, ae.Message, code, reason)
	}
	return ae
}

func TestEditMessage_EditsOwnRecentPlaintextMessage(t *testing.T) {
	r := ctlRig(t, time.Minute, nil)
	resp, err := r.svc.EditMessage(verifiedCtx(), alice, editReq("  hello "))
	if err != nil {
		t.Fatalf("EditMessage: %v", err)
	}
	m := resp.GetMessage()
	if m.GetText() != "hello" || !m.GetFromSelf() || m.GetEditedAt() == nil || !m.GetEditedAt().AsTime().Equal(r.now) {
		t.Fatalf("message = %+v, want the normalised text, from_self and edited_at = now", m)
	}
	stored := r.repo.msgs[aliceBobConv][0]
	if stored.Text != "hello" || stored.RequestHash != "h" {
		t.Errorf("stored = %+v, want the new text and the original request digest", stored.MsgDoc)
	}
	if got := r.repo.convs[aliceBobConv].Rev; got != 1 {
		t.Errorf("rev = %d, want 1 (the thread's since tokens retire)", got)
	}
	if len(r.events.synced) != 1 || len(r.events.synced[0].RecipientUIDs) != 2 {
		t.Errorf("sync events = %+v, want one nudge to both participants", r.events.synced)
	}

	// The same text again writes nothing and nudges no one.
	writes := r.repo.writes
	if _, err := r.svc.EditMessage(verifiedCtx(), alice, editReq("hello")); err != nil {
		t.Fatalf("same-text EditMessage: %v", err)
	}
	if r.repo.writes != writes || len(r.events.synced) != 1 {
		t.Errorf("same text wrote %d docs and sent %d nudges, want none more", r.repo.writes-writes, len(r.events.synced)-1)
	}
}

func TestEditMessage_Refusals(t *testing.T) {
	tests := []struct {
		name    string
		caller  string
		sentAgo time.Duration
		mut     func(*ConvDoc, *MsgDoc)
		code    connect.Code
		reason  commonv1.ErrorReason
	}{
		{"peer's message is not found", bob, time.Minute, nil, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED},
		{"non-participant", ctlStranger, time.Minute, nil, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED},
		{"gone peer", alice, time.Minute, func(c *ConvDoc, _ *MsgDoc) { c.Gone = []string{bob} }, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE},
		{"encrypted conversation", alice, time.Minute, func(c *ConvDoc, m *MsgDoc) { c.Encryption, m.MlsGen = encMLS, 1 }, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ENCRYPTION_REQUIRED},
		{"past the edit window", alice, EditWindow + time.Second, nil, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED},
		{"removed message", alice, time.Minute, func(_ *ConvDoc, m *MsgDoc) { m.State = msgRemoved }, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED},
		{"disappeared message", alice, 2 * time.Minute, func(_ *ConvDoc, m *MsgDoc) { m.ExpiresAt = m.CreatedAt.Add(time.Minute) }, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			r := ctlRig(t, tt.sentAgo, tt.mut)
			_, err := r.svc.EditMessage(verifiedCtx(), tt.caller, editReq("new"))
			ae := wantReason(t, err, tt.code, tt.reason)
			if tt.reason == commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED && ae.Metadata["limit"] != limitEditWindow {
				t.Errorf("limit = %q, want %q", ae.Metadata["limit"], limitEditWindow)
			}
			if r.repo.writes != 0 || len(r.events.synced) != 0 {
				t.Errorf("a refusal wrote %d docs and sent %d nudges", r.repo.writes, len(r.events.synced))
			}
		})
	}
}

func TestEditMessage_ValidatesBeforeAnyRead(t *testing.T) {
	r := ctlRig(t, time.Minute, nil)
	cases := map[string]*messagingv1.EditMessageRequest{
		"idempotency_key": {IdempotencyKey: "short", ConversationId: aliceBobConv, MessageId: ctlMsgID, Text: "x"},
		"conversation_id": {IdempotencyKey: "edit-key-0000001", ConversationId: "nope", MessageId: ctlMsgID, Text: "x"},
		"message_id":      {IdempotencyKey: "edit-key-0000001", ConversationId: aliceBobConv, MessageId: "NOPE", Text: "x"},
		"text":            {IdempotencyKey: "edit-key-0000001", ConversationId: aliceBobConv, MessageId: ctlMsgID, Text: "  "},
	}
	for field, req := range cases {
		_, err := r.svc.EditMessage(verifiedCtx(), alice, req)
		ae := wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
		if ae.Metadata["field"] != field {
			t.Errorf("%s: field = %q", field, ae.Metadata["field"])
		}
	}
	if r.repo.writes != 0 {
		t.Errorf("validation wrote %d docs", r.repo.writes)
	}
}

func TestMessageControls_NeedTheFlagForTheCaller(t *testing.T) {
	r := newRig(t, func(r *rig) {
		r.reg = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{bob: {}}})
	})
	_, err := r.svc.EditMessage(verifiedCtx(), alice, editReq("x"))
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
	_, err = r.svc.SetMessageTimer(verifiedCtx(), alice, &messagingv1.SetMessageTimerRequest{IdempotencyKey: "timer-key-000001", ConversationId: aliceBobConv, TtlSeconds: 86400})
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
}

func timerReq(ttl int64) *messagingv1.SetMessageTimerRequest {
	return &messagingv1.SetMessageTimerRequest{IdempotencyKey: "timer-key-000001", ConversationId: aliceBobConv, TtlSeconds: ttl}
}

func TestSetMessageTimer_SetsAndClears(t *testing.T) {
	r := ctlRig(t, time.Minute, nil)
	resp, err := r.svc.SetMessageTimer(verifiedCtx(), bob, timerReq(604800))
	if err != nil || resp.GetTtlSeconds() != 604800 {
		t.Fatalf("SetMessageTimer = %v, %v; want 604800", resp, err)
	}
	if c := r.repo.convs[aliceBobConv]; c.MsgTTL != 604800 || c.MsgTTLBy != bob {
		t.Errorf("conversation = %+v, want the timer set by bob", c)
	}
	if len(r.events.synced) != 1 {
		t.Errorf("sync events = %d, want 1", len(r.events.synced))
	}
	// The same value again writes nothing.
	writes := r.repo.writes
	if _, err := r.svc.SetMessageTimer(verifiedCtx(), alice, timerReq(604800)); err != nil || r.repo.writes != writes {
		t.Errorf("same value: err %v, %d writes", err, r.repo.writes-writes)
	}
	resp, err = r.svc.SetMessageTimer(verifiedCtx(), alice, timerReq(0))
	if err != nil || resp.GetTtlSeconds() != 0 || r.repo.convs[aliceBobConv].MsgTTL != 0 {
		t.Fatalf("clear = %v, %v", resp, err)
	}
}

func TestSetMessageTimer_Refusals(t *testing.T) {
	r := ctlRig(t, time.Minute, nil)
	_, err := r.svc.SetMessageTimer(verifiedCtx(), alice, timerReq(3600))
	ae := wantReason(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	if ae.Metadata["field"] != "ttl_seconds" {
		t.Errorf("field = %q", ae.Metadata["field"])
	}
	_, err = r.svc.SetMessageTimer(verifiedCtx(), ctlStranger, timerReq(86400))
	_ = wantReason(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)

	enc := ctlRig(t, time.Minute, func(c *ConvDoc, _ *MsgDoc) { c.Encryption, c.MlsGen, c.MlsEpoch = encMLS, 1, 1 })
	_, err = enc.svc.SetMessageTimer(verifiedCtx(), alice, timerReq(86400))
	_ = wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_ENCRYPTION_REQUIRED)
}

func TestDisappearingMessages_StampedOnSendAndHiddenWhenDue(t *testing.T) {
	r := ctlRig(t, time.Minute, func(c *ConvDoc, _ *MsgDoc) { c.MsgTTL = 86400 })
	resp, err := r.svc.Send(verifiedCtx(), alice, &messagingv1.SendMessageRequest{
		IdempotencyKey: key1, Target: &messagingv1.SendMessageRequest_ConversationId{ConversationId: aliceBobConv}, Text: "poof",
	})
	if err != nil {
		t.Fatalf("Send: %v", err)
	}
	want := r.now.Add(24 * time.Hour)
	if got := resp.GetMessage().GetExpiresAt(); got == nil || !got.AsTime().Equal(want) {
		t.Errorf("expires_at = %v, want %v", got, want)
	}
	if resp.GetConversation().GetMessageTtlSeconds() != 86400 {
		t.Errorf("message_ttl_seconds = %d, want 86400", resp.GetConversation().GetMessageTtlSeconds())
	}

	// ListMessages hides a message once its time has passed, and only then.
	r.repo.msgs[aliceBobConv] = append(r.repo.msgs[aliceBobConv], MessageRow{ID: "ffffffffffffffffffffffffffffffff", MsgDoc: MsgDoc{
		SenderID: bob, Text: "gone", State: msgVisible, CreatedAt: r.now.Add(-2 * time.Hour), ExpiresAt: r.now.Add(-time.Hour),
	}})
	list, err := r.svc.ListMessages(verifiedCtx(), alice, &messagingv1.ListMessagesRequest{ConversationId: aliceBobConv})
	if err != nil {
		t.Fatalf("ListMessages: %v", err)
	}
	for _, m := range list.GetMessages() {
		if m.GetId() == "ffffffffffffffffffffffffffffffff" {
			t.Errorf("a disappeared message was listed: %+v", m)
		}
	}
	if len(list.GetMessages()) != 1 {
		t.Errorf("listed %d messages, want the one still visible", len(list.GetMessages()))
	}
	if list.GetConversation().GetMessageTtlSeconds() != 86400 {
		t.Errorf("thread message_ttl_seconds = %d", list.GetConversation().GetMessageTtlSeconds())
	}
}

func TestPreview_DisappearedAndUnsent(t *testing.T) {
	now := time.Date(2026, 12, 10, 0, 0, 0, 0, time.UTC)
	past, future := now.Add(-time.Second), now.Add(time.Hour)
	if p := previewOfAt(EntryRow{EntryDoc: EntryDoc{Last: LastDoc{State: msgVisible, Snippet: "secret", ExpiresAt: &past}}}, now); p.GetSnippet() != disappearedSnippet {
		t.Errorf("disappeared preview = %q", p.GetSnippet())
	}
	if p := previewOfAt(EntryRow{EntryDoc: EntryDoc{Last: LastDoc{State: msgVisible, Snippet: "still", ExpiresAt: &future}}}, now); p.GetSnippet() != "still" {
		t.Errorf("live preview = %q", p.GetSnippet())
	}
	if p := previewOf(EntryRow{EntryDoc: EntryDoc{Last: LastDoc{State: msgRemoved, Snippet: deletedSnippet}}}); p.GetSnippet() != deletedSnippet || p.GetState() != messagingv1.MessageState_MESSAGE_STATE_REMOVED {
		t.Errorf("unsent preview = %+v", p)
	}
	if p := previewOf(EntryRow{EntryDoc: EntryDoc{Last: LastDoc{State: msgRemoved, Snippet: removedSnippet}}}); p.GetSnippet() != "" {
		t.Errorf("takedown preview = %q, want empty", p.GetSnippet())
	}
}

func TestTombstoneOwnMessage_PlaintextReadsUnsent(t *testing.T) {
	r := ctlRig(t, time.Minute, nil)
	if _, err := r.svc.TombstoneOwnMessage(context.Background(), alice, &messagingv1.TombstoneOwnMessageRequest{IdempotencyKey: "del-key-00000001", ConversationId: aliceBobConv, MessageId: ctlMsgID}); err != nil {
		t.Fatalf("TombstoneOwnMessage: %v", err)
	}
	m := messageOf(r.repo.msgs[aliceBobConv][0], aliceBobConv, bob)
	if m.GetState() != messagingv1.MessageState_MESSAGE_STATE_REMOVED || !m.GetUnsent() || m.GetText() != "" {
		t.Errorf("message = %+v, want REMOVED, unsent, no text", m)
	}
}
