package webpreview

import (
	"bytes"
	"context"
	"errors"
	"image/png"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

type fakeFlags struct{ off bool }

func (f fakeFlags) GloballyOff(string) bool { return f.off }

type fakePlans struct {
	plans map[string]*PlanPreview
}

func (f fakePlans) GetPublicPlan(_ context.Context, id string) (*PlanPreview, error) {
	if p, ok := f.plans[id]; ok {
		return p, nil
	}
	return nil, ErrNotFound
}

type fakePosts struct {
	posts map[string]*PostPreview
}

func (f fakePosts) GetPublicPost(_ context.Context, id string) (*PostPreview, error) {
	if p, ok := f.posts[id]; ok {
		return p, nil
	}
	return nil, ErrNotFound
}

type fakeRankings struct {
	boards   map[string]*LeaderboardPreview
	creators map[string]*CreatorRankPreview
}

func (f fakeRankings) GetPublicLeaderboard(_ context.Context, scope, geo, win, cat string) (*LeaderboardPreview, error) {
	key := scope + "|" + geo + "|" + win + "|" + cat
	if lb, ok := f.boards[key]; ok {
		return lb, nil
	}
	return nil, ErrNotFound
}

func (f fakeRankings) GetPublicCreatorRank(_ context.Context, handle, win string) (*CreatorRankPreview, error) {
	key := strings.ToLower(handle) + "|" + win
	if cr, ok := f.creators[key]; ok {
		return cr, nil
	}
	return nil, ErrNotFound
}

const (
	testPlanID  = "0000000000000000101"
	testPostID  = "0000000000000000202"
	testVideoID = "0000000000000000303"
	testSensID  = "0000000000000000404"
)

func newTestHandler(flagsOff bool) *Handler {
	start := time.Date(2026, 12, 12, 10, 30, 0, 0, time.UTC) // 4:00 PM IST
	views := int64(2400)
	return NewHandler(Deps{
		Origin: "https://dzeroth.com",
		Flags:  fakeFlags{off: flagsOff},
		Plans: fakePlans{plans: map[string]*PlanPreview{
			testPlanID: {
				BeaconID:      testPlanID,
				Title:         "Evening Espresso & Sketch",
				Details:       "Bring a sketchbook and grab a pour-over.",
				Activity:      "coffee",
				Venue:         "Roastery Coffee House",
				AreaLabel:     "Banjara Hills, Hyderabad",
				StartAt:       start,
				EndAt:         start.Add(45 * time.Minute),
				DurationMin:   45,
				OpenSpots:     4,
				AcceptedCount: 2,
				Cost:          "everyone_pays_own",
				ChatPref:      "open_to_chat",
				Status:        "open",
				Organiser:     AuthorInfo{Handle: "maya", DisplayName: "Maya Rao", Verified: true},
			},
		}},
		Posts: fakePosts{posts: map[string]*PostPreview{
			testPostID: {
				PostID:      testPostID,
				Author:      AuthorInfo{Handle: "arjun", DisplayName: "Arjun Verma"},
				Text:        "Just hosted our Sunday run in Hyderabad — 8 strangers turned into friends!",
				CreatedAt:   start,
				LikeCount:   42,
				ReplyCount:  7,
				RepostCount: 5,
				ViewCount:   &views,
			},
			testVideoID: {
				PostID:    testVideoID,
				Author:    AuthorInfo{Handle: "kiran", DisplayName: "Kiran Das"},
				Text:      "Golden hour timelapse over Hussain Sagar",
				CreatedAt: start,
				LikeCount: 120,
				Media: []MediaPreview{{
					URL:         "https://storage.googleapis.com/dzeroth-media/clip.mp4",
					ThumbURL:    "https://storage.googleapis.com/dzeroth-media/clip-poster.jpg",
					Width:       1280,
					Height:      720,
					ContentType: "video/mp4",
				}},
			},
			testSensID: {
				PostID:    testSensID,
				Author:    AuthorInfo{Handle: "kiran", DisplayName: "Kiran Das"},
				Text:      "Sensitive clip",
				CreatedAt: start,
				Media: []MediaPreview{{
					URL:         "https://storage.googleapis.com/dzeroth-media/sens.mp4",
					ThumbURL:    "https://storage.googleapis.com/dzeroth-media/sens-poster.jpg",
					ContentType: "video/mp4",
					Sensitive:   true,
				}},
			},
		}},
		Rankings: fakeRankings{
			boards: map[string]*LeaderboardPreview{
				"city|in.hyd|week|all": {
					Scope:       "city",
					GeoCode:     "in.hyd",
					RegionLabel: "Hyderabad",
					Window:      "week",
					Category:    "all",
					UpdatedAt:   start,
					Entries: []LeaderboardEntryPreview{
						{
							Rank:            1,
							PreviousRank:    2,
							Creator:         AuthorInfo{Handle: "maya", DisplayName: "Maya Rao", Verified: true},
							PrimaryStrength: "Plan Host",
							TotalPoints:     1420,
							ActivePlan:      &ActivePlanTeaser{BeaconID: testPlanID, Title: "Evening Espresso & Sketch", Venue: "Roastery Coffee House", StartAt: start},
						},
						{
							Rank:            2,
							PreviousRank:    1,
							Creator:         AuthorInfo{Handle: "arjun", DisplayName: "Arjun Verma"},
							PrimaryStrength: "Video Creator",
							TotalPoints:     1180,
						},
					},
				},
			},
			creators: map[string]*CreatorRankPreview{
				"maya|week": {
					Creator:         AuthorInfo{Handle: "maya", DisplayName: "Maya Rao", Verified: true},
					Window:          "week",
					PrimaryStrength: "Plan Host",
					Breakdown:       ScoreBreakdown{PlansPoints: 900, VideosPoints: 300, ArticlesPoints: 120, PostsPoints: 100, TotalPoints: 1420},
					CityRank:        &ScopeRankPreview{Scope: "city", GeoCode: "in.hyd", RegionLabel: "Hyderabad", Rank: 1, TotalPoints: 1420},
					StateRank:       &ScopeRankPreview{Scope: "state", GeoCode: "IN-TG", RegionLabel: "Telangana", Rank: 3, TotalPoints: 1420},
					CountryRank:     &ScopeRankPreview{Scope: "country", GeoCode: "IN", RegionLabel: "India", Rank: 12, TotalPoints: 1420},
				},
			},
		},
	})
}

func TestServePlan_RichOGAndHTML(t *testing.T) {
	h := newTestHandler(false)
	req := httptest.NewRequest(http.MethodGet, "/plans/"+testPlanID, nil)
	req.Header.Set("User-Agent", "WhatsApp/2.23.20.0")
	rec := httptest.NewRecorder()
	h.ServePlan(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		`property="og:title" content="☕ Coffee: Evening Espresso &amp; Sketch · Dzeroth Plan"`,
		`property="og:image" content="https://dzeroth.com/og/plan/` + testPlanID + `.png"`,
		`2 of 4 spots left`,
		`Hosted by @maya`,
		`Roastery Coffee House`,
		`Open the app`,
	} {
		if !strings.Contains(body, want) {
			t.Errorf("plan preview HTML missing %q", want)
		}
	}
}

func TestServePost_VideoAndSensitiveSafety(t *testing.T) {
	h := newTestHandler(false)

	// Regular public video post: exposes poster + og:video + native video element.
	rec := httptest.NewRecorder()
	h.ServePost(rec, httptest.NewRequest(http.MethodGet, "/post/"+testVideoID, nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("video status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		`property="og:type" content="video.other"`,
		`property="og:image" content="https://dzeroth.com/og/media/` + testVideoID + `/0-thumb"`,
		`property="og:video" content="https://dzeroth.com/og/media/` + testVideoID + `/0-video"`,
		`<video controls playsinline`,
	} {
		if !strings.Contains(body, want) {
			t.Errorf("video preview HTML missing %q", want)
		}
	}

	// Sensitive video post: NEVER exposes raw poster or og:video to WhatsApp/Telegram; wraps player in <details>.
	recSens := httptest.NewRecorder()
	h.ServePost(recSens, httptest.NewRequest(http.MethodGet, "/post/"+testSensID, nil))
	if recSens.Code != http.StatusOK {
		t.Fatalf("sensitive video status = %d, want 200", recSens.Code)
	}
	sensBody := recSens.Body.String()
	if strings.Contains(sensBody, `property="og:video"`) {
		t.Error("sensitive video leaked og:video meta tag")
	}
	if !strings.Contains(sensBody, `property="og:image" content="https://dzeroth.com/og/default.png"`) {
		t.Error("sensitive video did not fall back to safe default OG image")
	}
	if !strings.Contains(sensBody, `Sensitive video · Tap to reveal player`) {
		t.Error("sensitive video missing content warning wrapper")
	}
}

func TestServeRankings_BoardAndCreator(t *testing.T) {
	h := newTestHandler(false)

	// Regional Top-10 leaderboard.
	rec := httptest.NewRecorder()
	h.ServeRankings(rec, httptest.NewRequest(http.MethodGet, "/rankings/city/in.hyd/week/all", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("rankings status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		`Top 10 Creators in Hyderabad (This Week)`,
		`#1 @maya (1.4K pts)`,
		`/rankings/creator/maya/week`,
		`/og/rankings/city/in.hyd/week/all.png`,
	} {
		if !strings.Contains(body, want) {
			t.Errorf("rankings preview missing %q", want)
		}
	}

	// A link shared when the tier was called "district" goes to the city link, with no lookup.
	recOld := httptest.NewRecorder()
	h.ServeRankings(recOld, httptest.NewRequest(http.MethodGet, "/rankings/district/in.hyd/week/all", nil))
	if loc := recOld.Header().Get("Location"); recOld.Code != http.StatusMovedPermanently || loc != "/rankings/city/in.hyd/week/all" {
		t.Fatalf("old district link = %d %q", recOld.Code, loc)
	}

	// Individual creator rank addressed strictly by @handle.
	recCr := httptest.NewRecorder()
	h.ServeRankings(recCr, httptest.NewRequest(http.MethodGet, "/rankings/creator/maya/week", nil))
	if recCr.Code != http.StatusOK {
		t.Fatalf("creator rank status = %d, want 200", recCr.Code)
	}
	crBody := recCr.Body.String()
	for _, want := range []string{
		`#1 in Hyderabad — Maya Rao (@maya)`,
		`Plan Host`,
		`/og/creator/maya/week.png`,
		`/rankings/city/in.hyd/week/all`,
	} {
		if !strings.Contains(crBody, want) {
			t.Errorf("creator rank preview missing %q", want)
		}
	}
}

func TestServeOGImages_Valid1200x630PNG(t *testing.T) {
	h := newTestHandler(false)
	paths := []string{
		"/og/default.png",
		"/og/plan/" + testPlanID + ".png",
		"/og/post/" + testPostID + ".png",
		"/og/rankings/city/in.hyd/week/all.png",
		"/og/creator/maya/week.png",
	}
	for _, p := range paths {
		rec := httptest.NewRecorder()
		h.ServeOGImage(rec, httptest.NewRequest(http.MethodGet, p, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("%s: status = %d, want 200", p, rec.Code)
		}
		if ct := rec.Header().Get("Content-Type"); ct != "image/png" {
			t.Fatalf("%s: content-type = %q, want image/png", p, ct)
		}
		img, err := png.Decode(bytes.NewReader(rec.Body.Bytes()))
		if err != nil {
			t.Fatalf("%s: invalid PNG: %v", p, err)
		}
		if b := img.Bounds(); b.Dx() != 1200 || b.Dy() != 630 {
			t.Fatalf("%s: size = %dx%d, want 1200x630", p, b.Dx(), b.Dy())
		}
	}
}

func TestFailClosed_FlagOffAndInvalidIDs(t *testing.T) {
	hOff := newTestHandler(true)
	rec := httptest.NewRecorder()
	hOff.ServePlan(rec, httptest.NewRequest(http.MethodGet, "/plans/"+testPlanID, nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("flag off status = %d, want 404", rec.Code)
	}

	hOn := newTestHandler(false)
	for _, bad := range []string{"/plans/not-a-snowflake", "/plans/new", "/plans/mine"} {
		r := httptest.NewRecorder()
		hOn.ServePlan(r, httptest.NewRequest(http.MethodGet, bad, nil))
		if r.Code != http.StatusNotFound {
			t.Errorf("%s: status = %d, want 404", bad, r.Code)
		}
	}
}

type brokenPlans struct{}

func (brokenPlans) GetPublicPlan(context.Context, string) (*PlanPreview, error) {
	return nil, errors.New("firestore: unavailable")
}

type brokenRankings struct{}

func (brokenRankings) GetPublicLeaderboard(context.Context, string, string, string, string) (*LeaderboardPreview, error) {
	return nil, errors.New("firestore: unavailable")
}

func (brokenRankings) GetPublicCreatorRank(context.Context, string, string) (*CreatorRankPreview, error) {
	return nil, errors.New("firestore: unavailable")
}

// A failed read is not a missing page: a 404 with noindex would drop a live page from search results and tell a visitor their
// link is dead. It answers 503 with Retry-After, uncached.
func TestReadFailureIsTemporary(t *testing.T) {
	h := NewHandler(Deps{Origin: "https://dzeroth.com", Flags: fakeFlags{}, Plans: brokenPlans{}, Rankings: brokenRankings{}, Log: slog.New(slog.DiscardHandler)})
	for path, serve := range map[string]http.HandlerFunc{
		"/plans/" + testPlanID:               h.ServePlan,
		"/rankings/creator/asha/week":        h.ServeRankings,
		"/rankings/city/in.hyd/week/overall": h.ServeRankings,
	} {
		rec := httptest.NewRecorder()
		serve(rec, httptest.NewRequest(http.MethodGet, path, nil))
		body := rec.Body.String()
		if rec.Code != http.StatusServiceUnavailable || rec.Header().Get("Retry-After") == "" || rec.Header().Get("Cache-Control") != "no-store" {
			t.Errorf("%s: %d %v, want 503 with Retry-After and no-store", path, rec.Code, rec.Header())
		}
		if strings.Contains(body, "noindex") || strings.Contains(body, "This link isn't public") || !strings.Contains(body, "didn't load") {
			t.Errorf("%s: the page must say it didn't load, not that the link is gone", path)
		}
	}
}
