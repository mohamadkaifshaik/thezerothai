package webpreview

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

// Reloading a page of the web app asks this server for it. Someone signed in there goes back into the app, whatever
// the preview would show; everybody else, and every crawler, gets the preview.
func TestAppSession_ReloadGoesBackIntoTheApp(t *testing.T) {
	h := newTestHandler(true) // previews off: a 404 for everybody else
	serve := map[string]http.HandlerFunc{
		"/post/1999999999999999999":        h.ServePost,
		"/communities/1999999999999999999": h.ServeCommunity,
		"/plans/1999999999999999999":       h.ServePlan,
		"/profile/maria":                   h.ServeProfile,
		"/articles/abcdefghijklmnop":       h.ServeArticle,
		"/rankings/creator/maria":          h.ServeRankings,
	}
	want := map[string]string{
		"/post/1999999999999999999":        "/welcome?next=%2Fpost%2F1999999999999999999",
		"/communities/1999999999999999999": "/welcome?next=%2Fcommunities%2F1999999999999999999",
		"/plans/1999999999999999999":       "/welcome?next=%2Fplans%2F1999999999999999999",
		"/profile/maria":                   "/welcome?next=%2Fprofile%2Fmaria",
		"/articles/abcdefghijklmnop":       "/welcome?next=%2Farticles%2Fabcdefghijklmnop",
		"/rankings/creator/maria":          "/welcome?next=%2Frankings%2Fcreator%2Fmaria",
	}
	for path, fn := range serve {
		req := httptest.NewRequest(http.MethodGet, path+"?utm=x", nil)
		rec := httptest.NewRecorder()
		fn(rec, req)
		if rec.Code != http.StatusNotFound {
			t.Errorf("%s without the cookie: %d", path, rec.Code)
		}
		req.AddCookie(&http.Cookie{Name: "__session", Value: "app"})
		rec = httptest.NewRecorder()
		fn(rec, req)
		if rec.Code != http.StatusFound || rec.Header().Get("Location") != want[path] || rec.Header().Get("Cache-Control") != "private, no-store" {
			t.Errorf("%s: %d %q %q", path, rec.Code, rec.Header().Get("Location"), rec.Header().Get("Cache-Control"))
		}
	}
}

func TestAppSession_AnotherValueIsNotTheApp(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/post/1999999999999999999", nil)
	req.AddCookie(&http.Cookie{Name: "__session", Value: "x"})
	rec := httptest.NewRecorder()
	newTestHandler(true).ServePost(rec, req)
	if rec.Code != http.StatusNotFound {
		t.Errorf("status = %d, want the preview's own answer", rec.Code)
	}
}
