package apiserver

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// A delivered URL must never arrive nearly expired: a five-minute video started late in its window would otherwise hit
// 403 mid-stream (media audit M-14). The cache may hand out a URL for at most mediaSignedCacheTTL after signing, so the
// shortest life left is mediaSignedURLTTL - mediaSignedCacheTTL, and that must cover mediaSignedMinRemaining, which in
// turn bounds the objects' browser max-age (media.servingCacheControl, 1800 s).
func TestMediaSignedURLsKeepEnoughLife(t *testing.T) {
	if got := mediaSignedURLTTL - mediaSignedCacheTTL; got < mediaSignedMinRemaining {
		t.Fatalf("a cached URL can be delivered with %s left, want at least %s", got, mediaSignedMinRemaining)
	}
	if mediaSignedMinRemaining < 30*time.Minute {
		t.Fatalf("mediaSignedMinRemaining = %s is below the serving max-age of 30 minutes", mediaSignedMinRemaining)
	}
	if mediaSignedURLTTL > 7*24*time.Hour {
		t.Fatalf("mediaSignedURLTTL = %s exceeds the V4 signed URL maximum of 7 days", mediaSignedURLTTL)
	}
}

// The delivery cache keeps at least a few hundred-reference feed pages: 4,000 distinct signed URLs stay cached, so a
// cold instance does not re-sign references it handed out moments ago.
func TestMediaDeliveryCacheHoldsManyPages(t *testing.T) {
	d := newMediaDelivery("https://media.example/b", func(context.Context, string, time.Duration) (string, error) {
		return "", nil
	})
	const refs = 4000
	for i := 0; i < refs; i++ {
		d.cache.Set(fmt.Sprintf("m/%019d.jpg", i), "signed")
	}
	for i := 0; i < refs; i++ {
		if _, ok := d.cache.Get(fmt.Sprintf("m/%019d.jpg", i)); !ok {
			t.Fatalf("reference %d of %d was evicted; cache size %d is too small", i, refs, mediaSignCacheSize)
		}
	}
}
