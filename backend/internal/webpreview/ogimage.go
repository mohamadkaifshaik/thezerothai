package webpreview

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/draw"
	"image/png"
	"math"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"unicode"

	"golang.org/x/text/unicode/norm"
)

var (
	colNavyBg     = color.RGBA{0x0D, 0x15, 0x28, 0xFF}
	colCardBg     = color.RGBA{0x14, 0x1F, 0x38, 0xFF}
	colCardBorder = color.RGBA{0x24, 0x33, 0x54, 0xFF}
	colTeal       = color.RGBA{0x19, 0xD3, 0xBE, 0xFF}
	colTealDim    = color.RGBA{0x11, 0x38, 0x3F, 0xFF}
	colAmber      = color.RGBA{0xF5, 0x9E, 0x0B, 0xFF}
	colWhite      = color.RGBA{0xF8, 0xFA, 0xFC, 0xFF}
	colMuted      = color.RGBA{0x94, 0xA3, 0xB8, 0xFF}
	colSubtle     = color.RGBA{0x64, 0x74, 0x8B, 0xFF}
	colPillBg     = color.RGBA{0x1E, 0x29, 0x3B, 0xFF}
)

// RenderBrandCard renders the generic Dzeroth 1200x630 PNG OG card.
func RenderBrandCard() ([]byte, error) {
	img := newCardCanvas("DZEROTH")
	drawWrappedText(img, 76, 210, 1040, "Your plans deserve company.", 6, colWhite, 2)
	drawWrappedText(img, 76, 360, 1040, "Meet builders, founders, and thoughtful people nearby. Calm feeds, real plans, and E2EE chat.", 3, colMuted, 3)
	drawFooter(img, "dzeroth.com")
	return encodePNG(img)
}

// RenderPlanCard renders a 1200x630 PNG card for a shared public Plan (Beacon).
func RenderPlanCard(p *PlanPreview) ([]byte, error) {
	badge := strings.ToUpper(activityLabel(p.Activity) + " PLAN")
	img := newCardCanvas(badge)

	// Status & spots pill row.
	statusText := strings.ToUpper(statusLabel(p.Status))
	statusColor := colTeal
	if p.Status == "full" || p.Status == "ended" || p.Status == "cancelled" {
		statusColor = colAmber
	}
	drawPill(img, 76, 152, statusText, 2, colTealDim, statusColor)
	spotsText := fmt.Sprintf("%d OF %d SPOTS LEFT", p.SpotsLeft(), p.OpenSpots)
	if p.Status == "full" {
		spotsText = fmt.Sprintf("%d/%d SPOTS FILLED", p.AcceptedCount, p.OpenSpots)
	}
	drawPill(img, 76+pillWidth(statusText, 2)+16, 152, spotsText, 2, colPillBg, colWhite)

	// Plan title.
	y := drawWrappedText(img, 76, 224, 1048, cardText(p.Title, "A plan on Dzeroth"), 5, colWhite, 2)

	// Time, venue, cost lines.
	y += 22
	if !p.StartAt.IsZero() {
		timeLine := fmt.Sprintf("%s  (%d min)", formatISTTime(p.StartAt), p.DurationMin)
		y = drawWrappedText(img, 76, y, 1048, timeLine, 3, colTeal, 1) + 12
	}
	loc := cardText(p.Venue, "")
	if loc == "" {
		loc = p.AreaLabel
	} else if p.AreaLabel != "" {
		loc += " · " + p.AreaLabel
	}
	if loc != "" {
		y = drawWrappedText(img, 76, y, 1048, loc, 3, colMuted, 1) + 12
	}
	if c := costLabel(p.Cost); c != "" {
		drawWrappedText(img, 76, y, 1048, c, 2, colSubtle, 1)
	}

	footer := "Hosted by @" + p.Organiser.Handle + "  ·  Open on Dzeroth"
	drawFooter(img, footer)
	return encodePNG(img)
}

