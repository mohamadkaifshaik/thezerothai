// messages.go adapts messaging to moderation.MessageLookup: the composition root is
// the one place that knows both modules. moderation defines the interface and its own types and never imports messaging;
// messaging never imports moderation.
package moderation

import (
	"context"
	"errors"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// LateMessageLookup is moderation.MessageLookup bound to the messaging service after it is built: moderation is constructed
// first (it is registered with the account lifecycle and wired with the report routes), the messaging service later, and
// moderation needs the lookup only per request. Set once at startup, before ListenAndServe, and never again (the
// lateAccountDirectory pattern).
type LateMessageLookup struct{ R messaging.MessageReporter }

var _ moderation.MessageLookup = (*LateMessageLookup)(nil)

// ReportableMessage maps messaging's answer to moderation's: ErrNotFound and ErrOwnMessage become moderation's sentinels
// (moderation builds the one wire NOT_FOUND from them), the evidence is copied field by field, anything else passes through.
// The commitment stops here: messaging.VerifyReportPayload compares it with the reporter's payload and only the verdict
// (Verified) crosses into moderation, so the commitment bytes are never in a moderation value, document or log.
func (l *LateMessageLookup) ReportableMessage(ctx context.Context, callerUID, convID, msgID string, payload []byte) (moderation.ReportedMessage, error) {
	if l.R == nil {
		return moderation.ReportedMessage{}, errors.New("message reports are not wired")
	}
	m, err := l.R.ReportableMessage(ctx, callerUID, convID, msgID)
	return reported(m, err, payload)
}

// ReportableGroupMessage is ReportableMessage for a group chat message (the same mapping and the same verdict rule).
func (l *LateMessageLookup) ReportableGroupMessage(ctx context.Context, callerUID, gid, msgID string, payload []byte) (moderation.ReportedMessage, error) {
	if l.R == nil {
		return moderation.ReportedMessage{}, errors.New("message reports are not wired")
	}
	m, err := l.R.ReportableGroupMessage(ctx, callerUID, gid, msgID)
	return reported(m, err, payload)
}

// ReportableMessageEdit is ReportableMessage for the control message that carried an edit (the same mapping and verdict).
func (l *LateMessageLookup) ReportableMessageEdit(ctx context.Context, callerUID, convID, editID string, payload []byte) (moderation.ReportedMessage, error) {
	if l.R == nil {
		return moderation.ReportedMessage{}, errors.New("message reports are not wired")
	}
	m, err := l.R.ReportableMessageEdit(ctx, callerUID, convID, editID)
	return reported(m, err, payload)
}

// ReportableGroupMessageEdit is ReportableMessageEdit for a group chat.
func (l *LateMessageLookup) ReportableGroupMessageEdit(ctx context.Context, callerUID, gid, editID string, payload []byte) (moderation.ReportedMessage, error) {
	if l.R == nil {
		return moderation.ReportedMessage{}, errors.New("message reports are not wired")
	}
	m, err := l.R.ReportableGroupMessageEdit(ctx, callerUID, gid, editID)
	return reported(m, err, payload)
}

func reported(m messaging.ReportedMessage, err error, payload []byte) (moderation.ReportedMessage, error) {
	switch {
	case errors.Is(err, messaging.ErrNotFound):
		return moderation.ReportedMessage{}, moderation.ErrMessageNotFound
	case errors.Is(err, messaging.ErrOwnMessage):
		return moderation.ReportedMessage{}, moderation.ErrOwnMessage
	case err != nil:
		return moderation.ReportedMessage{}, err
	}
	return moderation.ReportedMessage{SenderUID: m.SenderUID, SenderHandle: m.SenderHandle, Text: m.Text, CreatedAt: m.CreatedAt,
		Encrypted: m.Encrypted, Verified: m.Encrypted && messaging.VerifyReportPayload(m, payload)}, nil
}
