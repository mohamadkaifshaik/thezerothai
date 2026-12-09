package messaging

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"math"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// RealtimeTicketTTL is the validity window of a WebSocket authentication ticket.
const RealtimeTicketTTL = 60 * time.Second

const realtimeTicketDomain = "dz-ws-ticket-v1|"

// RealtimeFlagName is the `feature` metadata of CreateRealtimeTicket's FEATURE_DISABLED while REALTIME_WS is off.
const RealtimeFlagName = "realtime_ws"

// CreateRealtimeTicket implements Service.CreateRealtimeTicket: mints an opaque
// AES-256-GCM encrypted ticket bound to uid + expiry so clients authenticate
// /ws/messaging without putting Firebase ID tokens or raw UIDs in URLs or responses.
func (s *service) CreateRealtimeTicket(ctx context.Context, uid string, _ *messagingv1.CreateRealtimeTicketRequest) (*messagingv1.CreateRealtimeTicketResponse, error) {
	if !s.d.RealtimeEnabled {
		return nil, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED,
			"real-time messaging is not available").WithMeta("feature", RealtimeFlagName)
	}
	if err := s.guard(ctx, uid, notGloballyOff); err != nil {
		return nil, err
	}
	if len(s.d.CursorKey) == 0 {
		return nil, errors.New("messaging: realtime ticket key is not configured")
	}
	exp := s.d.Now().Add(RealtimeTicketTTL).Unix()
	ticket, err := MintRealtimeTicket(s.d.CursorKey, uid, exp)
	if err != nil {
		return nil, err
	}
	return &messagingv1.CreateRealtimeTicketResponse{
		Ticket:           ticket,
		ExpiresInSeconds: int64(RealtimeTicketTTL / time.Second),
	}, nil
}

// MintRealtimeTicket builds an opaque URL-safe base64 AES-256-GCM ticket:
// plaintext = exp(8B big-endian) || uid(utf8)
// token     = base64url(nonce(12B) || gcmSeal(plaintext, aad=domain))
func MintRealtimeTicket(key []byte, uid string, expUnix int64) (string, error) {
	if len(key) == 0 || uid == "" || expUnix < 0 {
		return "", errors.New("messaging: invalid ticket inputs")
	}
	gcm, err := ticketAEAD(key)
	if err != nil {
		return "", fmt.Errorf("messaging: ticket cipher: %w", err)
	}
	plaintext := make([]byte, 8+len(uid))
	binary.BigEndian.PutUint64(plaintext[0:8], uint64(expUnix))
	copy(plaintext[8:], uid)
	nonce := make([]byte, gcm.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return "", fmt.Errorf("messaging: ticket nonce: %w", err)
	}
	sealed := gcm.Seal(nonce, nonce, plaintext, []byte(realtimeTicketDomain))
	return base64.RawURLEncoding.EncodeToString(sealed), nil
}

// VerifyRealtimeTicket decrypts, authenticates, and checks expiration of a ticket, returning the uid.
func VerifyRealtimeTicket(key []byte, token string, now time.Time) (string, error) {
	if len(key) == 0 || token == "" {
		return "", errors.New("invalid ticket")
	}
	gcm, err := ticketAEAD(key)
	if err != nil {
		return "", errors.New("invalid ticket")
	}
	raw, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil || len(raw) <= gcm.NonceSize()+gcm.Overhead()+8 {
		return "", errors.New("malformed ticket")
	}
	ns := gcm.NonceSize()
	plaintext, err := gcm.Open(nil, raw[:ns], raw[ns:], []byte(realtimeTicketDomain))
	if err != nil || len(plaintext) <= 8 {
		return "", errors.New("bad ticket signature")
	}
	rawExp := binary.BigEndian.Uint64(plaintext[0:8])
	if rawExp > math.MaxInt64 {
		return "", errors.New("expired ticket")
	}
	expUnix := int64(rawExp)
	if now.Unix() > expUnix {
		return "", errors.New("expired ticket")
	}
	uid := string(plaintext[8:])
	if uid == "" {
		return "", errors.New("empty uid")
	}
	return uid, nil
}

func ticketAEAD(key []byte) (cipher.AEAD, error) {
	h := sha256.New()
	h.Write([]byte(realtimeTicketDomain))
	h.Write(key)
	block, err := aes.NewCipher(h.Sum(nil))
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(block)
}
