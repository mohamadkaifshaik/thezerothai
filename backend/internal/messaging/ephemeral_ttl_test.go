package messaging

import (
	"testing"
	"time"
)

func TestBucketTTLAndReadTimeExpiry(t *testing.T) {
	cases := []struct {
		sec  int64
		want time.Duration
	}{
		{0, 0},
		{-10, 0},
		{60, 5 * time.Minute},
		{300, 5 * time.Minute},
		{1800, time.Hour},
		{3600, time.Hour},
		{86400, 24 * time.Hour},
		{7 * 86400, 7 * 24 * time.Hour},
		{90 * 86400, CiphertextRetention},
	}
	for _, tc := range cases {
		if got := bucketTTL(tc.sec); got != tc.want {
			t.Errorf("bucketTTL(%d) = %v, want %v", tc.sec, got, tc.want)
		}
	}

	now := time.Date(2026, 12, 8, 12, 0, 0, 0, time.UTC)
	row := MessageRow{
		ID: "0123456789abcdef0123456789abcdef",
		MsgDoc: MsgDoc{
			SenderID:   alice,
			State:      msgVisible,
			Ciphertext: []byte("secret"),
			Commitment: make([]byte, 32),
			MlsGen:     1,
			MlsEpoch:   1,
			CtExpireAt: now.Add(5 * time.Minute),
			CreatedAt:  now,
		},
	}

	// Before expiry: ciphertext is served.
	before := messageOfAt(row, aliceBobConv, bob, now.Add(4*time.Minute))
	if before.GetCiphertextRemoved() || len(before.GetCiphertext()) == 0 {
		t.Fatalf("expected ciphertext before expiry")
	}

	// At/after expiry: ciphertext is withheld even before background sweep.
	after := messageOfAt(row, aliceBobConv, bob, now.Add(5*time.Minute))
	if !after.GetCiphertextRemoved() || len(after.GetCiphertext()) != 0 {
		t.Fatalf("expected ciphertext withheld after expiry, got removed=%v len=%d", after.GetCiphertextRemoved(), len(after.GetCiphertext()))
	}
}
