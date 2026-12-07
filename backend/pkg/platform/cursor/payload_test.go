package cursor

import (
	"bytes"
	"testing"
	"time"
)

func TestPayload_RoundTrip(t *testing.T) {
	key := []byte("test-key")
	now := time.Now()
	want := []byte(`{"a":1,"b":"x|y"}`)
	tok := EncodePayloadAt(key, bind, want, now)
	if tok == "" {
		t.Fatal("empty token")
	}
	got, err := DecodePayloadAt(key, bind, tok, now.Add(time.Hour))
	if err != nil || !bytes.Equal(got, want) {
		t.Fatalf("got %q, %v; want %q", got, err, want)
	}
}

func TestPayload_WrongBinding(t *testing.T) {
	now := time.Now()
	tok := EncodePayloadAt([]byte("k"), bind, []byte("{}"), now)
	if _, err := DecodePayloadAt([]byte("k"), "other", tok, now); err != ErrInvalid {
		t.Fatalf("err = %v, want ErrInvalid", err)
	}
}

func TestPayload_Tamper(t *testing.T) {
	now := time.Now()
	tok := EncodePayloadAt([]byte("k"), bind, []byte("{}"), now)
	bad := tok[:len(tok)-2] + "AA"
	if bad == tok {
		bad = tok[:len(tok)-2] + "BB"
	}
	if _, err := DecodePayloadAt([]byte("k"), bind, bad, now); err != ErrInvalid {
		t.Fatalf("err = %v, want ErrInvalid", err)
	}
	if _, err := DecodePayloadAt([]byte("k"), bind, "not-a-token", now); err != ErrInvalid {
		t.Fatalf("err = %v, want ErrInvalid", err)
	}
}

func TestPayload_Expiry(t *testing.T) {
	now := time.Now()
	tok := EncodePayloadAt([]byte("k"), bind, []byte("{}"), now)
	if _, err := DecodePayloadAt([]byte("k"), bind, tok, now.Add(23*time.Hour)); err != nil {
		t.Fatalf("23h: %v", err)
	}
	if _, err := DecodePayloadAt([]byte("k"), bind, tok, now.Add(25*time.Hour)); err != ErrInvalid {
		t.Fatalf("25h err = %v, want ErrInvalid", err)
	}
}

func TestPayload_CursorTokenNotAPayload(t *testing.T) {
	now := time.Now()
	tok := EncodeAt([]byte("k"), bind, Cursor{CreatedAt: now, DocID: "d"}, now)
	if p, err := DecodePayloadAt([]byte("k"), bind, tok, now); err == nil {
		t.Fatalf("plain cursor token opened as payload: %q", p)
	}
}
