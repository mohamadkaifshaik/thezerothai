package moderation

import (
	"errors"
	"testing"
	"time"
)

func TestPageToken(t *testing.T) {
	at := time.Date(2026, 12, 1, 9, 30, 0, 123456000, time.UTC)
	r := (&FirestoreRepo{}).WithCursorKey([]byte("cursor-key"))
	token := r.sealPage("moderation|appeals", at, "9:case-1")

	got, err := r.openPage("moderation|appeals", token)
	if err != nil || !got.CreatedAt.Equal(at) || got.DocID != "9:case-1" {
		t.Fatalf("round trip = %+v, %v", got, err)
	}
	other := (&FirestoreRepo{}).WithCursorKey([]byte("another-key"))
	for name, open := range map[string]func() error{
		"another queue": func() error { _, err := r.openPage("moderation|cases|PENDING||", token); return err },
		"another key":   func() error { _, err := other.openPage("moderation|appeals", token); return err },
		"no key":        func() error { _, err := (&FirestoreRepo{}).openPage("moderation|appeals", token); return err },
		// The unsealed format the queues issued before.
		"an old token": func() error { _, err := r.openPage("moderation|appeals", "eyJhIjoxLCJpIjoiYyJ9"); return err },
	} {
		if err := open(); !errors.Is(err, ErrBadPageToken) {
			t.Errorf("%s: err = %v, want ErrBadPageToken", name, err)
		}
	}
	if got := (&FirestoreRepo{}).sealPage("moderation|appeals", at, "c"); got != "" {
		t.Errorf("without a key = %q, want no next page", got)
	}
}
