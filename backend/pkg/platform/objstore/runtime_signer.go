package objstore

import (
	"context"
	"encoding/base64"
	"fmt"
	"math/rand/v2"
	"sync"
	"time"

	"cloud.google.com/go/compute/metadata"
	"cloud.google.com/go/storage"
	iamcredentials "google.golang.org/api/iamcredentials/v1"
	"google.golang.org/api/option"
)

// signRetryWait is the ceiling of the first pause between two tries of one signBlob; it doubles each time.
const signRetryWait = 100 * time.Millisecond

// runtimeSigner signs URLs on Cloud Run, where the container holds no private key: IAM signBlob as the service account
// the service runs as (it holds roles/iam.serviceAccountTokenCreator on itself). The storage SDK can do the same, but it
// takes no context there: its call runs on context.Background() and retries without end, so while IAM was slow every
// signature a caller gave up on stayed behind as a goroutine and a request. The zero value is ready to use.
type runtimeSigner struct {
	opts []option.ClientOption // tests only: another endpoint

	mu    sync.Mutex
	svc   *iamcredentials.Service
	email string
}

func (r *runtimeSigner) signURL(ctx context.Context, b *storage.BucketHandle, object string, opts *storage.SignedURLOptions) (string, error) {
	svc, email, err := r.identity(ctx)
	if err != nil {
		return "", err
	}
	opts.GoogleAccessID = email
	opts.SignBytes = func(in []byte) ([]byte, error) { return signBlob(ctx, svc, email, in) }
	return b.SignedURL(object, opts)
}

// identity is the IAM client and the service account's email, looked up once. The lock is never held over the network:
// callers that arrive together may each look them up, which is harmless.
func (r *runtimeSigner) identity(ctx context.Context) (*iamcredentials.Service, string, error) {
	r.mu.Lock()
	svc, email := r.svc, r.email
	r.mu.Unlock()
	if svc != nil {
		return svc, email, nil
	}
	email, err := metadata.EmailWithContext(ctx, "default")
	if err != nil {
		return nil, "", fmt.Errorf("runtime service account: %w", err)
	}
	if svc, err = iamcredentials.NewService(context.WithoutCancel(ctx), r.opts...); err != nil {
		return nil, "", fmt.Errorf("build iam client: %w", err)
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	r.svc, r.email = svc, email
	return svc, email, nil
}

// signBlob signs in as email. A failure worth another try (429, 5xx, a reset connection) is tried again until ctx ends.
func signBlob(ctx context.Context, svc *iamcredentials.Service, email string, in []byte) ([]byte, error) {
	req := &iamcredentials.SignBlobRequest{Payload: base64.StdEncoding.EncodeToString(in)}
	for wait := signRetryWait; ; wait *= 2 {
		resp, err := svc.Projects.ServiceAccounts.SignBlob("projects/-/serviceAccounts/"+email, req).Context(ctx).Do()
		if err == nil {
			return base64.StdEncoding.DecodeString(resp.SignedBlob)
		}
		if !storage.ShouldRetry(err) {
			return nil, fmt.Errorf("sign blob: %w", err)
		}
		select {
		case <-ctx.Done():
			return nil, fmt.Errorf("sign blob: %w (last error: %w)", ctx.Err(), err)
		case <-time.After(rand.N(wait)): //nolint:gosec // G404: jitter, not a secret
		}
	}
}