// RenderCommunityCard renders a 1200x630 PNG card for a public community header.
func RenderCommunityCard(c *CommunityPreview) ([]byte, error) {
	img := newCardCanvas("COMMUNITY")
	members := formatCompactCount(c.MemberCount) + " MEMBERS"
	if c.MemberCount == 1 {
		members = "1 MEMBER"
	}
	drawPill(img, 76, 152, members, 2, colTealDim, colTeal)
	if c.Archived {
		drawPill(img, 76+pillWidth(members, 2)+16, 152, "ARCHIVED", 2, colPillBg, colAmber)
	}
	y := drawWrappedText(img, 76, 224, 1048, cardText(c.Name, "A community on Dzeroth"), 5, colWhite, 2)
	if about := cardText(c.Description, ""); about != "" {
		drawWrappedText(img, 76, y+22, 1048, about, 3, colMuted, 3)
	}
	drawFooter(img, "Join the conversation  ·  Open on Dzeroth")
	return encodePNG(img)
}

// RenderPostCard renders a 1200x630 PNG quote-card for a text, poll, or fallback post preview.
func RenderPostCard(p *PostPreview) ([]byte, error) {
	badge := "POST"
	if p.PrimaryVideo() != nil {
		badge = "VIDEO"
	} else if p.Poll != nil {
		badge = "POLL"
	}
	img := newCardCanvas(badge)

	// Author line.
	authorLine := cardName(p.Author)
	if handle := "@" + p.Author.Handle; p.Author.Handle != "" && authorLine != handle {
		authorLine += "  " + handle
	}
	drawWrappedText(img, 76, 156, 1048, authorLine, 3, colTeal, 1)

	// Post text body.
	body := cardText(singleLine(p.Text), "")
	if body == "" && p.Poll != nil {
		body = fmt.Sprintf("Poll with %d choices · %s votes", len(p.Poll.Choices), formatCompactCount(p.Poll.TotalVotes))
	}
	if body == "" {
		body = "View this post on Dzeroth."
	}
	y := drawWrappedText(img, 76, 218, 1048, body, 4, colWhite, 4)

	if p.Poll != nil && y < 480 {
		pollLine := fmt.Sprintf("POLL  ·  %d CHOICES  ·  %s VOTES", len(p.Poll.Choices), formatCompactCount(p.Poll.TotalVotes))
		drawPill(img, 76, y+18, pollLine, 2, colPillBg, colTeal)
	}

	var stats []string
	if p.LikeCount > 0 {
		stats = append(stats, formatCountOf(p.LikeCount, "like", "likes"))
	}
	if p.ReplyCount > 0 {
		stats = append(stats, formatCountOf(p.ReplyCount, "reply", "replies"))
	}
	if in := cardText(p.CommunityName, ""); in != "" {
		stats = append(stats, "in "+in)
	}
	footer := "Dzeroth"
	if len(stats) > 0 {
		footer = strings.Join(stats, "  ·  ") + "  ·  dzeroth.com"
	}
	drawFooter(img, footer)
	return encodePNG(img)
}

// RenderLeaderboardCard renders a 1200x630 PNG podium card for a regional Top-10 leaderboard.
func RenderLeaderboardCard(lb *LeaderboardPreview) ([]byte, error) {
	badge := strings.ToUpper(scopeLabel(lb.Scope) + " RANKINGS")
	img := newCardCanvas(badge)

	headline := fmt.Sprintf("Top 10 %s in %s", categoryTitle(lb.Category), lb.RegionLabel)
	y := drawWrappedText(img, 76, 156, 1048, headline, 4, colWhite, 2)
	drawWrappedText(img, 76, y+8, 1048, strings.ToUpper(windowLabel(lb.Window)), 2, colTeal, 1)

	// Top 3 rows.
	rowY := y + 54
	if len(lb.Entries) == 0 {
		drawWrappedText(img, 76, rowY+12, 1048, "Be the first creator to claim #1 in "+lb.RegionLabel+".", 3, colMuted, 2)
	} else {
		for i := 0; i < len(lb.Entries) && i < 3; i++ {
			e := lb.Entries[i]
			drawRoundedRect(img, 76, rowY, 1048, 72, 14, colPillBg)
			rankCol := colWhite
			if i == 0 {
				rankCol = colTeal
			}
			drawText(img, 102, rowY+22, fmt.Sprintf("#%d", e.Rank), 3, rankCol)
			name := cardName(e.Creator)
			if e.Creator.Handle != "" && name != "@"+e.Creator.Handle {
				name = truncateRunes(name, 22) + "  @" + e.Creator.Handle
			}
			drawText(img, 190, rowY+24, truncateRunes(name, 36), 3, colWhite)
			pts := formatCompactCount(e.TotalPoints) + " PTS"
			ptsW := textWidth(pts, 3)
			drawText(img, 1096-ptsW, rowY+24, pts, 3, colTeal)
			rowY += 86
		}
	}

	drawFooter(img, "Explore full Top 10 on Dzeroth")
	return encodePNG(img)
}

