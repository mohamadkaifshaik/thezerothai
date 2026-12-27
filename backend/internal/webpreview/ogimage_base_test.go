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

// The card font has Latin letters only. Text it cannot write used to come out blank; the card now says what it is.
func TestCards_TextTheFontCannotWrite(t *testing.T) {
	author := AuthorInfo{Handle: "asha", DisplayName: "\u0906\u0936\u093e"}
	card := func(b []byte, err error) string {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
		return string(b)
	}
	hindi, tamil := "\u0928\u092e\u0938\u094d\u0924\u0947 \u0926\u0941\u0928\u093f\u092f\u093e", "\u0bb5\u0ba3\u0b95\u0bcd\u0b95\u0bae\u0bcd 2026"
	named := AuthorInfo{Handle: "asha"}
	for _, body := range []string{hindi, tamil, "\U0001f389\U0001f389"} {
		if card(RenderPostCard(&PostPreview{Text: body, Author: author})) != card(RenderPostCard(&PostPreview{Author: named})) {
			t.Errorf("a post of %q does not read as \"View this post\" by its author", body)
		}
	}
	if card(RenderCommunityCard(&CommunityPreview{Name: hindi, Description: tamil})) != card(RenderCommunityCard(&CommunityPreview{Name: "A community on Dzeroth"})) {
		t.Error("community")
	}
	if card(RenderArticleCard(&ArticlePreview{Title: hindi, Excerpt: tamil, Author: named})) != card(RenderArticleCard(&ArticlePreview{Title: "An article on Dzeroth", Author: named})) {
		t.Error("article")
	}
	// A few emoji in a sentence only fall out of it, and accents fold to their letter.
	if got := sanitizeASCII("Caf\u00e9 meetup \U0001f389 in Bengal\u016bru"); got != "Cafe meetup in Bengaluru" {
		t.Errorf("folded = %q", got)
	}
}
