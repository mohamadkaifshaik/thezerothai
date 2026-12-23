package cursor

import (
	"errors"
	"testing"
	"time"
)

func TestNameToken(t *testing.T) {
	key := []byte("k")
	now := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	anyID := func(string) bool { return true }
	binding := NameBinding("lists", "viewer", "go")
	want := Name{Lower: "go: a|b", ID: "42"}
	token := EncodeNameAt(key, binding, want, now)

	got, ok, err := DecodeNameAt(key, binding, token, now, anyID)
	if err != nil || !ok || got != want {
		t.Fatalf("round trip = %+v, %v, %v; want %+v", got, ok, err, want)
	}
	if _, ok, err := DecodeNameAt(key, binding, "", now, anyID); ok || err != nil {
		t.Errorf("an empty token = %v, %v; want the first page", ok, err)
	}
	for name, open := range map[string]func() error{
		"another viewer": func() error {
			_, _, err := DecodeNameAt(key, NameBinding("lists", "other", "go"), token, now, anyID)
			return err
		},
		"another prefix": func() error {
			_, _, err := DecodeNameAt(key, NameBinding("lists", "viewer", "gol"), token, now, anyID)
			return err
		},
		"another list": func() error {
			_, _, err := DecodeNameAt(key, NameBinding("communities", "viewer", "go"), token, now, anyID)
			return err
		},
		"a refused id": func() error {
			_, _, err := DecodeNameAt(key, binding, token, now, func(string) bool { return false })
			return err
		},
		"a plain cursor": func() error {
			_, _, err := DecodeNameAt(key, binding, EncodeAt(key, binding, Cursor{CreatedAt: now, DocID: "42"}, now), now, anyID)
			return err
		},
	} {
		if err := open(); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: err = %v, want ErrInvalid", name, err)
		}
	}
}
