package messaging

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"math"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// RealtimeTicketTTL is the validity window of a WebSocket authentication ticket.
const RealtimeTicketTTL = 60 * time.Second

const realtimeTicketDomain = "dz-ws-ticket-v1|"

// CreateRealtimeTicket implements Service.CreateRealtimeTicket: mints an opaque
// HMAC-SHA256-signed ticket bound to uid + expiry + 8 random nonce bytes so
// clients authenticate /ws/messaging without putting Firebase ID tokens in URLs.
func (s *service) CreateRealtimeTicket(ctx context.Context, uid string, _ *messagingv1.CreateRealtimeTicketRequest) (*messagingv1.CreateRealtimeTicketResponse, error) {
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

// MintRealtimeTicket builds a URL-safe base64 HMAC-SHA256 ticket:
// payload = exp(8B big-endian) || nonce(8B) || uid(utf8)
// token   = base64url(payload || mac(32B))
func MintRealtimeTicket(key []byte, uid string, expUnix int64) (string, error) {
	if len(key) == 0 || uid == "" || expUnix < 0 {
		return "", errors.New("messaging: invalid ticket inputs")
	}
	payload := make([]byte, 16+len(uid))
	binary.BigEndian.PutUint64(payload[0:8], uint64(expUnix))
	if _, err := rand.Read(payload[8:16]); err != nil {
		return "", fmt.Errorf("messaging: ticket nonce: %w", err)
	}
	copy(payload[16:], uid)
	mac := computeTicketMAC(key, payload)
	raw := make([]byte, len(payload)+len(mac))
	copy(raw, payload)
	copy(raw[len(payload):], mac)
	return base64.RawURLEncoding.EncodeToString(raw), nil
}

// VerifyRealtimeTicket verifies signature and expiration, returning the uid.
func VerifyRealtimeTicket(key []byte, token string, now time.Time) (string, error) {
	if len(key) == 0 || token == "" {
		return "", errors.New("invalid ticket")
	}
	raw, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil || len(raw) <= 16+sha256.Size {
		return "", errors.New("malformed ticket")
	}
	payload := raw[:len(raw)-sha256.Size]
	gotMAC := raw[len(raw)-sha256.Size:]
	wantMAC := computeTicketMAC(key, payload)
	if !hmac.Equal(gotMAC, wantMAC) {
		return "", errors.New("bad ticket signature")
	}
	rawExp := binary.BigEndian.Uint64(payload[0:8])
	if rawExp > math.MaxInt64 {
		return "", errors.New("expired ticket")
	}
	expUnix := int64(rawExp)
	if now.Unix() > expUnix {
		return "", errors.New("expired ticket")
	}
	uid := string(payload[16:])
	if uid == "" {
		return "", errors.New("empty uid")
	}
	return uid, nil
}

func computeTicketMAC(key, payload []byte) []byte {
	h := hmac.New(sha256.New, key)
	h.Write([]byte(realtimeTicketDomain))
	h.Write(payload)
	return h.Sum(nil)
}
