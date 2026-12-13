package media

import (
	"strconv"
	"strings"
	"testing"
	"time"
)

// The serving copy may live in the viewer's own cache, never in a shared one, and never longer than the signed read that
// fetched it (apiserver's mediaSignedURLTTL, 30 minutes), so a block or a privacy change is not outlived by a CDN copy.
func TestServingCacheControlStaysPrivateAndShort(t *testing.T) {
	const signedReadTTL = 30 * time.Minute
	directives := map[string]string{}
	for _, part := range strings.Split(servingCacheControl, ",") {
		k, v, _ := strings.Cut(strings.TrimSpace(part), "=")
		directives[k] = v
	}
	if _, ok := directives["private"]; !ok {
		t.Fatalf("servingCacheControl %q must be private", servingCacheControl)
	}
	if _, ok := directives["public"]; ok {
		t.Fatalf("servingCacheControl %q must not be public", servingCacheControl)
	}
	secs, err := strconv.Atoi(directives["max-age"])
	if err != nil {
		t.Fatalf("servingCacheControl %q needs a numeric max-age: %v", servingCacheControl, err)
	}
	if got := time.Duration(secs) * time.Second; got <= 0 || got > signedReadTTL {
		t.Fatalf("max-age %v, want within (0, %v]", got, signedReadTTL)
	}
}