// RenderCreatorRankCard renders a 1200x630 PNG spotlight card for an individual creator's rank.
func RenderCreatorRankCard(cr *CreatorRankPreview) ([]byte, error) {
	img := newCardCanvas("CREATOR RANK")

	best := cr.BestScopeRank()
	rankText := "RANKED CREATOR"
	if best != nil && best.Rank > 0 {
		rankText = fmt.Sprintf("#%d IN %s", best.Rank, strings.ToUpper(best.RegionLabel))
	}
	drawPill(img, 76, 152, rankText, 3, colTealDim, colTeal)

	name := cardName(cr.Creator)
	y := drawWrappedText(img, 76, 230, 1048, name, 5, colWhite, 1)
	drawWrappedText(img, 76, y+8, 1048, "@"+cr.Creator.Handle+"  ·  "+cr.PrimaryStrength, 3, colMuted, 1)

	// Score pill boxes.
	boxY := y + 72
	pillars := []struct {
		label string
		val   int64
	}{
		{"TOTAL", cr.Breakdown.TotalPoints},
		{"PLANS", cr.Breakdown.PlansPoints},
		{"VIDEOS", cr.Breakdown.VideosPoints},
		{"POSTS", cr.Breakdown.PostsPoints + cr.Breakdown.ArticlesPoints},
	}
	boxW := 244
	gap := 24
	for i, p := range pillars {
		bx := 76 + i*(boxW+gap)
		drawRoundedRect(img, bx, boxY, boxW, 104, 14, colPillBg)
		drawText(img, bx+22, boxY+20, p.label, 2, colSubtle)
		valCol := colWhite
		if i == 0 {
			valCol = colTeal
		}
		drawText(img, bx+22, boxY+52, formatCompactCount(p.val)+" PTS", 3, valCol)
	}

	drawFooter(img, strings.ToUpper(windowLabel(cr.Window))+"  ·  Dzeroth Regional Rankings")
	return encodePNG(img)
}

// RenderArticleCard renders a 1200x630 PNG card for a published long-form article.
func RenderArticleCard(a *ArticlePreview) ([]byte, error) {
	img := newCardCanvas("ARTICLE")
	if a.ReadTimeMin > 0 {
		drawPill(img, 76, 152, fmt.Sprintf("%d MIN READ", a.ReadTimeMin), 2, colTealDim, colTeal)
	}
	y := drawWrappedText(img, 76, 218, 1048, cardText(a.Title, "An article on Dzeroth"), 5, colWhite, 2)
	if ex := cardText(singleLine(a.Excerpt), ""); ex != "" {
		drawWrappedText(img, 76, y+20, 1048, ex, 3, colMuted, 3)
	}
	author := a.Author.DisplayOrHandle()
	if a.Author.Handle != "" {
		author = "@" + a.Author.Handle
	}
	drawFooter(img, "By "+author+"  ·  Read on Dzeroth")
	return encodePNG(img)
}

