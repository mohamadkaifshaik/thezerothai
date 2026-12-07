package search

import (
	"slices"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

var rankNow = time.Date(2026, 12, 7, 12, 0, 0, 0, time.UTC)

func rankPost(id, author string, ageH float64, likes, reposts, replies, views int64, tags ...string) *posts.Post {
	return &posts.Post{
		ID: id, AuthorID: author, Hashtags: tags,
		LikeCount: likes, RepostCount: reposts, ReplyCount: replies, ViewCount: views,
		CreatedAt: rankNow.Add(-time.Duration(ageH * float64(time.Hour))),
	}
}

func TestViralScoreOrdersByDecayedEngagement(t *testing.T) {
	tests := []struct {
		name         string
		better, less *posts.Post
	}{
		{"fresher beats older at equal likes", rankPost("a", "u", 2, 100, 0, 0, 0), rankPost("b", "u", 48, 100, 0, 0, 0)},
		{"reposts count double", rankPost("a", "u", 5, 0, 10, 0, 0), rankPost("b", "u", 5, 15, 0, 0, 0)},
		{"replies count once", rankPost("a", "u", 5, 0, 0, 12, 0), rankPost("b", "u", 5, 11, 0, 0, 0)},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if g, l := viralScore(tt.better, rankNow), viralScore(tt.less, rankNow); !(g > l) {
				t.Fatalf("want %v > %v", g, l)
			}
		})
	}
	// exact formula: (likes + 2*reposts + replies) / (ageHours+2)^1.5, age 2 h -> 4^1.5 = 8
	if got := viralScore(rankPost("a", "u", 2, 4, 2, 4, 0), rankNow); got != 1.5 {
		t.Fatalf("got %v want 1.5", got)
	}
	if got := viralScore(rankPost("a", "u", -3, 8, 0, 0, 0), rankNow); got <= 0 {
		t.Fatalf("future-dated post must clamp age to 0, got %v", got)
	}
}

// A tie in score is broken by post id, never by viewCount (hidden from viewers below the public threshold).
func TestRankCmpTieBreakByIDNotViews(t *testing.T) {
	ps := []*posts.Post{
		rankPost("c", "u", 3, 10, 0, 0, 5),
		rankPost("b", "u", 3, 10, 0, 0, 9),
		rankPost("a", "u", 3, 10, 0, 0, 1),
		rankPost("z", "u", 1, 10, 0, 0, 0),
	}
	cands := make([]exploreCand, len(ps))
	for i, p := range ps {
		cands[i] = exploreCand{Post: p, Score: viralScore(p, rankNow)}
	}
	slices.SortFunc(cands, rankCmp)
	got := ""
	for _, c := range cands {
		got += c.Post.ID
	}
	if got != "zabc" {
		t.Fatalf("order %q want zabc", got)
	}
}

func TestAffinityNoSignalsIsEmpty(t *testing.T) {
	a := buildAffinity(nil, nil, nil)
	if !a.empty() {
		t.Fatal("want empty")
	}
	if got := a.score(rankPost("p", "u", 1, 1, 0, 0, 0, "go"), rankNow); got != 0 {
		t.Fatalf("score %v want 0", got)
	}
	if len(a.topAuthors(5)) != 0 {
		t.Fatal("no authors expected")
	}
	// a hide alone leaves nothing positive
	if h := buildAffinity(nil, nil, []HiddenPost{{PostID: "x", AuthorID: "u"}}); !h.empty() {
		t.Fatal("hide-only must be empty")
	}
}

func TestAffinityScoresAuthorAndTags(t *testing.T) {
	liked := []*posts.Post{rankPost("l1", "alice", 1, 0, 0, 0, 0, "go", "rust")}
	booked := []*posts.Post{rankPost("b1", "alice", 1, 0, 0, 0, 0, "go"), rankPost("b2", "bob", 1, 0, 0, 0, 0, "Go ")}
	a := buildAffinity(liked, booked, nil)
	if a.empty() {
		t.Fatal("not empty")
	}
	// authors: alice 2, bob 1; tags: go 3, rust 1
	if got := a.topAuthors(1); len(got) != 1 || got[0] != "alice" {
		t.Fatalf("topAuthors %v", got)
	}
	p := rankPost("c", "alice", 0, 0, 0, 0, 0, "go", "rust", "other")
	want := 2 + 3 + 1 + 1.0/2
	if got := a.score(p, rankNow); got != want {
		t.Fatalf("score %v want %v", got, want)
	}
	// author match only
	q := rankPost("d", "bob", 0, 0, 0, 0, 0)
	if got := a.score(q, rankNow); got != 1+0.5 {
		t.Fatalf("score %v", got)
	}
	// tag match only
	r := rankPost("e", "zed", 0, 0, 0, 0, 0, "rust")
	if got := a.score(r, rankNow); got != 1+0.5 {
		t.Fatalf("score %v", got)
	}
	// older post scores lower
	o := rankPost("f", "bob", 10, 0, 0, 0, 0)
	if !(a.score(o, rankNow) < a.score(q, rankNow)) {
		t.Fatal("recency term must decay")
	}
}

func TestAffinityHidePenalisesAuthor(t *testing.T) {
	liked := []*posts.Post{rankPost("l1", "alice", 1, 0, 0, 0, 0)}
	a := buildAffinity(liked, nil, []HiddenPost{{PostID: "h", AuthorID: "alice"}})
	if got := a.topAuthors(5); len(got) != 0 {
		t.Fatalf("topAuthors %v", got)
	}
	if got := a.score(rankPost("p", "alice", 0, 0, 0, 0, 0), rankNow); got != 0 {
		t.Fatalf("score %v want 0", got)
	}
	// floor at -4: ten hides leave the author at -4, not -20
	var hs []HiddenPost
	for i := 0; i < 10; i++ {
		hs = append(hs, HiddenPost{PostID: "h", AuthorID: "bob"})
	}
	if w := buildAffinity(nil, nil, hs).authors["bob"]; w != -4 {
		t.Fatalf("weight %v want -4", w)
	}
}

func TestAffinityIgnoresNonMatchingPost(t *testing.T) {
	a := buildAffinity([]*posts.Post{rankPost("l", "alice", 1, 0, 0, 0, 0, "go")}, nil, nil)
	if got := a.score(rankPost("p", "zed", 0, 0, 0, 0, 0, "java"), rankNow); got != 0 {
		t.Fatalf("score %v want 0", got)
	}
}

func TestAffinityTopAuthorsTiesByID(t *testing.T) {
	a := buildAffinity([]*posts.Post{rankPost("1", "b", 1, 0, 0, 0, 0), rankPost("2", "a", 1, 0, 0, 0, 0), rankPost("3", "c", 1, 0, 0, 0, 0)}, nil, nil)
	got := a.topAuthors(2)
	if len(got) != 2 || got[0] != "a" || got[1] != "b" {
		t.Fatalf("got %v", got)
	}
}
