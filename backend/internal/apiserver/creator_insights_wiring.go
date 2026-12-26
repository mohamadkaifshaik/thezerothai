// creator_insights_wiring.go adapts posts to identity's consumer-side TopPostsReader (identity cannot import posts) for
// GetCreatorInsights (F2): the conversion, the 140-character text preview and the index-missing mapping.
package apiserver

import (
	"context"
	"errors"
	"unicode"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// topPostTextMax is CreatorTopPost.text's cut, in characters (runes).
const topPostTextMax = 140

// topPostsSource is the one method of posts.FirestoreRepo the adapter needs.
type topPostsSource interface {
	TopPostsByViews(ctx context.Context, uid string, limit int) ([]*posts.Post, error)
}

// topPostsAdapter implements identity.TopPostsReader.
type topPostsAdapter struct{ src topPostsSource }

func (a topPostsAdapter) TopPostsByViews(ctx context.Context, uid string, limit int) ([]identity.TopPost, error) {
	ps, err := a.src.TopPostsByViews(ctx, uid, limit)
	if errors.Is(err, posts.ErrTopPostsIndexMissing) {
		return nil, identity.ErrTopPostsUnavailable
	}
	if err != nil {
		return nil, err
	}
	out := make([]identity.TopPost, 0, len(ps))
	for _, p := range ps {
		thumb := ""
		if len(p.Media) > 0 {
			thumb = p.Media[0].ThumbURL
		}
		out = append(out, identity.TopPost{
			ID: p.ID, Text: cutText(p.Text, topPostTextMax), CreatedAt: p.CreatedAt, ViewCount: p.ViewCount,
			LikeCount: p.LikeCount, RepostCount: p.RepostCount, ReplyCount: p.ReplyCount, QuoteCount: p.QuoteCount, ThumbURL: thumb,
		})
	}
	return out, nil
}

// cutText is s cut to at most n runes without splitting a grapheme cluster: the cut moves back while the first rune
// left out extends the one before it (a combining mark, a variation selector, a skin tone, a tag, a ZWJ or the rune after
// one), and an odd run of regional indicators (half a flag) is dropped. Not full UAX #29; enough for a 140-rune preview.
func cutText(s string, n int) string {
	r := []rune(s)
	if len(r) <= n {
		return s
	}
	k := n
	for k > 0 && (extendsCluster(r[k]) || r[k-1] == '\u200D') {
		k--
	}
	if k > 0 && regionalIndicator(r[k-1]) && regionalIndicator(r[k]) {
		run := 0
		for j := k - 1; j >= 0 && regionalIndicator(r[j]); j-- {
			run++
		}
		if run%2 == 1 {
			k--
		}
	}
	return string(r[:k])
}

// extendsCluster reports a rune that belongs to the cluster before it.
func extendsCluster(c rune) bool {
	return unicode.In(c, unicode.Mn, unicode.Me) || c == '\u200D' || (c >= '\uFE00' && c <= '\uFE0F') ||
		(c >= 0x1F3FB && c <= 0x1F3FF) || (c >= 0xE0020 && c <= 0xE007F)
}

func regionalIndicator(c rune) bool { return c >= 0x1F1E6 && c <= 0x1F1FF }
