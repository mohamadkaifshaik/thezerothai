package webpreview

import (
	"bytes"
	"embed"
	"image"
	"image/color"
	"image/draw"
	"strings"
	"sync"
	"unicode"

	"github.com/go-text/typesetting/di"
	"github.com/go-text/typesetting/font"
	ot "github.com/go-text/typesetting/font/opentype"
	"github.com/go-text/typesetting/language"
	"github.com/go-text/typesetting/shaping"
	"golang.org/x/image/math/fixed"
	"golang.org/x/image/vector"
	"golang.org/x/text/unicode/norm"
)

// Text with letters of an Indian script. The card font has Latin letters only, and these scripts join, reorder and stack
// theirs, so such text is shaped (HarfBuzz) and drawn from the outlines of a Noto Sans font of its script. Text without
// one never comes here: it keeps the card font.

//go:embed fonts/*.ttf
var fontFiles embed.FS

var scriptFonts = map[language.Script]string{
	language.Devanagari: "Devanagari",
	language.Bengali:    "Bengali",
	language.Tamil:      "Tamil",
	language.Telugu:     "Telugu",
	language.Kannada:    "Kannada",
	language.Malayalam:  "Malayalam",
	language.Gujarati:   "Gujarati",
	language.Gurmukhi:   "Gurmukhi",
	language.Oriya:      "Oriya",
}

// parsedFonts holds each script's *font.Font, read the first time a card needs it; nil when it could not be read.
var parsedFonts sync.Map

func scriptFont(s language.Script) *font.Font {
	if f, ok := parsedFonts.Load(s); ok {
		return f.(*font.Font)
	}
	var parsed *font.Font
	if data, err := fontFiles.ReadFile("fonts/NotoSans" + scriptFonts[s] + "-Medium.ttf"); err == nil {
		if face, err := font.ParseTTF(bytes.NewReader(data)); err == nil {
			parsed = face.Font
		}
	}
	f, _ := parsedFonts.LoadOrStore(s, parsed)
	return f.(*font.Font)
}

// maxShapedRunes bounds the work of one text; a card shows far fewer.
const maxShapedRunes = 600

// indicScript is the script of r when there is a font for it.
func indicScript(r rune) (language.Script, bool) {
	if r < 0x0900 {
		return 0, false
	}
	s := language.LookupScript(r)
	_, ok := scriptFonts[s]
	return s, ok
}

func needsShaping(s string) bool {
	return strings.ContainsFunc(s, func(r rune) bool { _, ok := indicScript(r); return ok })
}

// shapedText is one line, ready to draw. Units are pixels.
type shapedText struct {
	runs  []shaping.Output
	width int
}

// shapedSize is the font size whose letters stand as tall as the card font's at scale.
func shapedSize(scale int) int { return scale * 17 / 2 }

// shapeLine shapes s. A letter goes to the font of its script; spaces, digits, Latin letters and signs stay with the
// letter before them. What the fonts lack (emoji, other scripts) is left out.
func shapeLine(s string, scale int) shapedText {
	text := []rune(norm.NFC.String(s))
	if len(text) > maxShapedRunes {
		text = text[:maxShapedRunes]
	}
	var current language.Script
	for _, r := range text {
		if script, ok := indicScript(r); ok {
			current = script
			break
		}
	}
	type run struct {
		script language.Script
		face   *font.Face
		text   []rune
	}
	var runs []run
	faces := map[language.Script]*font.Face{}
	spaced := false
	for _, r := range text {
		if script, ok := indicScript(r); ok {
			current = script
		}
		face, ok := faces[current]
		if !ok {
			if f := scriptFont(current); f != nil {
				face = font.NewFace(f)
			}
			faces[current] = face
		}
		if face == nil {
			continue
		}
		if unicode.IsSpace(r) {
			r = ' '
		}
		// The joiners pick the form of a letter and have no glyph of their own.
		if _, ok := face.NominalGlyph(r); !ok && r != '\u200c' && r != '\u200d' {
			continue
		}
		// An emoji left out leaves one space, not two.
		if r == ' ' && spaced {
			continue
		}
		spaced = r == ' '
		if n := len(runs); n == 0 || runs[n-1].script != current {
			runs = append(runs, run{script: current, face: face})
		}
		runs[len(runs)-1].text = append(runs[len(runs)-1].text, r)
	}
	var out shapedText
	var width fixed.Int26_6
	var shaper shaping.HarfbuzzShaper
	for _, r := range runs {
		o := shaper.ShapeNoExtents(shaping.Input{
			Text: r.text, RunEnd: len(r.text), Direction: di.DirectionLTR, Face: r.face, Script: r.script,
			Size: fixed.I(shapedSize(scale)),
		})
		out.runs = append(out.runs, o)
		width += o.Advance
	}
	out.width = width.Ceil()
	return out
}

