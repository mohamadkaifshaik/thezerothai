package apiserver

import (
	"context"
	"fmt"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"
	articles "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	common "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// slowSigner signs like an overloaded IAM: every call takes delay, or the time its own context has left.
func slowSigner(delay time.Duration, calls *atomic.Int32) func(context.Context, string, time.Duration) (string, error) {
	return func(ctx context.Context, object string, _ time.Duration) (string, error) {
		calls.Add(1)
		select {
		case <-time.After(delay):
			return "signed:" + object, nil
		case <-ctx.Done():
			return "", ctx.Err()
		}
	}
}

// articleWithImages answers an article of n distinct images, more than one round of mediaSignConcurrency.
func articleWithImages(base string, n int) connect.UnaryFunc {
	return func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		a := &articles.Article{Title: "kept"}
		for i := range n {
			a.Images = append(a.Images, &common.MediaRef{Url: fmt.Sprintf("%s/m/%019d.jpg", base, i)})
		}
		return connect.NewResponse(&articles.GetArticleResponse{Article: a}), nil
	}
}

// A request whose deadline passes while references are being signed is answered then, not after every signature has come
// back: signed references stay, the rest are blank.
func TestMediaDeliveryStopsSigningAtTheRequestDeadline(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	var calls atomic.Int32
	d := newMediaDelivery(base, slowSigner(time.Second, &calls))
	d.cache.Set("m/0000000000000000000.jpg", "signed-before")
	ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer cancel()

	start := time.Now()
	resp, err := d.interceptor().WrapUnary(articleWithImages(base, 3*mediaSignConcurrency))(ctx, connect.NewRequest(&articles.GetArticleRequest{}))
	if err != nil {
		t.Fatalf("slow signing failed the whole response: %v", err)
	}
	if took := time.Since(start); took > 700*time.Millisecond {
		t.Errorf("answered after %s, want soon after the request's 100ms deadline", took.Round(time.Millisecond))
	}
	a := resp.Any().(*articles.GetArticleResponse).Article
	if a.Title != "kept" || a.Images[0].Url != "signed-before" {
		t.Errorf("title %q, cached reference %q: want both kept", a.Title, a.Images[0].Url)
	}
	for i, m := range a.Images[1:] {
		if m.Url != "" {
			t.Fatalf("image %d = %q, want blank: it was not signed in time", i+1, m.Url)
		}
	}
	if got := calls.Load(); got > mediaSignConcurrency {
		t.Errorf("%d signatures were started, want no new one after the deadline (at most %d)", got, mediaSignConcurrency)
	}
}

// All the signatures of one response share one budget, however far away the request's own deadline is. A signature that
// comes back after the response went out is kept for the next one.
func TestMediaDeliveryBudgetIsPerResponse(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	var calls atomic.Int32
	d := newMediaDelivery(base, slowSigner(200*time.Millisecond, &calls))
	if d.budget != mediaSignBudget {
		t.Fatalf("budget = %s, want mediaSignBudget", d.budget)
	}
	d.budget = 50 * time.Millisecond
	handler := d.interceptor().WrapUnary(articleWithImages(base, 1))
	url := func() string {
		t.Helper()
		resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
		if err != nil {
			t.Fatal(err)
		}
		return resp.Any().(*articles.GetArticleResponse).Article.Images[0].Url
	}

	start := time.Now()
	if got := url(); got != "" {
		t.Fatalf("a signature slower than the budget was waited for: %q", got)
	}
	if took := time.Since(start); took >= 200*time.Millisecond {
		t.Errorf("answered after %s, want soon after the 50ms budget", took.Round(time.Millisecond))
	}
	deadline := time.Now().Add(5 * time.Second)
	for url() == "" {
		if time.Now().After(deadline) {
			t.Fatal("the late signature never reached the next response")
		}
	}
	if got := calls.Load(); got != 1 {
		t.Errorf("signed %d times, want once: the late signature is shared and cached", got)
	}
}
