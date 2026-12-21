package apiserver

import (
	"context"
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"
	articles "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	common "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// Audit P2 and P7 baselines: what signing media references adds to one response.
//
//	Cold: every reference is a cache miss, as on a new Cloud Run instance. The fake signer waits signLatency per call, standing in
//	      for one IAM signBlob round trip, so the result is dominated by mediaSignConcurrency.
//	Warm: every reference is cached, so the result is the clone and reflection walks alone.
//
// From backend/: go test -run '^$' -bench MediaDelivery -benchmem -count=10 ./internal/apiserver/

const (
	benchMediaBase = "https://storage.googleapis.com/bench-media"
	benchMediaRefs = 100 // a cold feed page holds about 100-200 references
	signLatency    = 2 * time.Millisecond
)

func benchMediaResponse() *articles.GetArticleResponse {
	images := make([]*common.MediaRef, benchMediaRefs)
	for i := range images {
		images[i] = &common.MediaRef{Url: fmt.Sprintf("%s/m/%019d.jpg", benchMediaBase, i+1), AltText: "photo"}
	}
	return &articles.GetArticleResponse{Article: &articles.Article{Images: images}}
}

func benchSigner(_ context.Context, object string, _ time.Duration) (string, error) {
	time.Sleep(signLatency)
	return "https://signed.example/" + object, nil
}

func benchMediaHandler(d *mediaDelivery) connect.UnaryFunc {
	resp := benchMediaResponse()
	return d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(resp), nil
	})
}

func BenchmarkMediaDeliveryCold100(b *testing.B) {
	req := connect.NewRequest(&articles.GetArticleRequest{})
	for range b.N {
		b.StopTimer()
		h := benchMediaHandler(newMediaDelivery(benchMediaBase, benchSigner, nil))
		b.StartTimer()
		if _, err := h(context.Background(), req); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkMediaDeliveryWarm100(b *testing.B) {
	h := benchMediaHandler(newMediaDelivery(benchMediaBase, benchSigner, nil))
	req := connect.NewRequest(&articles.GetArticleRequest{})
	if _, err := h(context.Background(), req); err != nil { // fill the cache
		b.Fatal(err)
	}
	b.ReportAllocs()
	for b.Loop() {
		if _, err := h(context.Background(), req); err != nil {
			b.Fatal(err)
		}
	}
}