// RenderProfileCard renders a 1200x630 PNG card for a public user profile.
func RenderProfileCard(p *ProfilePreview) ([]byte, error) {
	img := newCardCanvas("PROFILE")
	name := cardName(p.User)
	y := drawWrappedText(img, 76, 164, 1048, name, 5, colWhite, 1)
	if p.User.Handle != "" && name != "@"+p.User.Handle {
		y = drawWrappedText(img, 76, y+10, 1048, "@"+p.User.Handle, 3, colTeal, 1)
	}
	if bio := cardText(singleLine(p.Bio), ""); bio != "" {
		y = drawWrappedText(img, 76, y+22, 1048, bio, 3, colMuted, 3)
	}
	stats := fmt.Sprintf("%s FOLLOWERS  ·  %s FOLLOWING  ·  %s POSTS",
		formatCompactCount(p.FollowersCount),
		formatCompactCount(p.FollowingCount),
		formatCompactCount(p.PostsCount),
	)
	drawPill(img, 76, max(y+24, 430), stats, 2, colPillBg, colWhite)
	drawFooter(img, "Follow @"+p.User.Handle+"  ·  dzeroth.com")
	return encodePNG(img)
}

// cardBases holds each badge's finished base canvas (background, card, stripe, brand mark, badge), read-only once stored
// (audit P8). Drawing a base is about 1.1 million per-pixel calls; a copy of the stored one is one memmove. Badges come
// from a fixed set of labels; maxCardBases still bounds the map should that change.
var (
	cardBases     sync.Map // badge -> *image.RGBA
	cardBaseCount atomic.Int32
)

const maxCardBases = 64

// newCardCanvas returns a fresh copy of badge's base canvas, pixel for pixel what drawCardBase draws.
func newCardCanvas(badge string) *image.RGBA {
	if v, ok := cardBases.Load(badge); ok {
		return cloneRGBA(v.(*image.RGBA))
	}
	base := drawCardBase(badge)
	if cardBaseCount.Load() < maxCardBases {
		if _, loaded := cardBases.LoadOrStore(badge, base); !loaded {
			cardBaseCount.Add(1)
		}
	}
	return cloneRGBA(base)
}

func cloneRGBA(src *image.RGBA) *image.RGBA {
	return &image.RGBA{Pix: slices.Clone(src.Pix), Stride: src.Stride, Rect: src.Rect}
}

func drawCardBase(badge string) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, ogImageWidth, ogImageHeight))
	draw.Draw(img, img.Bounds(), &image.Uniform{colNavyBg}, image.Point{}, draw.Src)

	// Outer subtle card container.
	drawRoundedRect(img, 32, 32, ogImageWidth-64, ogImageHeight-64, 28, colCardBg)
	drawRectBorder(img, 32, 32, ogImageWidth-64, ogImageHeight-64, colCardBorder)

	// Top signature teal accent stripe.
	draw.Draw(img, image.Rect(76, 32, 260, 38), &image.Uniform{colTeal}, image.Point{}, draw.Src)

	// Brand mark (geometric ring + diagonal slash) + wordmark.
	drawBrandMark(img, 76, 68, 48)
	drawText(img, 140, 82, "DZEROTH", 3, colWhite)

	// Right-aligned content type badge.
	if badge != "" {
		pw := pillWidth(badge, 2)
		drawPill(img, ogImageWidth-76-pw, 72, badge, 2, colPillBg, colTeal)
	}
	return img
}

func drawFooter(img *image.RGBA, text string) {
	draw.Draw(img, image.Rect(76, 526, ogImageWidth-76, 528), &image.Uniform{colCardBorder}, image.Point{}, draw.Src)
	drawText(img, 76, 548, truncateRunes(text, 64), 2, colMuted)
}

func drawBrandMark(img *image.RGBA, x, y, size int) {
	drawRoundedRect(img, x, y, size, size, 12, colNavyBg)
	cx := float64(x) + float64(size)/2
	cy := float64(y) + float64(size)/2
	rOuter := float64(size) * 0.34
	rInner := float64(size) * 0.19
	for py := y; py < y+size; py++ {
		for px := x; px < x+size; px++ {
			dx := float64(px) - cx
			dy := float64(py) - cy
			d := math.Hypot(dx, dy)
			if d <= rOuter && d >= rInner {
				img.SetRGBA(px, py, colWhite)
			}
		}
	}
	// Teal diagonal slash.
	for t := -8; t <= 8; t++ {
		sx := int(cx) + t
		sy := int(cy) - t
		for ox := -2; ox <= 2; ox++ {
			for oy := -2; oy <= 2; oy++ {
				img.SetRGBA(sx+ox, sy+oy, colTeal)
			}
		}
	}
}

