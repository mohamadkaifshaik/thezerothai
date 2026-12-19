package webpreview

import (
	"bytes"
	"context"
	"image/png"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

type stubArticleReader struct {
	article *ArticlePreview
	err     error
}

func (s stubArticleReader) GetPublicArticle(_ context.Context, _ string) (*ArticlePreview, error) {
	return s.article, s.err
}

type stubProfileReader struct {
	profile *ProfilePreview
	err     error
}

func (s stubProfileReader) GetPublicProfile(_ context.Context, _ string) (*ProfilePreview, error) {
	return s.profile, s.err
}

type stubFlagChecker struct{ off bool }

func (s stubFlagChecker) GloballyOff(string) bool { return s.off }

func TestServeArticle_PublicAndFailClosed(t *testing.T) {
	art := &ArticlePreview{
		ArticleID:   "art_1234567890abcdef",
		PostID:      "1234567890123456789",
		Title:       "Building Calm Social Networks",
		Excerpt:     "Why text-first communities outlast engagement traps.",
		PublishedAt: time.Date(2026, 12, 18, 10, 0, 0, 0, time.UTC),
		ReadTimeMin: 4,
		Author: AuthorInfo{
			Handle:      "aanya",
			DisplayName: "Aanya Rao",
			Verified:    true,
		},
	}

	h := NewHandler(Deps{
		Origin:   "https://dzeroth.com",
		Articles: stubArticleReader{article: art},
		Flags:    stubFlagChecker{off: false},
	})

	req := httptest.NewRequest(http.MethodGet, "/articles/art_1234567890abcdef", nil)
	rec := httptest.NewRecorder()
	h.ServeArticle(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		"Building Calm Social Networks",
		"Why text-first communities outlast engagement traps.",
		`property="og:type" content="article"`,
		`https://dzeroth.com/og/article/art_1234567890abcdef.png`,
		"4 min read",
		"@aanya",
	} {
		if !strings.Contains(body, want) {
			t.Errorf("article HTML missing %q", want)
		}
	}

	// Dynamic OG PNG card
	ogReq := httptest.NewRequest(http.MethodGet, "/og/article/art_1234567890abcdef.png", nil)
	ogRec := httptest.NewRecorder()
	h.ServeOGImage(ogRec, ogReq)
	if ogRec.Code != http.StatusOK {
		t.Fatalf("og status = %d, want 200", ogRec.Code)
	}
	img, err := png.Decode(bytes.NewReader(ogRec.Body.Bytes()))
	if err != nil {
		t.Fatalf("decode og png: %v", err)
	}
	if img.Bounds().Dx() != ogImageWidth || img.Bounds().Dy() != ogImageHeight {
		t.Fatalf("og dims = %dx%d, want %dx%d", img.Bounds().Dx(), img.Bounds().Dy(), ogImageWidth, ogImageHeight)
	}

	// Invalid ID fails closed with 404
	badReq := httptest.NewRequest(http.MethodGet, "/articles/short", nil)
	badRec := httptest.NewRecorder()
	h.ServeArticle(badRec, badReq)
	if badRec.Code != http.StatusNotFound {
		t.Fatalf("invalid id status = %d, want 404", badRec.Code)
	}

	// Flag off fails closed with 404
	offH := NewHandler(Deps{
		Origin:   "https://dzeroth.com",
		Articles: stubArticleReader{article: art},
		Flags:    stubFlagChecker{off: true},
	})
	offRec := httptest.NewRecorder()
	offH.ServeArticle(offRec, req)
	if offRec.Code != http.StatusNotFound {
		t.Fatalf("flag off status = %d, want 404", offRec.Code)
	}
}

func TestServeProfile_PublicAndFailClosed(t *testing.T) {
	prof := &ProfilePreview{
		User: AuthorInfo{
			Handle:               "rohan_dev",
			DisplayName:          "Rohan Verma",
			SubscriptionVerified: true,
		},
		Bio:            "Distributed systems and coffee walks.",
		Location:       "Bengaluru",
		FollowersCount: 1240,
		FollowingCount: 180,
		PostsCount:     42,
		JoinedAt:       time.Date(2026, 1, 15, 0, 0, 0, 0, time.UTC),
	}

	h := NewHandler(Deps{
		Origin:   "https://dzeroth.com",
		Profiles: stubProfileReader{profile: prof},
		Flags:    stubFlagChecker{off: false},
	})

	req := httptest.NewRequest(http.MethodGet, "/profile/rohan_dev", nil)
	rec := httptest.NewRecorder()
	h.ServeProfile(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		"Rohan Verma",
		"@rohan_dev",
		"Distributed systems and coffee walks.",
		"Bengaluru",
		`property="og:type" content="profile"`,
		`https://dzeroth.com/og/profile/rohan_dev.png`,
		"Follow @rohan_dev on Dzeroth",
		"Chronological tabs",
		"E2EE DMs",
	} {
		if !strings.Contains(body, want) {
			t.Errorf("profile HTML missing %q", want)
		}
	}

	// Dynamic OG PNG card
	ogReq := httptest.NewRequest(http.MethodGet, "/og/profile/rohan_dev.png", nil)
	ogRec := httptest.NewRecorder()
	h.ServeOGImage(ogRec, ogReq)
	if ogRec.Code != http.StatusOK {
		t.Fatalf("og status = %d, want 200", ogRec.Code)
	}
	img, err := png.Decode(bytes.NewReader(ogRec.Body.Bytes()))
	if err != nil {
		t.Fatalf("decode og png: %v", err)
	}
	if img.Bounds().Dx() != ogImageWidth || img.Bounds().Dy() != ogImageHeight {
		t.Fatalf("og dims = %dx%d, want %dx%d", img.Bounds().Dx(), img.Bounds().Dy(), ogImageWidth, ogImageHeight)
	}

	// Invalid handle (nested path or illegal chars) fails closed with 404
	for _, badPath := range []string{"/profile/a/followers", "/profile/bad-handle!"} {
		badReq := httptest.NewRequest(http.MethodGet, badPath, nil)
		badRec := httptest.NewRecorder()
		h.ServeProfile(badRec, badReq)
		if badRec.Code != http.StatusNotFound {
			t.Fatalf("%s status = %d, want 404", badPath, badRec.Code)
		}
	}
}
