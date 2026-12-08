package messaging

import (
	"bytes"
	"encoding/base64"
	"testing"
	"time"
)

func TestRealtimeTicket_EncryptsUIDAndVerifies(t *testing.T) {
	key := []byte("0123456789abcdef0123456789abcdef")
	uid := "secret-firebase-uid-12345"
	now := time.Now().UTC()

	token, err := MintRealtimeTicket(key, uid, now.Add(time.Minute).Unix())
	if err != nil {
		t.Fatalf("MintRealtimeTicket: %v", err)
	}
	raw, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil {
		t.Fatalf("base64 decode: %v", err)
	}
	if bytes.Contains(raw, []byte(uid)) {
		t.Fatal("decoded realtime ticket leaked raw uid")
	}

	gotUID, err := VerifyRealtimeTicket(key, token, now)
	if err != nil {
		t.Fatalf("VerifyRealtimeTicket: %v", err)
	}
	if gotUID != uid {
		t.Fatalf("uid = %q, want %q", gotUID, uid)
	}
	if _, err := VerifyRealtimeTicket(key, token, now.Add(2*time.Minute)); err == nil {
		t.Fatal("expected expired ticket to fail")
	}
	if _, err := VerifyRealtimeTicket([]byte("wrong-key-0123456789abcdef012345"), token, now); err == nil {
		t.Fatal("expected wrong key to fail")
	}
}
