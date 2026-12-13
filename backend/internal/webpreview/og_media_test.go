package webpreview

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const (
	testPhotoID     = "0000000000000000505"
	testNoThumbID   = "0000000000000000606"
	testUnsignedID  = "0000000000000000707"
	signedPhotoFull = "https://storage.googleapis.com/m/1-full?X-Goog-Signature=a"
	signedPhotoThmb = "https://storage.googleapis.com/m/1_t?X-Goog-Signature=b"
)

func newOGMediaHandler() *Handler {
	h := newTestHandler(false)
	posts := h.posts.(fakePosts).posts
	at := time.Date(2026, 12, 12, 10, 30, 0, 0, time.UTC)
	posts[testPhotoID] = &PostPreview{PostID: testPhotoID, Author: AuthorInfo{Handle: "maya"}, CreatedAt: at,
		Media: []MediaPreview{{URL: signedPhotoFull, ThumbURL: signedPhotoThmb, Width: 2048, Height: 1536, ContentType: "image/webp"}}}
	posts[testNoThumbID] = &PostPreview{PostID: testNoThumbID, Author: AuthorInfo{Handle: "maya"}, CreatedAt: at,
		Media: []MediaPreview{{URL: signedPhotoFull, ContentType: "image/jpeg"}}}
	// The reader could not sign either reference (it blanks them): the route must fall back to the generated card.
	posts[testUnsignedID] = &PostPreview{PostID: testUnsignedID, Author: AuthorInfo{Handle: "maya"}, CreatedAt: at,
		Media: []MediaPreview{{ContentType: "image/jpeg"}}}
	return h
}

func serveOG(h *Handler, path string) *httptest.ResponseRecorder {
	rec := httptest.NewRecorder()
	h.ServeOGImage(rec, httptest.NewRequest(http.MethodGet, path, nil))
	return rec
}

func TestPhotoPostOGImageUsesStableMediaRoute(t *testing.T) {
	h := newOGMediaHandler()
	rec := httptest.NewRecorder()
	h.ServePost(rec, httptest.NewRequest(http.MethodGet, "/post/"+testPhotoID, nil))
	body := rec.Body.String()
	want := `property="og:image" content="https://dzeroth.com/og/media/` + testPhotoID + `/0-thumb"`
	if !strings.Contains(body, want) {
		t.Fatalf("photo preview missing %s", want)
	}
	if strings.Contains(body, `og:image" content="`+signedPhotoFull) {
		t.Fatal("og:image must not carry a signed URL: unfurl caches outlive it")
	}
}

func TestOGMediaRoute(t *testing.T) {
	h := newOGMediaHandler()
	for _, tc := range []struct {
		name, path string
		status     int
		location   string
	}{
		{"photo thumb", "/og/media/" + testPhotoID + "/0-thumb", http.StatusFound, signedPhotoThmb},
		{"photo without thumb uses full", "/og/media/" + testNoThumbID + "/0-thumb", http.StatusFound, signedPhotoFull},
		{"video poster", "/og/media/" + testVideoID + "/0-thumb", http.StatusFound, "https://storage.googleapis.com/dzeroth-media/clip-poster.jpg"},
		{"video file", "/og/media/" + testVideoID + "/0-video", http.StatusFound, "https://storage.googleapis.com/dzeroth-media/clip.mp4"},
		{"sensitive video never redirects to its frames", "/og/media/" + testSensID + "/0-thumb", http.StatusFound, "https://dzeroth.com/og/default.png"},
		{"sensitive video file", "/og/media/" + testSensID + "/0-video", http.StatusFound, "https://dzeroth.com/og/default.png"},
		{"unsigned media falls back to the card", "/og/media/" + testUnsignedID + "/0-thumb", http.StatusFound, "https://dzeroth.com/og/post/" + testUnsignedID + ".png"},
		{"video kind on a photo", "/og/media/" + testPhotoID + "/0-video", http.StatusNotFound, ""},
		{"index past the media", "/og/media/" + testPhotoID + "/1-thumb", http.StatusNotFound, ""},
		{"unknown or non-public post", "/og/media/0000000000000000999/0-thumb", http.StatusNotFound, ""},
		{"text post", "/og/media/" + testPostID + "/0-thumb", http.StatusNotFound, ""},
		{"bad kind", "/og/media/" + testPhotoID + "/0-full", http.StatusNotFound, ""},
		{"negative index", "/og/media/" + testPhotoID + "/-1-thumb", http.StatusNotFound, ""},
		{"bad post id", "/og/media/abc/0-thumb", http.StatusNotFound, ""},
		{"missing item", "/og/media/" + testPhotoID, http.StatusNotFound, ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			rec := serveOG(h, tc.path)
			if rec.Code != tc.status {
				t.Fatalf("status %d, want %d", rec.Code, tc.status)
			}
			if got := rec.Header().Get("Location"); got != tc.location {
				t.Fatalf("location %q, want %q", got, tc.location)
			}
			cc := rec.Header().Get("Cache-Control")
			switch tc.status {
			case http.StatusFound:
				if cc != "public, max-age=600" {
					t.Fatalf("redirect cache-control %q", cc)
				}
			default:
				if cc != "no-store" {
					t.Fatalf("not-found cache-control %q", cc)
				}
			}
		})
	}
}

// A reference the reader returns that is neither this origin's card nor Cloud Storage is never followed.
func TestOGMediaRouteRefusesForeignTargets(t *testing.T) {
	h := newOGMediaHandler()
	h.posts.(fakePosts).posts[testPhotoID].Media[0].ThumbURL = "https://evil.example/x.jpg"
	rec := serveOG(h, "/og/media/"+testPhotoID+"/0-thumb")
	if got := rec.Header().Get("Location"); got != "https://dzeroth.com/og/default.png" {
		t.Fatalf("redirected to %q", got)
	}
}

func TestOGMediaRouteWhenPreviewsAreOff(t *testing.T) {
	h := newTestHandler(true)
	rec := serveOG(h, "/og/media/"+testVideoID+"/0-thumb")
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "image/png" || rec.Header().Get("Location") != "" {
		t.Fatalf("flag off must serve the brand card, got %d %q", rec.Code, rec.Header().Get("Location"))
	}
}
