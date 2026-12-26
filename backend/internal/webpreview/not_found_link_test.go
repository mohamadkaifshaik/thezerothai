package webpreview

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// A link the preview may not show still leads into the app, to the same place.
func TestNotFound_KeepsTheLink(t *testing.T) {
	for name, off := range map[string]bool{"previews off": true, "previews on, unknown post": false} {
		rec := httptest.NewRecorder()
		newTestHandler(off).ServePost(rec, httptest.NewRequest(http.MethodGet, "/post/1999999999999999999", nil))
		if rec.Code != http.StatusNotFound {
			t.Fatalf("%s: status = %d, want 404", name, rec.Code)
		}
		if want := `href="/welcome?next=%2Fpost%2F1999999999999999999">Sign in`; !strings.Contains(rec.Body.String(), want) {
			t.Errorf("%s: the page has no %s", name, want)
		}
	}
}
