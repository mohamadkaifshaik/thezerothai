package webpreview

import (
	"context"
	"net/http"
	"net/http/httptest"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type slowCommunities struct{ reads atomic.Int64 }

func (s *slowCommunities) GetPublicCommunity(context.Context, string) (*CommunityPreview, error) {
	s.reads.Add(1)
	time.Sleep(100 * time.Millisecond)
	return &CommunityPreview{CommunityID: testCommunityID, Name: "Runners"}, nil
}

// Requests for one card that arrive together, before it is cached, look it up and draw it once.
func TestServeOGImage_ABurstRendersOnce(t *testing.T) {
	src := &slowCommunities{}
	h := NewHandler(Deps{Origin: "https://dzeroth.com", Flags: fakeFlags{}, Communities: src})
	var wg sync.WaitGroup
	for range 20 {
		wg.Go(func() {
			rec := httptest.NewRecorder()
			h.ServeOGImage(rec, httptest.NewRequest(http.MethodGet, "/og/community/"+testCommunityID+".png", nil))
			if rec.Code != http.StatusOK || rec.Header().Get("Cache-Control") != "public, max-age=300, s-maxage=600" {
				t.Errorf("status %d, cache %q", rec.Code, rec.Header().Get("Cache-Control"))
			}
		})
	}
	wg.Wait()
	if n := src.reads.Load(); n != 1 {
		t.Fatalf("%d lookups for one card, want 1", n)
	}
}
