package messaging

import (
	"context"
	"errors"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts/text"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Request-line kinds of the message controls.
const (
	kindEditMessage = "edit_message"
	kindSetTimer    = "set_message_timer"
	fieldChanged    = "changed"
)

// EditMessage implements Service.EditMessage (the RPC comment): "messaging" on for the caller, a verified email, then the
// format of the key, the ids and the text before any read; the transaction decides the rest (decideEdit).
func (s *service) EditMessage(ctx context.Context, uid string, req *messagingv1.EditMessageRequest) (*messagingv1.EditMessageResponse, error) {
	if err := s.guard(ctx, uid, perCaller); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindEditMessage)
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "editing messages"); err != nil {
		return nil, err
	}
	convID, msgID := req.GetConversationId(), req.GetMessageId()
	if err := validateKeyAndConv(req.GetIdempotencyKey(), convID); err != nil {
		return nil, err
	}
	if !ValidID(msgID) {
		return nil, apierr.Validation("message_id", "message_id must be 32 lower-case hex characters")
	}
	norm, err := text.Normalize(req.GetText())
	if err != nil {
		return nil, err
	}
	if s.d.Repo == nil {
		return nil, errors.New("messaging: edit message is not configured")
	}
	logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(convID))
	now := s.d.Now()
	res, err := s.d.Repo.EditMessage(ctx, EditParams{UID: uid, ConvID: convID, MsgID: msgID, Text: norm, Now: now})
	if err != nil {
		return nil, s.controlErr(ctx, "edit_message", uid, convID, err, msgID)
	}
	logger.SetRequestField(ctx, fieldChanged, res.Changed)
	if res.Changed {
		s.putConv(convID, res.Conv)
		s.syncBoth(ctx, uid, convID, res.Conv, now)
	}
	return &messagingv1.EditMessageResponse{Message: messageOf(MessageRow{ID: msgID, MsgDoc: res.Msg}, convID, uid)}, nil
}

// SetMessageTimer implements Service.SetMessageTimer (the RPC comment): the gates of EditMessage, ttl_seconds one of
// allowedMessageTTLs before any read, then the transaction (decideTimer).
func (s *service) SetMessageTimer(ctx context.Context, uid string, req *messagingv1.SetMessageTimerRequest) (*messagingv1.SetMessageTimerResponse, error) {
	if err := s.guard(ctx, uid, perCaller); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindSetTimer)
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "changing the message timer"); err != nil {
		return nil, err
	}
	convID := req.GetConversationId()
	if err := validateKeyAndConv(req.GetIdempotencyKey(), convID); err != nil {
		return nil, err
	}
	ttl := req.GetTtlSeconds()
	if !allowedMessageTTLs[ttl] {
		return nil, apierr.Validation("ttl_seconds", "ttl_seconds must be 0, 86400, 604800 or 7776000")
	}
	if s.d.Repo == nil {
		return nil, errors.New("messaging: set message timer is not configured")
	}
	logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(convID))
	now := s.d.Now()
	res, err := s.d.Repo.SetMessageTimer(ctx, TimerParams{UID: uid, ConvID: convID, TTL: ttl, Now: now})
	if err != nil {
		return nil, s.controlErr(ctx, "set_message_timer", uid, convID, err)
	}
	logger.SetRequestField(ctx, fieldChanged, res.Changed)
	if res.Changed {
		s.putConv(convID, res.Conv)
		s.syncBoth(ctx, uid, convID, res.Conv, now)
	}
	return &messagingv1.SetMessageTimerResponse{TtlSeconds: messageTTLOf(res.Conv)}, nil
}

// controlErr maps a message-control error to the wire: CANNOT_MESSAGE for a gone peer, ENCRYPTION_REQUIRED for an
// encrypted message or conversation, LIMIT_REACHED "edit_window", then the shared tail (NOT_FOUND, busy, ...).
func (s *service) controlErr(ctx context.Context, op, uid, convID string, err error, redact ...string) error {
	switch {
	case errors.Is(err, ErrCannotMessage):
		return s.refuse(ctx, refusedGone)
	case errors.Is(err, ErrEncryptionRequired):
		return encryptionRequiredText("", "this conversation is end-to-end encrypted: its messages are changed inside the encryption")
	case errors.Is(err, errEditWindow):
		logger.SetRequestField(ctx, "limit_name", limitEditWindow)
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "this message can no longer be edited").
			WithMeta("limit", limitEditWindow)
	}
	return s.failure(ctx, op, uid, convID, err, redact...)
}

// syncBoth sends the silent sync nudge of a changed thread to both live participants (best effort, never fails the call).
func (s *service) syncBoth(ctx context.Context, uid, convID string, conv ConvDoc, at time.Time) {
	if s.d.Events == nil {
		return
	}
	recipients := []string{uid}
	if peer := peerOf(conv.Participants, uid); peer != "" && peer != DeletedUID {
		recipients = append(recipients, peer)
	}
	s.d.Events.ConversationSynced(ctx, SyncEvent{ActorUID: uid, RecipientUIDs: recipients, ConversationID: convID, At: at})
}
