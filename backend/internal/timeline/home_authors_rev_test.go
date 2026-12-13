package timeline

import (
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// TestHome_SinceTokenRetiredWhenTheAuthorSetChanges: a Home since_token carries the fingerprint of the authors Home
// showed when it was issued. Muting, blocking, being blocked by or following an author changes the set, so the old
// token is VALIDATION since_token (the client reads Home again from the first page and drops the hidden author's
// cached rows, which an in-memory hide loses on restart). An unchanged set keeps refreshing with its token.
func TestHome_SinceTokenRetiredWhenTheAuthorSetChanges(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name   string
		change func(s *graph.Snapshot)
	}{
		{"mute", func(s *graph.Snapshot) { s.Muted = map[string]bool{"f2": true} }},
		{"block", func(s *graph.Snapshot) { s.Blocked = map[string]bool{"f2": true} }},
		{"blocked by", func(s *graph.Snapshot) { s.BlockedBy = map[string]bool{"f2": true} }},
		{"follow", func(s *graph.Snapshot) { s.Following["f9"] = true }},
		{"unfollow", func(s *graph.Snapshot) { delete(s.Following, "f2") }},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			r := newRig(t)
			r.follow("me", 3)
			r.posts.add("f2", r.ms(-time.Hour))
			cold := r.mustHome("", "", 20)
			if cold.GetSinceToken() == "" {
				t.Fatal("cold open returned no since_token")
			}
			// Same set: the token keeps working.
			again := r.mustHome(cold.GetSinceToken(), "", 20)

			snap := r.graph.snaps["me"]
			tt.change(&snap)
			r.graph.snaps["me"] = snap
			_, err := r.home("me", again.GetSinceToken(), "", 20)
			wantField(t, err, fieldSince)
		})
	}
}

// TestHome_SinceTokenWithoutFingerprintIsRetiredOnce: a since_token issued before Home sealed the fingerprint opens with
// revision 0 and is retired once; the cold open that follows issues one that refreshes.
func TestHome_SinceTokenWithoutFingerprintIsRetiredOnce(t *testing.T) {
	t.Parallel()
	r := newRig(t)
	r.follow("me", 2)
	old := r.srv.codec.encodeSince(homeFeed("me"), pos(r.clock.Now().Add(-time.Hour).UnixMilli(), 5))
	_, err := r.home("me", old, "", 20)
	wantField(t, err, fieldSince)
	cold := r.mustHome("", "", 20)
	r.mustHome(cold.GetSinceToken(), "", 20)
}