func drawRoundedRect(img *image.RGBA, x, y, w, h, r int, col color.RGBA) {
	for py := y; py < y+h; py++ {
		for px := x; px < x+w; px++ {
			inCorner := false
			var cx, cy int
			if px < x+r && py < y+r {
				cx, cy, inCorner = x+r, y+r, true
			} else if px >= x+w-r && py < y+r {
				cx, cy, inCorner = x+w-r-1, y+r, true
			} else if px < x+r && py >= y+h-r {
				cx, cy, inCorner = x+r, y+h-r-1, true
			} else if px >= x+w-r && py >= y+h-r {
				cx, cy, inCorner = x+w-r-1, y+h-r-1, true
			}
			if inCorner {
				dx := px - cx
				dy := py - cy
				if dx*dx+dy*dy > r*r {
					continue
				}
			}
			img.SetRGBA(px, py, col)
		}
	}
}

func drawRectBorder(img *image.RGBA, x, y, w, h int, col color.RGBA) {
	draw.Draw(img, image.Rect(x+28, y, x+w-28, y+2), &image.Uniform{col}, image.Point{}, draw.Src)
	draw.Draw(img, image.Rect(x+28, y+h-2, x+w-28, y+h), &image.Uniform{col}, image.Point{}, draw.Src)
}

func pillWidth(text string, scale int) int {
	return textWidth(text, scale) + 32
}

func drawPill(img *image.RGBA, x, y int, text string, scale int, bg, fg color.RGBA) {
	w := pillWidth(text, scale)
	h := 7*scale + 20
	drawRoundedRect(img, x, y, w, h, h/2, bg)
	drawText(img, x+16, y+10, text, scale, fg)
}

