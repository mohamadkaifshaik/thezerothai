package webpreview

import (
	"strings"
	"testing"
	"time"
)

// Audit P8 baseline: one Open Graph post card, the only pure CPU-bound function the API runs per public request
// (fast-anything's candidate profile). From backend/:
//
//	go test -run '^$' -bench RenderPostCard -benchmem -count=10 ./internal/webpreview/
func BenchmarkRenderPostCard(b *testing.B) {
	p := &PostPreview{
		PostID:    "1234567890123456789",
		Author:    AuthorInfo{Handle: "bench", DisplayName: "Bench Author", Verified: true},
		Text:      strings.Repeat("A post long enough to wrap over several lines of the card. ", 6),
		CreatedAt: time.Date(2026, 12, 20, 12, 0, 0, 0, time.UTC),
		LikeCount: 1234, ReplyCount: 56, RepostCount: 78,
	}
	b.ReportAllocs()
	for b.Loop() {
		if _, err := RenderPostCard(p); err != nil {
			b.Fatal(err)
		}
	}
}
