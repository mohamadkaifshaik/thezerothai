package cursor

import (
	"strconv"
	"strings"
	"time"
)

// payloadAADLabel separates payload tokens from (createdAt, docId) tokens: the AEAD additional data differs, so a
// token of one kind never opens as the other even for the same binding.
const payloadAADLabel = "dzeroth-cursor-v2-payload|"

// EncodePayloadAt seals an opaque caller payload (typically JSON) into a page token bound to binding, issued now.
// It has the same sealing, binding and TTL semantics as EncodeAt; use it when a position is richer than
// (createdAt, docId), e.g. a feed that pages several sources at once.
func EncodePayloadAt(key []byte, binding string, payload []byte, now time.Time) string {
	plain := strconv.FormatInt(now.UnixMicro(), 10) + "|" + string(payload)
	return seal(key, payloadAADLabel+binding, plain)
}

// DecodePayloadAt opens a token produced by EncodePayloadAt for the same binding and returns its payload. Any
// malformed, tampered, wrong-binding or expired (older than TTL) token is ErrInvalid. An empty token is invalid
// here: callers treat "" as the first page before calling.
func DecodePayloadAt(key []byte, binding, token string, now time.Time) ([]byte, error) {
	plain, err := open(key, payloadAADLabel+binding, token)
	if err != nil {
		return nil, err
	}
	parts := strings.SplitN(plain, "|", 2)
	if len(parts) != 2 {
		return nil, ErrInvalid
	}
	if _, err := checkIssued(parts[0], now, TTL); err != nil {
		return nil, err
	}
	return []byte(parts[1]), nil
}
