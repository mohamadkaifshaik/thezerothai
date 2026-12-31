package text

import (
	"strings"
	"testing"
	"time"
)

// A link followed by nothing but closing brackets loses them all. Counting the whole link again for each one took a
// server 0.14 s on a 15,000 character post, and minutes at this size.
func TestURLSpans_ManyClosingBracketsAreLinear(t *testing.T) {
	const n = 400_000
	at := time.Now()
	spans := urlSpans([]rune("https://x.example/" + strings.Repeat(")", n)))
	if took := time.Since(at); took > 5*time.Second {
		t.Errorf("took %v", took)
	}
	if len(spans) != 1 || spans[0].end != len("https://x.example/") {
		t.Fatalf("spans = %v, want the link without its brackets", spans)
	}
}

func TestURLSpans_KeepsPairedBrackets(t *testing.T) {
	for in, want := range map[string]string{
		"https://x.example/a_(b)":       "https://x.example/a_(b)",
		"https://x.example/a_(b))":      "https://x.example/a_(b)",
		"https://x.example/a_(b).)":     "https://x.example/a_(b)",
		"https://x.example/[a]{b}(c)])": "https://x.example/[a]{b}(c)",
		"https://x.example/(":           "https://x.example/(",
		"https://x.example/)]}":         "https://x.example/",
	} {
		rs := []rune(in)
		spans := urlSpans(rs)
		if len(spans) != 1 || string(rs[spans[0].start:spans[0].end]) != want {
			t.Errorf("%s: spans = %v, want %s", in, spans, want)
		}
	}
}
