package messaging

import (
	"context"
	"errors"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const kindTombstoneOwn = "tombstone_own"

// TombstoneOwnMessage implements Service.TombstoneOwnMessage: server-side ciphertext
// purge for "Delete for Everyone". Only the authenticated original sender may
// tombstone their own message; any mismatch returns NOT_FOUND.
func (s *service) TombstoneOwnMessage(ctx context.Context, uid string, req *messagingv1.TombstoneOwnMessageRequest) (*messagingv1.TombstoneOwnMessageResponse, error) {
	if err := s.guard(ctx, uid, notGloballyOff); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindTombstoneOwn)
	convID := req.GetConversationId()
	if err := validateKeyAndConv(req.GetIdempotencyKey(), convID); err != nil {
		return nil, err
	}
	msgID := req.GetMessageId()
	if !ValidID(msgID) {
		return nil, apierr.Validation("message_id", "must be 32 lower-case hex characters")
	}
	if s.d.Repo == nil {
		return nil, errors.New("messaging: tombstone own message is not configured")
	}
	logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(convID))
	now := s.d.Now()
	res, err := s.d.Repo.TombstoneOwnMessage(ctx, TombstoneOwnParams{
		UID:    uid,
		ConvID: convID,
		MsgID:  msgID,
		Now:    now,
	})
	if err != nil {
		return nil, s.failure(ctx, "tombstone_own", uid, convID, err)
	}
	s.putConv(convID, res.Conv)
	if !res.Already && s.d.Events != nil {
		recipients := []string{uid}
		if peer := peerOf(res.Conv.Participants, uid); peer != "" && peer != DeletedUID {
			recipients = append(recipients, peer)
		}
		s.d.Events.ConversationSynced(ctx, SyncEvent{
			ActorUID:       uid,
			RecipientUIDs:  recipients,
			ConversationID: convID,
			At:             now,
		})
	}
	return &messagingv1.TombstoneOwnMessageResponse{}, nil
}
