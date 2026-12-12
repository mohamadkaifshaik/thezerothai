package webpreview

import (
	"bytes"
	"context"
	"image/png"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

const (
	testCommunityID         = "0000000000000000505"
	testArchivedCommunityID = "0000000000000000606"
)

type fakeCommunities struct {
	communities map[string]*CommunityPreview
}

func (f fakeCommunities) GetPublicCommunity(_ context.Context, id string) (*CommunityPreview, error) {
	if c, ok := f.communities[id]; ok {
		return c, nil
	}
	return nil, ErrNotFound
}

func newCommunityHandler(flagsOff bool) *Handler {
	return NewHandler(Deps{
		Origin: "https://dzeroth.com",
		Flags:  fakeFlags{off: flagsOff},
		Communities: fakeCommunities{communities: map[string]*CommunityPreview{
			testCommunityID: {
				CommunityID: testCommunityID,
				Name:        "Hyderabad Runners & Riders",
				Description: "Weekend long runs <b>and</b> rides.",
				MemberCount: 1240,
			},
			testArchivedCommunityID: {
				CommunityID: testArchivedCommunityID,
				Name:        "Old Club",
				MemberCount: 1,
				Archived:    true,
			},
		}},
	})
}

func TestServeCommunity_RichOGAndHTML(t *testing.T) {
	h := newCommunityHandler(false)
	rec := httptest.NewRecorder()
	h.ServeCommunity(rec, httptest.NewRequest(http.MethodGet, "/communities/"+testCommunityID, nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{
		`property="og:title" content="Hyderabad Runners &amp; Riders · Dzeroth Community"`,
		`property="og:image" content="https://dzeroth.com/og/community/` + testCommunityID + `.png"`,
		`<link rel="canonical" href="https://dzeroth.com/communities/` + testCommunityID + `">`,
		`/welcome?next=%2Fcommunities%2F` + testCommunityID,
		`1.2K members`,
		`Weekend long runs &lt;b&gt;and&lt;/b&gt; rides.`,
		`Open in Dzeroth`,
	} {
		if !strings.Contains(body, want) {
			t.Errorf("community preview HTML missing %q", want)
		}
	}
	if strings.Contains(body, "<b>and</b>") {
		t.Error("description was not escaped")
	}
}

func TestServeCommunity_ArchivedSingularMember(t *testing.T) {
	h := newCommunityHandler(false)
	rec := httptest.NewRecorder()
	h.ServeCommunity(rec, httptest.NewRequest(http.MethodGet, "/communities/"+testArchivedCommunityID, nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	for _, want := range []string{"Archived", "1 member"} {
		if !strings.Contains(body, want) {
			t.Errorf("archived preview missing %q", want)
		}
	}
	if strings.Contains(body, "1 members") {
		t.Error(`archived preview says "1 members"`)
	}
}

func TestServeCommunity_FailClosed(t *testing.T) {
	notFound := func(h *Handler, path string) {
		t.Helper()
		rec := httptest.NewRecorder()
		h.ServeCommunity(rec, httptest.NewRequest(http.MethodGet, path, nil))
		if rec.Code != http.StatusNotFound {
			t.Errorf("%s: status = %d, want 404", path, rec.Code)
		}
		if cc := rec.Header().Get("Cache-Control"); cc != "no-store" {
			t.Errorf("%s: Cache-Control = %q, want no-store", path, cc)
		}
	}
	notFound(newCommunityHandler(true), "/communities/"+testCommunityID) // web_preview off
	on := newCommunityHandler(false)
	for _, bad := range []string{
		"/communities/0000000000000000999", // missing, suspended, or communities not on for everyone
		"/communities/new",
		"/communities/" + testCommunityID + "/members",
		"/communities/not-a-snowflake",
	} {
		notFound(on, bad)
	}
	notFound(NewHandler(Deps{Flags: fakeFlags{}}), "/communities/"+testCommunityID) // no reader wired
}

func TestServeOGImage_CommunityCard(t *testing.T) {
	h := newCommunityHandler(false)
	for _, id := range []string{testCommunityID, testArchivedCommunityID} {
		p := "/og/community/" + id + ".png"
		rec := httptest.NewRecorder()
		h.ServeOGImage(rec, httptest.NewRequest(http.MethodGet, p, nil))
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "image/png" {
			t.Fatalf("%s: status %d, content-type %q", p, rec.Code, rec.Header().Get("Content-Type"))
		}
		img, err := png.Decode(bytes.NewReader(rec.Body.Bytes()))
		if err != nil {
			t.Fatalf("%s: invalid PNG: %v", p, err)
		}
		if b := img.Bounds(); b.Dx() != 1200 || b.Dy() != 630 {
			t.Fatalf("%s: size = %dx%d, want 1200x630", p, b.Dx(), b.Dy())
		}
		if !strings.Contains(rec.Header().Get("Cache-Control"), "s-maxage") {
			t.Errorf("%s: a rendered card should be cacheable", p)
		}
	}
	// A missing community falls back to the uncached brand card.
	rec := httptest.NewRecorder()
	h.ServeOGImage(rec, httptest.NewRequest(http.MethodGet, "/og/community/0000000000000000999.png", nil))
	if rec.Code != http.StatusOK || rec.Header().Get("Cache-Control") != "public, max-age=60" {
		t.Fatalf("missing community card: status %d, Cache-Control %q", rec.Code, rec.Header().Get("Cache-Control"))
	}
}
