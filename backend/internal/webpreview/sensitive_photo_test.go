package webpreview

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

type singlePostReader struct {
	post *PostPreview
}

func (r singlePostReader) GetPublicPost(context.Context, string) (*PostPreview, error) {
	return r.post, nil
}

func TestServePost_WrapsSensitivePhotoInCWBox(t *testing.T) {
	makeHandler := func(sensitive bool) *Handler {
		return NewHandler(Deps{
			Origin: "https://example.com",
			Flags:  fakeFlags{},
			Posts: singlePostReader{post: &PostPreview{
				PostID:    "1234567890123456789",
				Author:    AuthorInfo{Handle: "alice", DisplayName: "Alice"},
				Text:      "photo post",
				CreatedAt: time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC),
				Media: []MediaPreview{{
					URL:         "https://cdn.example.com/p.jpg",
					ContentType: "image/jpeg",
					Sensitive:   sensitive,
				}},
			}},
		})
	}

	// Sensitive photo must be wrapped in <details class="cw-box">.
	rec := httptest.NewRecorder()
	makeHandler(true).ServePost(rec, httptest.NewRequest(http.MethodGet, "/post/1234567890123456789", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	body := rec.Body.String()
	if !strings.Contains(body, `<details class="cw-box">`) || !strings.Contains(body, "Sensitive photo") {
		t.Fatalf("expected sensitive photo to be wrapped in cw-box, got:\n%s", body)
	}

	// Non-sensitive photo renders without cw-box.
	rec2 := httptest.NewRecorder()
	makeHandler(false).ServePost(rec2, httptest.NewRequest(http.MethodGet, "/post/1234567890123456789", nil))
	if rec2.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec2.Code)
	}
	if strings.Contains(rec2.Body.String(), `<details class="cw-box">`) {
		t.Fatalf("non-sensitive photo should not be wrapped in cw-box")
	}
}
