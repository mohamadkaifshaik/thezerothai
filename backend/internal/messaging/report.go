package messaging

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"errors"
	"fmt"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ErrOwnMessage is a message the caller wrote: it cannot be reported. moderation turns it into VALIDATION
// target_id; every other "unreportable" cause is ErrNotFound.
var ErrOwnMessage = errors.New("messaging: own message")

// ReportedMessage is the evidence of one message at report time: that message's text, the sender's handle
// and the time it was sent, and nothing else of the conversation. The text is private content; it is never logged.
type ReportedMessage struct {
	// SenderUID is the peer who wrote it (the report's target owner). It never reaches a client or a log.
	SenderUID string
	// SenderHandle is the sender's handle, or "" when the sender is no longer ACTIVE: the thread still shows their
	// message, so it stays reportable (the report's owner uid names them).
	SenderHandle string
	Text         string
	CreatedAt    time.Time
	// Encrypted is set for a message of an end-to-end encrypted conversation (it carries an MLS pair): Text is then
	// empty and a report must disclose the content (moderation.proto ReportContentRequest.message_payload). A swept
	// message stays Encrypted.
	Encrypted bool
	// Commitment is the sender's 32-byte report commitment while the message still has it: VISIBLE, not swept, the
	// ciphertext present (the rule of setEncrypted). nil otherwise, whatever bytes remain stored. It never leaves
	// messaging and the composition root: VerifyReportPayload is the one consumer.
	Commitment []byte
}

// ReportCommitment is SHA-256(ReportCommitmentPrefix || payload) over the payload's raw bytes (never re-serialised:
// protobuf encoding is not canonical).
func ReportCommitment(payload []byte) [sha256.Size]byte {
	h := sha256.New()
	h.Write([]byte(ReportCommitmentPrefix))
	h.Write(payload)
	var out [sha256.Size]byte
	h.Sum(out[:0])
	return out
}

// VerifyReportPayload says whether payload is exactly what the sender committed to: m carries a 32-byte commitment and
// ReportCommitment(payload) equals it, compared in constant time. A message without a commitment (plaintext, swept, a
// tombstone) or an empty payload never verifies. It checks nothing inside the payload (report_key's length is the
// receiving app's check, not the server's).
func VerifyReportPayload(m ReportedMessage, payload []byte) bool {
	if len(m.Commitment) != CommitmentBytes || len(payload) == 0 {
		return false
	}
	sum := ReportCommitment(payload)
	return subtle.ConstantTimeCompare(sum[:], m.Commitment) == 1
}

// MessageReporter is the part of the service a message report needs. The apiserver adapts it to moderation.MessageLookup
// (moderation defines the interface and never imports messaging); the service returned by New implements it.
type MessageReporter interface {
	ReportableMessage(ctx context.Context, callerUID, convID, msgID string) (ReportedMessage, error)
	ReportableGroupMessage(ctx context.Context, callerUID, gid, msgID string) (ReportedMessage, error)
	// ReportableMessageEdit and ReportableGroupMessageEdit look up the encrypted control message that carried an edit of a
	// reported message, by the same rules as the message itself (the caller may see it, the peer or another member wrote
	// it, it is not taken down). The server cannot read what the control message says: the caller checks the disclosed
	// payload.
	ReportableMessageEdit(ctx context.Context, callerUID, convID, editID string) (ReportedMessage, error)
	ReportableGroupMessageEdit(ctx context.Context, callerUID, gid, editID string) (ReportedMessage, error)
}

var _ MessageReporter = (*service)(nil)

// ReportableMessage implements MessageReporter: the caller must be a participant of the
// conversation and the message must be the peer's and VISIBLE. It checks no flag: the report handler has already required
// `reports` on and `messaging` not globally off (F6), so a user dropped from the allowlist can still report. It does not
// look at the caller's graph either: a conversation with a blocked peer stays open so the user can still report it (D4).
//
// Order: the conversation (instance cache for a participant, so membership is checked against a copy at most 60 s old; membership of a 1:1
// conversation never changes), then the message (never cached). A missing conversation, a conversation the
// caller is not in, a missing message, a message that is no longer VISIBLE (REMOVED, or its sender deleted the account),
// a message whose sender is not the peer and a plaintext message whose text the plaintext purge deleted all answer ErrNotFound, so the wire answer cannot tell
// them apart. The caller's own message is ErrOwnMessage, checked before the state so a taken-down own message is no
// different. The sender's handle comes from the identity directory (cache-first 60 s); a sender it does not list as ACTIVE
// gives an empty handle, not an error.
func (s *service) ReportableMessage(ctx context.Context, uid, convID, msgID string) (ReportedMessage, error) {
	if s.d.Repo == nil || s.d.Profiles == nil {
		return ReportedMessage{}, errors.New("messaging: message reports are not configured")
	}
	if !ValidID(convID) || !ValidID(msgID) {
		return ReportedMessage{}, ErrNotFound // a shaped-wrong id is simply unknown; moderation validates the shape first
	}
	logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(convID))
	conv, hit, err := s.conversationHit(ctx, uid, convID)
	logger.SetRequestField(ctx, fieldCacheHit, hit)
	if err == nil && !conv.hasParticipant(uid) {
		err = ErrNotFound
	}
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, convID, msgID)
	}
	peer := peerOf(conv.Participants, uid)

	msg, found, err := s.d.Repo.GetMessage(ctx, convID, msgID)
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, convID, msgID)
	}
	switch {
	case !found:
		return ReportedMessage{}, ErrNotFound
	case msg.SenderID == uid:
		return ReportedMessage{}, ErrOwnMessage
	case msg.State != msgVisible || peer == "" || peer == DeletedUID || msg.SenderID != peer:
		return ReportedMessage{}, ErrNotFound
	case msg.TextRemoved && msg.MlsGen < 1:
		// The plaintext purge deleted the text: nothing is left to copy into the evidence, so it is unreportable like the
		// causes above (the same sentinel, so the wire answer cannot tell them apart).
		return ReportedMessage{}, ErrNotFound
	}

	handle := ""
	got, err := s.d.Profiles.GetProfiles(ctx, []string{peer})
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, convID, msgID, peer)
	}
	if p, ok := got[peer]; ok {
		handle = p.Handle
	}
	out := ReportedMessage{SenderUID: peer, SenderHandle: handle, Text: msg.Text, CreatedAt: msg.CreatedAt, Encrypted: msg.MlsGen >= 1}
	if out.Encrypted {
		out.Text = "" // an encrypted message has no server-side text
		if msg.ciphertextKept() && len(msg.Commitment) == CommitmentBytes {
			out.Commitment = bytes.Clone(msg.Commitment) // the state is VISIBLE here (checked above)
		}
	}
	return out, nil
}

