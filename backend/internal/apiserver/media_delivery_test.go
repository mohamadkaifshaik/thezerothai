package apiserver

import (
	"context"
	"errors"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"
	articles "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	common "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

func TestMediaDeliverySignsOnlyAuthorizedFields(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	const key = "m/1234567890123456789_t.jpg"
	raw := base + "/" + key
	var calls int
	d := newMediaDelivery(base, func(_ context.Context, object string, ttl time.Duration) (string, error) {
		calls++
		if object != key || ttl != mediaSignedURLTTL {
			t.Fatalf("unexpected signing request %q %s", object, ttl)
		}
		return "signed", nil
	}, nil)
	shared := &common.MediaRef{Url: raw, ThumbUrl: base + "/m/../secret", AltText: raw}
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&articles.GetArticleResponse{Article: &articles.Article{CoverUrl: raw, Images: []*common.MediaRef{shared}}}), nil
	})
	for range 2 {
		resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
		if err != nil {
			t.Fatal(err)
		}
		a := resp.Any().(*articles.GetArticleResponse).Article
		if a.CoverUrl != "signed" || a.Images[0].Url != "signed" || a.Images[0].AltText != raw || a.Images[0].ThumbUrl != shared.ThumbUrl || shared.Url != raw {
			t.Fatal("unexpected rewritten reference")
		}
	}
	if calls != 1 {
		t.Fatalf("signed %d times", calls)
	}
	refused := errors.New("denied")
	_, err := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) { return nil, refused })(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
	if err != refused || calls != 1 {
		t.Fatal("failed audience check reached signing")
	}
}

func TestMediaDeliveryRecoversSignPanic(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	const key = "m/1234567890123456789_t.jpg"
	raw := base + "/" + key
	d := newMediaDelivery(base, func(_ context.Context, _ string, _ time.Duration) (string, error) {
		panic("boom in signer")
	}, nil)
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&articles.GetArticleResponse{Article: &articles.Article{CoverUrl: raw}}), nil
	})
	resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
	if err != nil {
		t.Fatalf("unexpected err after recovered panic: %v", err)
	}
	if got := resp.Any().(*articles.GetArticleResponse).Article.CoverUrl; got != "" {
		t.Fatalf("CoverUrl = %q, want blank after recovered panic", got)
	}
}

func TestMediaDeliveryCoalescesConcurrentCacheMisses(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	const key = "m/1234567890123456789_t.jpg"
	raw := base + "/" + key

	var calls atomic.Int32
	gate := make(chan struct{})
	d := newMediaDelivery(base, func(_ context.Context, _ string, _ time.Duration) (string, error) {
		calls.Add(1)
		<-gate
		return "signed-coalesced", nil
	}, nil)
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&articles.GetArticleResponse{Article: &articles.Article{CoverUrl: raw}}), nil
	})

	const workers = 6
	var wg sync.WaitGroup
	errs := make(chan error, workers)
	for range workers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			resp, err := handler(context.Background(), connect.NewRequest(&articles.GetArticleRequest{}))
			if err != nil {
				errs <- err
				return
			}
			if got := resp.Any().(*articles.GetArticleResponse).Article.CoverUrl; got != "signed-coalesced" {
				errs <- errors.New("unexpected url: " + got)
			}
		}()
	}
	time.Sleep(20 * time.Millisecond)
	close(gate)
	wg.Wait()
	close(errs)
	for err := range errs {
		t.Fatal(err)
	}
	if got := calls.Load(); got != 1 {
		t.Fatalf("sign called %d times for %d concurrent misses, want 1", got, workers)
	}
}
