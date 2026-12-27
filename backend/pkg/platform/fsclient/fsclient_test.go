package fsclient

import (
	"context"
	"testing"
)

// The pooled client is accepted by the SDK and dials the emulator like the plain one (local dev and CI use it).
func TestNew_WithEmulator(t *testing.T) {
	t.Setenv("FIRESTORE_EMULATOR_HOST", "127.0.0.1:1")
	c, err := New(context.Background(), "demo-fsclient")
	if err != nil {
		t.Fatal(err)
	}
	if err := c.Close(); err != nil {
		t.Fatal(err)
	}
}
