package apiserver

import (
	"context"
	"errors"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"
	articles "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	common "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// One reference that cannot be signed blanks that field only: the response still succeeds, every other reference is
// signed, the unsigned reference never reaches the client, and the failure is not cached (the next response retries it).
func TestMediaDeliveryBlanksOnlyTheFieldThatFailedToSign(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	good := base + "/m/1234567890123456789.jpg"
	bad := base + "/m/9876543210987654321.jpg"
	var badCalls atomic.Int32
	failing := atomic.Bool{}
	failing.Store(true)
	d := newMediaDelivery(base, func(_ context.Context, object string, _ time.Duration) (string, error) {
		if object == "m/9876543210987654321.jpg" {
			badCalls.Add(1)
			if failing.Load() {
				return "", errors.New("signBlob: deadline exceeded")
			}
		}
		return "signed:" + object, nil
	})
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&articles.GetArticleResponse{Article: &articles.Article{
			CoverUrl: good,
			Images:   []*common.MediaRef{{Url: bad, ThumbUrl: good}},
		}}), nil
	})

	resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
	if err != nil {
		t.Fatalf("one failed signature failed the whole response: %v", err)
	}
	a := resp.Any().(*articles.GetArticleResponse).Article
	if a.CoverUrl != "signed:m/1234567890123456789.jpg" || a.Images[0].ThumbUrl != a.CoverUrl {
		t.Fatalf("signable references not signed: %q %q", a.CoverUrl, a.Images[0].ThumbUrl)
	}
	if a.Images[0].Url != "" {
		t.Fatalf("a reference that failed to sign must be blanked, got %q", a.Images[0].Url)
	}

	failing.Store(false)
	resp, err = handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	if got := resp.Any().(*articles.GetArticleResponse).Article.Images[0].Url; got != "signed:m/9876543210987654321.jpg" {
		t.Fatalf("a failed signature was cached: %q", got)
	}
	if badCalls.Load() != 2 {
		t.Fatalf("signed the failing object %d times, want 2", badCalls.Load())
	}
}

// Every reference failing still answers the response, with every media field blank.
func TestMediaDeliveryAnswersWhenNothingCanBeSigned(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	d := newMediaDelivery(base, func(context.Context, string, time.Duration) (string, error) {
		return "", errors.New("iam unavailable")
	})
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&articles.GetArticleResponse{Article: &articles.Article{
			Title:    "kept",
			CoverUrl: base + "/m/1234567890123456789_t.webp",
		}}), nil
	})
	resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	a := resp.Any().(*articles.GetArticleResponse).Article
	if a.CoverUrl != "" || a.Title != "kept" {
		t.Fatalf("got cover %q title %q", a.CoverUrl, a.Title)
	}
}
