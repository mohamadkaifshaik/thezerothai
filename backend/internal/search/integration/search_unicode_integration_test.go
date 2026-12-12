//go:build integration

package integration

import (
	"context"
	"errors"
	"slices"
	"testing"

	"cloud.google.com/go/firestore"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts/text"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// seedText writes post n with the given text and the hashtags the real post parser extracts from it, so the stored
// tags are exactly what CreatePost would store.
func seedText(t *testing.T, client *firestore.Client, n int, raw string) []string {
	t.Helper()
	parsed, err := text.Parse(raw)
	if err != nil {
		t.Fatalf("parse %q: %v", raw, err)
	}
	if len(parsed.Hashtags) == 0 {
		t.Fatalf("post %q has no hashtag", raw)
	}
	seed(t, client, n, "a", parsed.Hashtags[0], 0, 0)
	update(t, client, n, map[string]any{"text": parsed.Text, "hashtags": parsed.Hashtags})
	return parsed.Hashtags
}

// TestSearchPosts_UnicodeTags: a post written with a tag in one script, case or normal form is found by the spellings a
// person types for it, as the app sends them (NFC, lower case, one sigil) and as typed.
func TestSearchPosts_UnicodeTags(t *testing.T) {
	client := newClient(t)
	seedBlocked(t, client, "u", "nobody")

	cases := []struct {
		name    string
		n       int
		post    string
		queries []string
	}{
		{"Turkish dotted capital I", 1, "Visiting #İstanbul today", []string{"#İstanbul", "#istanbul", "#İSTANBUL", "İstanbul"}},
		{"Turkish dotless i", 2, "Ders #ılık", []string{"#ılık", "ılık"}},
		{"Greek capitals", 3, "Στον #ΔΡΟΜΟΣ", []string{"#ΔΡΟΜΟΣ", "#δρομοσ"}},
		{"Greek final sigma", 4, "Στον #δρομος", []string{"#δρομος", "δρομος"}},
		{"decomposed e-acute", 5, "Coffee #café", []string{"#café", "#café", "#CAFÉ"}},
		{"Persian with ZWNJ", 6, "متن #می‌خواهم", []string{"#می‌خواهم"}},
		{"Arabic", 7, "نص #مرحبا", []string{"#مرحبا", "مرحبا"}},
		{"Hebrew", 8, "טקסט #שלום", []string{"#שלום"}},
		{"Devanagari", 9, "देश #भारत", []string{"#भारत"}},
		{"fullwidth letters", 10, "Wide #ＧＯ", []string{"#ＧＯ", "#ｇｏ"}},
		{"combining mark with no precomposed form", 11, "Mark #a̲b", []string{"#a̲b", "#A̲B"}},
		{"emoji after the tag", 12, "Party #fiesta🎉", []string{"#fiesta", "fiesta"}},
	}
	for _, c := range cases {
		seedText(t, client, c.n, c.post)
	}

	svc := newInstance(t, client)
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			for _, q := range c.queries {
				resp := run(t, svc, "u", q, searchv1.SearchTab_SEARCH_TAB_LATEST, 0, "")
				if resp.GetUnsupportedQuery() || !slices.Contains(ids(resp), pid(c.n)) {
					t.Errorf("query %q: unsupported %v, posts %v; want post %s", q, resp.GetUnsupportedQuery(), ids(resp), pid(c.n))
				}
			}
		})
	}

	// The stored tag for İstanbul is "istanbul": a query folded with the special-case İ -> i + U+0307 (what a browser's
	// toLowerCase gives) is a different tag and finds nothing. The app must fold like the server (audit F5).
	t.Run("a special-case fold of İ is a different tag", func(t *testing.T) {
		resp := run(t, svc, "u", "#i̇stanbul", searchv1.SearchTab_SEARCH_TAB_LATEST, 0, "")
		if slices.Contains(ids(resp), pid(1)) {
			t.Errorf("#i\\u0307stanbul found %v; the stored tag is istanbul", ids(resp))
		}
	})
}

// TestSearchPosts_HostileQueries: input shaped like an injection is never a read. Control and bidi characters are a
// VALIDATION error, punctuation is an unsupported query with no rows; neither asks for the viewer state.
func TestSearchPosts_HostileQueries(t *testing.T) {
	client := newClient(t)
	seedBlocked(t, client, "u", "nobody")
	seedText(t, client, 1, "Plain #ab post")
	svc := newInstance(t, client)
	latest := searchv1.SearchTab_SEARCH_TAB_LATEST

	for _, q := range []string{"#a'b", `#a"b`, "#a;drop", "#../etc", "#a/b", `#a\b`, `{"$gt":""}`, "#a*", "#a%",
		"a' OR '1'='1", "@a'b", "#ab b", "＃ab", "#🎉"} {
		resp := run(t, svc, "u", q, latest, 0, "")
		if !resp.GetUnsupportedQuery() || len(resp.GetPosts()) != 0 || resp.GetNextPageToken() != "" {
			t.Errorf("query %q: unsupported %v, %d posts, token %q; want an empty unsupported answer", q,
				resp.GetUnsupportedQuery(), len(resp.GetPosts()), resp.GetNextPageToken())
		}
	}
	for _, q := range []string{"#a\x00b", "#a‮b", "#ab⁦", "#a\tb", "\xff\xfe"} {
		_, err := svc.Posts(context.Background(), "u", q, latest, 0, "")
		var ae *apierr.Error
		if !errors.As(err, &ae) {
			t.Errorf("query %q: err %v, want a VALIDATION error", q, err)
		}
	}
	wantViewerCalls(t, svc, "hostile queries", 0)

	// A tag that only looks like a Firestore reserved name is still just a tag: an empty page, not an error.
	resp := run(t, svc, "u", "#__name__", latest, 0, "")
	if resp.GetUnsupportedQuery() || len(resp.GetPosts()) != 0 {
		t.Errorf("#__name__: unsupported %v, %d posts; want a searched, empty tag", resp.GetUnsupportedQuery(), len(resp.GetPosts()))
	}
}
