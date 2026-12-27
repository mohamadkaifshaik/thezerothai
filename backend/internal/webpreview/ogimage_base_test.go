package webpreview

import (
	"bytes"
	"testing"
)

// Audit P8: the cached base canvas is pixel for pixel what drawing it gives, and a card drawn on a copy never changes it.
func TestNewCardCanvasMatchesDrawnBase(t *testing.T) {
	for _, badge := range []string{"POST", "VIDEO", "PROFILE"} {
		want := drawCardBase(badge)
		first := newCardCanvas(badge)
		if !bytes.Equal(first.Pix, want.Pix) || first.Rect != want.Rect || first.Stride != want.Stride {
			t.Fatalf("%s: first canvas differs from a drawn one", badge)
		}
		drawText(first, 76, 200, "SCRIBBLE", 4, colWhite)
		second := newCardCanvas(badge)
		if !bytes.Equal(second.Pix, want.Pix) {
			t.Fatalf("%s: drawing on one card changed the cached base", badge)
		}
	}
}

// Text the fonts cannot write (Urdu, Chinese, emoji alone) used to come out blank; the card says what it is.
func TestCards_TextTheFontCannotWrite(t *testing.T) {
	author := AuthorInfo{Handle: "asha", DisplayName: "\u0622\u0634\u0627"}
	card := func(b []byte, err error) string {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
		return string(b)
	}
	urdu, chinese := "\u0633\u0644\u0627\u0645 \u062f\u0646\u06cc\u0627", "\u4f60\u597d\u4e16\u754c 2026"
	named := AuthorInfo{Handle: "asha"}
	for _, body := range []string{urdu, chinese, "\U0001f389\U0001f389"} {
		if card(RenderPostCard(&PostPreview{Text: body, Author: author})) != card(RenderPostCard(&PostPreview{Author: named})) {
			t.Errorf("a post of %q does not read as \"View this post\" by its author", body)
		}
	}
	if card(RenderCommunityCard(&CommunityPreview{Name: urdu, Description: chinese})) != card(RenderCommunityCard(&CommunityPreview{Name: "A community on Dzeroth"})) {
		t.Error("community")
	}
	if card(RenderArticleCard(&ArticlePreview{Title: urdu, Excerpt: chinese, Author: named})) != card(RenderArticleCard(&ArticlePreview{Title: "An article on Dzeroth", Author: named})) {
		t.Error("article")
	}
	// A few emoji in a sentence only fall out of it, and accents fold to their letter.
	if got := sanitizeASCII("Caf\u00e9 meetup \U0001f389 in Bengal\u016bru"); got != "Cafe meetup in Bengaluru" {
		t.Errorf("folded = %q", got)
	}
}
