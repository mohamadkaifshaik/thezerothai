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
