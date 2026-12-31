//go:build integration

package messaging

// The message controls of plaintext conversations (EditMessage, SetMessageTimer, unsend through TombstoneOwnMessage and
// the disappearing sweep) on the emulator.

import (
	"context"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// An edit rewrites the text and editedAt, keeps the request digest (the original send still replays), bumps rev and
// rewrites both previews; ListMessages then shows the new text with edited_at.
func TestEditMessage_Firestore(t *testing.T) {
	e := newIT(t, nil)
	e.mutual(alice, bob)
	sent := e.must(alice, toUser(skey(1), bob, "helo"))
	convID, msgID := sent.GetConversation().GetId(), sent.GetMessage().GetId()
	before, _ := e.conv(convID)
	e.tick(time.Minute)

	resp, err := e.svc.EditMessage(verifiedCtx(), alice, &messagingv1.EditMessageRequest{IdempotencyKey: skey(2), ConversationId: convID, MessageId: msgID, Text: "hello"})
	if err != nil {
		t.Fatalf("EditMessage: %v", err)
	}
	if resp.GetMessage().GetText() != "hello" || resp.GetMessage().GetEditedAt() == nil {
		t.Fatalf("edit answer = %+v", resp.GetMessage())
	}
	stored := e.msgs(convID)[msgID]
	if stored.Text != "hello" || stored.EditedAt.IsZero() || stored.RequestHash != requestHash(convID, "helo", "") {
		t.Errorf("stored = %+v, want the new text, editedAt, and the original digest", stored)
	}
	after, _ := e.conv(convID)
	if after.Rev != before.Rev+1 || !after.UpdatedAt.After(before.UpdatedAt) {
		t.Errorf("rev %d -> %d, updatedAt %v -> %v", before.Rev, after.Rev, before.UpdatedAt, after.UpdatedAt)
	}
	for _, uid := range []string{alice, bob} {
		if ent, ok := e.entry(uid, dmInboxCollection, convID); !ok || ent.Last.Snippet != "hello" {
			t.Errorf("%s's preview = %+v, %v", uid, ent.Last, ok)
		}
	}
	// The original send replays (same key, same text): the stored message comes back, edited.
	if replay, err := e.send(alice, toUser(skey(1), bob, "helo")); err != nil || replay.GetMessage().GetId() != msgID {
		t.Errorf("replay = %v, %v", replay, err)
	}
	list, err := e.svc.ListMessages(verifiedCtx(), bob, &messagingv1.ListMessagesRequest{ConversationId: convID})
	if err != nil || len(list.GetMessages()) != 1 || list.GetMessages()[0].GetText() != "hello" || list.GetMessages()[0].GetEditedAt() == nil {
		t.Fatalf("bob's list = %+v, %v", list.GetMessages(), err)
	}

	// Past the window: LIMIT_REACHED, nothing written.
	e.tick(EditWindow)
	if _, err := e.svc.EditMessage(verifiedCtx(), alice, &messagingv1.EditMessageRequest{IdempotencyKey: skey(3), ConversationId: convID, MessageId: msgID, Text: "late"}); err == nil {
		t.Fatal("an edit past the window was accepted")
	}
	if got := e.msgs(convID)[msgID].Text; got != "hello" {
		t.Errorf("text after a refused edit = %q", got)
	}
}

// The timer stamps the messages sent after it; the sweep deletes their text once due and leaves the others alone; the
// list hides a due message even before the sweep; unsend marks the message unsent and previews "Message deleted".
func TestDisappearingAndUnsend_Firestore(t *testing.T) {
	e := newIT(t, nil)
	ctx := context.Background()
	e.mutual(alice, bob)
	first := e.must(alice, toUser(skey(1), bob, "before the timer"))
	convID := first.GetConversation().GetId()
	e.tick(time.Second)
	if _, err := e.svc.SetMessageTimer(verifiedCtx(), bob, &messagingv1.SetMessageTimerRequest{IdempotencyKey: skey(2), ConversationId: convID, TtlSeconds: 86400}); err != nil {
		t.Fatalf("SetMessageTimer: %v", err)
	}
	if c, _ := e.conv(convID); c.MsgTTL != 86400 || c.MsgTTLBy != bob {
		t.Fatalf("conversation timer = %d by %q", c.MsgTTL, c.MsgTTLBy)
	}
	e.tick(time.Second)
	poof := e.must(alice, toConv(skey(3), convID, "poof"))
	poofID := poof.GetMessage().GetId()
	if got := poof.GetMessage().GetExpiresAt(); got == nil || !got.AsTime().Equal(e.now().Add(24*time.Hour)) {
		t.Fatalf("expires_at = %v", got)
	}
	if ent, _ := e.entry(bob, dmInboxCollection, convID); ent.Last.ExpiresAt == nil {
		t.Errorf("bob's preview has no expiry: %+v", ent.Last)
	}

	// Not due yet: the sweep finds nothing.
	if res, err := e.repo.SweepDisappeared(ctx, e.now(), 10); err != nil || res.Due != 0 {
		t.Fatalf("early sweep = %+v, %v", res, err)
	}
	e.tick(24*time.Hour + time.Second)
	list, err := e.svc.ListMessages(verifiedCtx(), bob, &messagingv1.ListMessagesRequest{ConversationId: convID})
	if err != nil {
		t.Fatalf("ListMessages: %v", err)
	}
	if len(list.GetMessages()) != 1 || list.GetMessages()[0].GetId() != first.GetMessage().GetId() {
		t.Errorf("listed %+v, want only the message sent before the timer", list.GetMessages())
	}
	res, err := e.repo.SweepDisappeared(ctx, e.now(), 10)
	if err != nil || res.Due != 1 || res.Swept != 1 {
		t.Fatalf("sweep = %+v, %v", res, err)
	}
	raw := e.rawMsgs(convID)[poofID]
	if raw["text"] != "" || raw["requestHash"] != "" || raw["disappearDue"] != nil || raw["expiresAt"] == nil {
		t.Errorf("swept message = %v", raw)
	}
	if res, _ := e.repo.SweepDisappeared(ctx, e.now(), 10); res.Due != 0 {
		t.Errorf("second sweep found %d", res.Due)
	}

	// Unsend the first message.
	if _, err := e.svc.TombstoneOwnMessage(ctx, alice, &messagingv1.TombstoneOwnMessageRequest{IdempotencyKey: skey(4), ConversationId: convID, MessageId: first.GetMessage().GetId()}); err != nil {
		t.Fatalf("TombstoneOwnMessage: %v", err)
	}
	list, err = e.svc.ListMessages(verifiedCtx(), bob, &messagingv1.ListMessagesRequest{ConversationId: convID})
	if err != nil || len(list.GetMessages()) != 1 || !list.GetMessages()[0].GetUnsent() || list.GetMessages()[0].GetText() != "" {
		t.Fatalf("after unsend = %+v, %v", list.GetMessages(), err)
	}
}

// Who set the timer is kept on the conversation; it goes with their account like the other places that name them.
func TestEraser_ForgetsWhoSetTheTimer(t *testing.T) {
	e := newIT(t, nil)
	convID := ConversationID(alice, bob)
	if _, err := e.fs.Collection("conversations").Doc(convID).Set(context.Background(), ConvDoc{Kind: kindDirect, Participants: sortedPair(alice, bob),
		State: stateAccepted, CreatedAt: base, UpdatedAt: base}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.SetMessageTimer(verifiedCtx(), alice, &messagingv1.SetMessageTimerRequest{IdempotencyKey: skey(2), ConversationId: convID, TtlSeconds: 86400}); err != nil {
		t.Fatal(err)
	}
	e.runEraserFor(alice)
	if c, _ := e.conv(convID); c.MsgTTL != 86400 || c.MsgTTLBy != DeletedUID {
		t.Fatalf("timer = %d by %q, want it kept, by a deleted account", c.MsgTTL, c.MsgTTLBy)
	}
}