// ReportableMessageEdit implements MessageReporter. A 1:1 control message from before the mark was stored (MsgDoc.Control)
// has none, so this is ReportableMessage for any encrypted message.
func (s *service) ReportableMessageEdit(ctx context.Context, uid, convID, editID string) (ReportedMessage, error) {
	m, err := s.ReportableMessage(ctx, uid, convID, editID)
	if err == nil && !m.Encrypted {
		return ReportedMessage{}, ErrNotFound
	}
	return m, err
}

// reportLookupErr passes ErrNotFound through and redacts every id from anything else that may reach a log.
func reportLookupErr(err error, ids ...string) error {
	if errors.Is(err, ErrNotFound) {
		return ErrNotFound
	}
	return redactErr(fmt.Errorf("messaging: report lookup: %w", err), ids...)
}

// ReportableGroupMessage implements MessageReporter for a group chat message: the caller must be a current member who
// could see it (sent at or after they joined), and it must be someone else's text message that is not unsent (a
// moderator takedown is unsent too) and not an encrypted control payload. Every other cause is ErrNotFound, so the wire
// answer cannot tell them apart; the caller's own message is ErrOwnMessage. It checks no flag (the report handler
// requires `groups` not globally off). Reads: the group and the message (never cached), and the sender's handle from
// the directory (cache-first).
func (s *service) ReportableGroupMessage(ctx context.Context, uid, gid, msgID string) (ReportedMessage, error) {
	return s.reportableGroupMessage(ctx, uid, gid, msgID, false)
}

// ReportableGroupMessageEdit implements MessageReporter: the same rules for an encrypted control message.
func (s *service) ReportableGroupMessageEdit(ctx context.Context, uid, gid, editID string) (ReportedMessage, error) {
	return s.reportableGroupMessage(ctx, uid, gid, editID, true)
}

func (s *service) reportableGroupMessage(ctx context.Context, uid, gid, msgID string, control bool) (ReportedMessage, error) {
	if s.d.Groups == nil || s.d.Profiles == nil {
		return ReportedMessage{}, errors.New("messaging: group message reports are not configured")
	}
	if !ValidID(gid) || !ValidID(msgID) {
		return ReportedMessage{}, ErrNotFound
	}
	logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(gid))
	g, found, err := s.d.Groups.GetGroup(ctx, gid)
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, gid, msgID)
	}
	if !found || !g.isMember(uid) {
		return ReportedMessage{}, ErrNotFound
	}
	m, found, err := s.d.Groups.GetGroupMessage(ctx, gid, msgID)
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, gid, msgID)
	}
	switch {
	case !found:
		return ReportedMessage{}, ErrNotFound
	case m.SenderID == uid:
		return ReportedMessage{}, ErrOwnMessage
	case m.Event != groupEvText || m.Unsent || m.Control != control || m.SenderID == "" || m.SenderID == DeletedUID:
		return ReportedMessage{}, ErrNotFound
	case m.CreatedAt.Before(g.JoinedAt[uid]):
		return ReportedMessage{}, ErrNotFound // sent before the caller joined: they never saw it
	case m.Text == "" && m.MlsGen < 1:
		return ReportedMessage{}, ErrNotFound
	}
	handle := ""
	got, err := s.d.Profiles.GetProfiles(ctx, []string{m.SenderID})
	if err != nil {
		return ReportedMessage{}, reportLookupErr(err, uid, gid, msgID, m.SenderID)
	}
	if p, ok := got[m.SenderID]; ok {
		handle = p.Handle
	}
	out := ReportedMessage{SenderUID: m.SenderID, SenderHandle: handle, Text: m.Text, CreatedAt: m.CreatedAt, Encrypted: m.MlsGen >= 1}
	if out.Encrypted {
		out.Text = ""
		if !m.CtRemoved && len(m.Ciphertext) > 0 && len(m.Commitment) == CommitmentBytes {
			out.Commitment = bytes.Clone(m.Commitment)
		}
	}
	return out, nil
}