func encodePNG(img image.Image) ([]byte, error) {
	var buf bytes.Buffer
	enc := png.Encoder{CompressionLevel: png.DefaultCompression}
	if err := enc.Encode(&buf, img); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// --- Clean 5x7 ASCII bitmap font renderer ---

// sanitizeASCII is s as the font can write it: an accented letter becomes its plain one, anything else it lacks is left
// out. Text that would lose its words goes through cardText first.
func sanitizeASCII(s string) string {
	var b strings.Builder
	for _, r := range norm.NFKD.String(s) {
		switch {
		case r >= 32 && r <= 126:
			b.WriteRune(r)
		case r == '·' || r == '•':
			b.WriteByte('|')
		case r == '—' || r == '–':
			b.WriteByte('-')
		case r == '…':
			b.WriteString("...")
		case r == '\u2018' || r == '\u2019':
			b.WriteByte('\'')
		case r == '\u201C' || r == '\u201D':
			b.WriteByte('"')
		case r == '\n' || r == '\t':
			b.WriteByte(' ')
		}
	}
	return strings.Join(strings.Fields(b.String()), " ")
}

// cardText is s for a card, or instead of it fallback, when the fonts cannot write most of its letters (Urdu, Chinese,
// emoji alone): the card says what it is rather than showing a gap. The page's own title and description carry the text.
func cardText(s, fallback string) string {
	kept, lost := 0, 0
	for _, r := range norm.NFKD.String(s) {
		if _, ok := indicScript(r); ok || r < 128 && unicode.IsLetter(r) {
			kept++
		} else if unicode.IsLetter(r) {
			lost++
		}
	}
	if lost > kept || kept == 0 && sanitizeASCII(s) == "" {
		return fallback
	}
	return s
}

// cardName is how a card names a person: the handle where the fonts cannot write the display name.
func cardName(a AuthorInfo) string {
	return cardText(a.DisplayOrHandle(), AuthorInfo{Handle: a.Handle}.DisplayOrHandle())
}

func textWidth(s string, scale int) int {
	if needsShaping(s) {
		return shapeLine(s, scale).width
	}
	clean := sanitizeASCII(s)
	if len(clean) == 0 {
		return 0
	}
	return len(clean)*6*scale - scale
}

func drawText(img *image.RGBA, x, y int, s string, scale int, col color.RGBA) {
	if needsShaping(s) {
		shapeLine(s, scale).draw(img, x, y, scale, col)
		return
	}
	clean := sanitizeASCII(s)
	cx := x
	for i := 0; i < len(clean); i++ {
		glyph, ok := font5x7[clean[i]]
		if !ok {
			glyph = font5x7['?']
		}
		for row := 0; row < 7; row++ {
			bits := glyph[row]
			for colIdx := 0; colIdx < 5; colIdx++ {
				if (bits>>(4-colIdx))&1 == 1 {
					rx := cx + colIdx*scale
					ry := y + row*scale
					draw.Draw(img, image.Rect(rx, ry, rx+scale, ry+scale), &image.Uniform{col}, image.Point{}, draw.Src)
				}
			}
		}
		cx += 6 * scale
	}
}

func drawWrappedText(img *image.RGBA, x, y, maxW int, s string, scale int, col color.RGBA, maxLines int) int {
	if needsShaping(s) {
		return drawWrappedShaped(img, x, y, maxW, s, scale, col, maxLines)
	}
	clean := sanitizeASCII(s)
	words := strings.Fields(clean)
	if len(words) == 0 {
		return y
	}
	lineH := 7*scale + scale*4
	var lines []string
	cur := words[0]
	for _, w := range words[1:] {
		cand := cur + " " + w
		if textWidth(cand, scale) <= maxW {
			cur = cand
		} else {
			lines = append(lines, cur)
			cur = w
		}
	}
	lines = append(lines, cur)

	truncated := false
	if len(lines) > maxLines {
		lines = lines[:maxLines]
		truncated = true
	}
	for i, line := range lines {
		if i == len(lines)-1 && (truncated || textWidth(line, scale) > maxW) {
			for len(line) > 3 && textWidth(line+"...", scale) > maxW {
				line = line[:len(line)-1]
			}
			line = strings.TrimRight(line, " ") + "..."
		}
		drawText(img, x, y+i*lineH, line, scale, col)
	}
	return y + len(lines)*lineH
}

// Minimal crisp 5x7 bitmap font covering printable ASCII (32..126).
var font5x7 = map[byte][7]uint8{
	' ':  {0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00},
	'!':  {0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04},
	'"':  {0x0A, 0x0A, 0x0A, 0x00, 0x00, 0x00, 0x00},
	'#':  {0x0A, 0x0A, 0x1F, 0x0A, 0x1F, 0x0A, 0x0A},
	'$':  {0x04, 0x0F, 0x14, 0x0E, 0x05, 0x1E, 0x04},
	'%':  {0x18, 0x19, 0x02, 0x04, 0x08, 0x13, 0x03},
	'&':  {0x0C, 0x12, 0x14, 0x08, 0x15, 0x12, 0x0D},
	'\'': {0x04, 0x04, 0x08, 0x00, 0x00, 0x00, 0x00},
	'(':  {0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02},
	')':  {0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08},
	'*':  {0x00, 0x04, 0x15, 0x0E, 0x15, 0x04, 0x00},
	'+':  {0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00},
	',':  {0x00, 0x00, 0x00, 0x00, 0x04, 0x04, 0x08},
	'-':  {0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00},
	'.':  {0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0x06},
	'/':  {0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10},
	'0':  {0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E},
	'1':  {0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E},
	'2':  {0x0E, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1F},
	'3':  {0x1F, 0x02, 0x04, 0x06, 0x01, 0x11, 0x0E},
	'4':  {0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02},
	'5':  {0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E},
	'6':  {0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E},
	'7':  {0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08},
	'8':  {0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E},
	'9':  {0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C},
	':':  {0x00, 0x06, 0x06, 0x00, 0x06, 0x06, 0x00},
	';':  {0x00, 0x06, 0x06, 0x00, 0x06, 0x04, 0x08},
	'<':  {0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02},
	'=':  {0x00, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x00},
	'>':  {0x08, 0x04, 0x02, 0x01, 0x02, 0x04, 0x08},
	'?':  {0x0E, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04},
	'@':  {0x0E, 0x11, 0x17, 0x15, 0x17, 0x10, 0x0E},
	'A':  {0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11},
	'B':  {0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E},
	'C':  {0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E},
	'D':  {0x1C, 0x12, 0x11, 0x11, 0x11, 0x12, 0x1C},
	'E':  {0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F},
	'F':  {0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10},
	'G':  {0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F},
	'H':  {0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11},
	'I':  {0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E},
	'J':  {0x07, 0x02, 0x02, 0x02, 0x12, 0x12, 0x0C},
	'K':  {0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11},
	'L':  {0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F},
	'M':  {0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11},
	'N':  {0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11},
	'O':  {0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E},
	'P':  {0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10},
	'Q':  {0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D},
	'R':  {0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11},
	'S':  {0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E},
	'T':  {0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04},
	'U':  {0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E},
	'V':  {0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04},
	'W':  {0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11},
	'X':  {0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11},
	'Y':  {0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04},
	'Z':  {0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F},
	'[':  {0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E},
	'\\': {0x10, 0x08, 0x08, 0x04, 0x02, 0x02, 0x01},
	']':  {0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E},
	'^':  {0x04, 0x0A, 0x11, 0x00, 0x00, 0x00, 0x00},
	'_':  {0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F},
	'`':  {0x08, 0x04, 0x02, 0x00, 0x00, 0x00, 0x00},
	'a':  {0x00, 0x00, 0x0E, 0x01, 0x0F, 0x11, 0x0F},
	'b':  {0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x1E},
	'c':  {0x00, 0x00, 0x0E, 0x10, 0x10, 0x11, 0x0E},
	'd':  {0x01, 0x01, 0x0F, 0x11, 0x11, 0x11, 0x0F},
	'e':  {0x00, 0x00, 0x0E, 0x11, 0x1F, 0x10, 0x0E},
	'f':  {0x06, 0x08, 0x1E, 0x08, 0x08, 0x08, 0x08},
	'g':  {0x00, 0x0F, 0x11, 0x11, 0x0F, 0x01, 0x0E},
	'h':  {0x10, 0x10, 0x1E, 0x11, 0x11, 0x11, 0x11},
	'i':  {0x04, 0x00, 0x0C, 0x04, 0x04, 0x04, 0x0E},
	'j':  {0x02, 0x00, 0x06, 0x02, 0x02, 0x12, 0x0C},
	'k':  {0x10, 0x10, 0x12, 0x14, 0x18, 0x14, 0x12},
	'l':  {0x0C, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E},
	'm':  {0x00, 0x00, 0x1A, 0x15, 0x15, 0x11, 0x11},
	'n':  {0x00, 0x00, 0x1E, 0x11, 0x11, 0x11, 0x11},
	'o':  {0x00, 0x00, 0x0E, 0x11, 0x11, 0x11, 0x0E},
	'p':  {0x00, 0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10},
	'q':  {0x00, 0x0F, 0x11, 0x11, 0x0F, 0x01, 0x01},
	'r':  {0x00, 0x00, 0x16, 0x19, 0x10, 0x10, 0x10},
	's':  {0x00, 0x00, 0x0F, 0x10, 0x0E, 0x01, 0x1E},
	't':  {0x08, 0x08, 0x1E, 0x08, 0x08, 0x09, 0x06},
	'u':  {0x00, 0x00, 0x11, 0x11, 0x11, 0x13, 0x0D},
	'v':  {0x00, 0x00, 0x11, 0x11, 0x11, 0x0A, 0x04},
	'w':  {0x00, 0x00, 0x11, 0x11, 0x15, 0x15, 0x0A},
	'x':  {0x00, 0x00, 0x11, 0x0A, 0x04, 0x0A, 0x11},
	'y':  {0x00, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C},
	'z':  {0x00, 0x00, 0x1F, 0x02, 0x04, 0x08, 0x1F},
	'{':  {0x02, 0x04, 0x04, 0x08, 0x04, 0x04, 0x02},
	'|':  {0x04, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04},
	'}':  {0x08, 0x04, 0x04, 0x02, 0x04, 0x04, 0x08},
	'~':  {0x00, 0x08, 0x15, 0x02, 0x00, 0x00, 0x00},
}
