package webpreview

import (
	"image"
	"strings"
	"sync"
	"testing"

	"github.com/go-text/typesetting/language"
)

// Every script has its font, with the letters, the signs and what stands between words.
func TestShapedText_EveryScript(t *testing.T) {
	hello := map[language.Script]string{
		language.Devanagari: "नमस्ते",
		language.Bengali:    "নমস্কার",
		language.Tamil:      "வணக்கம்",
		language.Telugu:     "నమస్కారం",
		language.Kannada:    "ನಮಸ್ಕಾರ",
		language.Malayalam:  "നമസ്കാരം",
		language.Gujarati:   "નમસ્તે",
		language.Gurmukhi:   "ਸਤਿ ਸ੍ਰੀ ਅਕਾਲ",
		language.Oriya:      "ନମସ୍କାର",
	}
	if len(hello) != len(scriptFonts) {
		t.Fatalf("%d scripts tested, %d have a font", len(hello), len(scriptFonts))
	}
	for script, word := range hello {
		if !needsShaping(word) {
			t.Errorf("%s: not shaped", scriptFonts[script])
		}
		line := shapeLine(word+" 6:30, ok?", 4)
		if len(line.runs) != 1 || line.width == 0 {
			t.Errorf("%s: %d runs, %d wide", scriptFonts[script], len(line.runs), line.width)
			continue
		}
		for _, g := range line.runs[0].Glyphs {
			if g.GlyphID == 0 {
				t.Errorf("%s: a letter has no glyph", scriptFonts[script])
			}
		}
		img := image.NewRGBA(image.Rect(0, 0, 900, 120))
		line.draw(img, 20, 40, 4, colWhite)
		if !inked(img, img.Rect) {
			t.Errorf("%s: nothing drawn", scriptFonts[script])
		}
	}
}

// The letters of a cluster join: क्ष is one shape, not three.
func TestShapedText_Joins(t *testing.T) {
	joined, apart := shapeLine("क्ष", 4), shapeLine("क\u094d\u200cष", 4)
	if len(joined.runs[0].Glyphs) != 1 || joined.width >= apart.width {
		t.Fatalf("%d glyphs, %d wide; apart %d", len(joined.runs[0].Glyphs), joined.width, apart.width)
	}
}

func TestShapedText_LatinKeepsTheCardFont(t *testing.T) {
	for _, s := range []string{"Badminton at 6:30", "Café 🎉", "سلام", "你好"} {
		if needsShaping(s) {
			t.Errorf("%q is shaped", s)
		}
	}
	if one, two := shapeLine("आज शाम", 4).width, shapeLine("आज 🎉 शाम", 4).width; one != two {
		t.Errorf("an emoji left out leaves a gap: %d, %d", one, two)
	}
}

// Long text stays inside its column and above the line of the footer, on the cards with the most of it.
func TestShapedCards_StayInside(t *testing.T) {
	long := strings.Repeat("क्षत्रिय श्री कृष्ण इंदिरानगर ", 60)
	author := AuthorInfo{Handle: "asha", DisplayName: long}
	for name, render := range map[string]func() ([]byte, error){
		"post": func() ([]byte, error) {
			return RenderPostCard(&PostPreview{Text: long, Author: author, CommunityName: long})
		},
		"plan": func() ([]byte, error) {
			return RenderPlanCard(&PlanPreview{Title: long, Venue: long, Organiser: author})
		},
		"community": func() ([]byte, error) { return RenderCommunityCard(&CommunityPreview{Name: long, Description: long}) },
		"article": func() ([]byte, error) {
			return RenderArticleCard(&ArticlePreview{Title: long, Excerpt: long, Author: author})
		},
		"profile": func() ([]byte, error) { return RenderProfileCard(&ProfilePreview{User: author, Bio: long}) },
	} {
		data, err := render()
		if err != nil {
			t.Fatal(err)
		}
		img, _, err := image.Decode(strings.NewReader(string(data)))
		if err != nil {
			t.Fatal(err)
		}
		// Between the text and the card's edge, and just above the footer's rule.
		if inked(img, image.Rect(1126, 200, 1160, 520)) || inked(img, image.Rect(80, 516, 1120, 524)) {
			t.Errorf("%s: text runs out of its place", name)
		}
	}
}

// Requests draw at the same time.
func TestShapedText_Concurrent(t *testing.T) {
	want := shapeLine("नमस्ते தமிழ் ಕನ್ನಡ", 4).width
	var wg sync.WaitGroup
	for range 16 {
		wg.Go(func() {
			if got := shapeLine("नमस्ते தமிழ் ಕನ್ನಡ", 4).width; got != want {
				t.Errorf("width %d, want %d", got, want)
			}
		})
	}
	wg.Wait()
}

// inked reports whether area holds a pixel that differs from its top left one.
func inked(img image.Image, area image.Rectangle) bool {
	first := img.At(area.Min.X, area.Min.Y)
	for y := area.Min.Y; y < area.Max.Y; y++ {
		for x := area.Min.X; x < area.Max.X; x++ {
			if img.At(x, y) != first {
				return true
			}
		}
	}
	return false
}