// draw puts the line at x, its letters on the line the card font's would stand on at y.
func (t shapedText) draw(img *image.RGBA, x, y, scale int, col color.RGBA) {
	size := shapedSize(scale)
	// Room for the signs above and below the letters, and for one that leans out at either end.
	pad, up, down := size/2, size*5/4, size*3/4
	base := y + 7*scale
	area := image.Rect(x-pad, base-up, x+t.width+pad, base+down)
	raster := vector.NewRasterizer(area.Dx(), area.Dy())
	dot := fixed.I(pad)
	for _, run := range t.runs {
		unit := float32(size) / float32(run.Face.Upem())
		for _, g := range run.Glyphs {
			outline, ok := run.Face.GlyphDataOutline(g.GlyphID)
			if ok {
				gx, gy := toPixels(dot+g.XOffset), float32(up)-toPixels(g.YOffset)
				at := func(p font.SegmentPoint) (float32, float32) { return gx + p.X*unit, gy - p.Y*unit }
				open := false
				for _, seg := range outline.Segments {
					ax, ay := at(seg.Args[0])
					switch seg.Op {
					case ot.SegmentOpMoveTo:
						if open {
							raster.ClosePath()
						}
						open = true
						raster.MoveTo(ax, ay)
					case ot.SegmentOpLineTo:
						raster.LineTo(ax, ay)
					case ot.SegmentOpQuadTo:
						bx, by := at(seg.Args[1])
						raster.QuadTo(ax, ay, bx, by)
					case ot.SegmentOpCubeTo:
						bx, by := at(seg.Args[1])
						cx, cy := at(seg.Args[2])
						raster.CubeTo(ax, ay, bx, by, cx, cy)
					}
				}
				if open {
					raster.ClosePath()
				}
			}
			dot += g.Advance
		}
	}
	raster.DrawOp = draw.Over
	raster.Draw(img, area, image.NewUniform(col), image.Point{})
}

func toPixels(v fixed.Int26_6) float32 { return float32(v) / 64 }

// drawWrappedShaped is drawWrappedText for text that needs shaping. Its lines are further apart: the scripts have signs
// above and below their letters.
func drawWrappedShaped(img *image.RGBA, x, y, maxW int, s string, scale int, col color.RGBA, maxLines int) int {
	if r := []rune(s); len(r) > maxShapedRunes {
		s = string(r[:maxShapedRunes])
	}
	lineH := 14 * scale
	fits := func(line string) bool { return shapeLine(line, scale).width <= maxW }
	var lines []string
	cur := ""
	for _, w := range strings.Fields(s) {
		switch cand := strings.TrimSpace(cur + " " + w); {
		case cur == "" || fits(cand):
			cur = cand
		default:
			lines = append(lines, cur)
			cur = w
		}
		if len(lines) > maxLines {
			break
		}
	}
	lines = append(lines, cur)
	truncated := len(lines) > maxLines
	if truncated {
		lines = lines[:maxLines]
	}
	for i, line := range lines {
		if last := i == len(lines)-1; !fits(line) || last && truncated {
			line = shortened(line, fits)
		}
		shapeLine(line, scale).draw(img, x, y+i*lineH, scale, col)
	}
	return y + len(lines)*lineH
}

// shortened cuts whole letters off the end of line until it fits with "..." after it.
func shortened(line string, fits func(string) bool) string {
	runes := []rune(line)
	for len(runes) > 1 && !fits(string(runes)+"...") {
		runes = runes[:len(runes)-1]
		// A sign that joined the letter just cut to the one before it goes with it.
		for len(runes) > 1 && (unicode.Is(unicode.Mn, runes[len(runes)-1]) || runes[len(runes)-1] == ' ') {
			runes = runes[:len(runes)-1]
		}
	}
	return strings.TrimRight(string(runes), " ") + "..."
}
