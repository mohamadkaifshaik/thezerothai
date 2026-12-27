package moderation

import (
	"context"
	"testing"
	"time"
)

type countedRestrictions struct {
	r     Restrictions
	reads int
}

func (c *countedRestrictions) Restrictions(context.Context, string) (Restrictions, error) {
	c.reads++
	return c.r, nil
}

// The instance that writes a restriction enforces it on the account's next call, not after RestrictionTTL.
func TestRestrictionCache_ForgetReadsTheNewSummary(t *testing.T) {
	now := time.Date(2026, 12, 27, 9, 0, 0, 0, time.UTC)
	src := &countedRestrictions{}
	c := NewRestrictionCache(src, func() time.Time { return now })
	get := func() Restrictions {
		t.Helper()
		r, err := c.Get(context.Background(), "u")
		if err != nil {
			t.Fatal(err)
		}
		return r
	}
	get()
	src.r.MessagingUntil = now.Add(time.Hour)
	if get().Messaging(now) || src.reads != 1 {
		t.Fatalf("the cache is not used: %d reads", src.reads)
	}
	c.Forget("u")
	if !get().Messaging(now) {
		t.Fatal("the restriction is not seen after Forget")
	}
}
