package media

import (
	"context"
	"errors"
	"io"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// servingCacheControl lets the viewer's own browser keep a published object for as long as one signed read stays valid
// (apiserver's mediaSignedMinRemaining: a delivered URL has at least 30 minutes left), so scrolling back to a post does not download the same bytes again.
// "private" keeps it out of shared caches and CDNs: access still goes through a fresh audience check and a new signed
// URL once the copy is stale. Objects are content-addressed and never rewritten, so "immutable" skips revalidation.
// Keep max-age at or below that minimum remaining lifetime.
const servingCacheControl = "private, max-age=1800, immutable"

// Buckets implements Signer and Objects over the private upload bucket and the private serving bucket.
type Buckets struct {
	Upload *objstore.Store
	Public *objstore.Store
}

// NewBuckets builds the two bucket clients. It does no I/O.
func NewBuckets(uploadBucket, publicBucket string) (*Buckets, error) {
	if uploadBucket == "" || publicBucket == "" {
		return nil, errors.New("media: upload and public bucket names are required")
	}
	if uploadBucket == publicBucket {
		return nil, errors.New("media: the upload and public buckets must differ (unmoderated bytes must never be public)")
	}
	up, err := objstore.New(uploadBucket)
	if err != nil {
		return nil, err
	}
	pub, err := objstore.New(publicBucket)
	if err != nil {
		return nil, err
	}
	return &Buckets{Upload: up, Public: pub}, nil
}

var (
	_ Signer       = (*Buckets)(nil)
	_ Objects      = (*Buckets)(nil)
	_ PublicTagger = (*Buckets)(nil)
)

// SignPut implements Signer.
func (b *Buckets) SignPut(ctx context.Context, object, contentType, md5b64 string, maxBytes int64, ttl time.Duration, now time.Time) (string, map[string]string, error) {
	return b.Upload.SignedPutURL(ctx, object, contentType, md5b64, maxBytes, ttl, now)
}

// UploadAttrs implements Objects.
func (b *Buckets) UploadAttrs(ctx context.Context, object string) (objstore.Attrs, error) {
	return b.Upload.Attrs(ctx, object)
}

// UploadHead implements Objects.
func (b *Buckets) UploadHead(ctx context.Context, object string, n, generation int64) ([]byte, error) {
	return b.Upload.ReadHead(ctx, object, n, generation)
}

// Publish implements Objects.
func (b *Buckets) Publish(ctx context.Context, uploadObject string, srcGeneration int64, publicObject, contentType string) error {
	if srcGeneration <= 0 {
		return errors.New("media: publish needs the verified source generation") // fail closed (M-4): an unpinned copy could publish swapped bytes
	}
	return b.Upload.CopyTo(ctx, uploadObject, srcGeneration, b.Public, publicObject, contentType, servingCacheControl)
}

// ComposeUpload implements Objects.
func (b *Buckets) ComposeUpload(ctx context.Context, object, contentType string, parts []objstore.Part) (objstore.Attrs, error) {
	return b.Upload.Compose(ctx, object, contentType, parts)
}

// DeleteUpload implements Objects.
func (b *Buckets) DeleteUpload(ctx context.Context, object string) error {
	return b.Upload.Delete(ctx, object)
}

// DeletePublic implements Objects.
func (b *Buckets) DeletePublic(ctx context.Context, object string) error {
	return b.Public.Delete(ctx, object)
}

// SetPublicCustomTime implements PublicTagger: one metadata patch (1 Class A) on an object of the public bucket. A missing
// object is success.
func (b *Buckets) SetPublicCustomTime(ctx context.Context, object string, t time.Time) error {
	return b.Public.SetCustomTime(ctx, object, t)
}

func (b *Buckets) WriteUploadTo(ctx context.Context, object string, n, generation int64, w io.Writer) (int64, error) {
	return b.Upload.WriteHeadTo(ctx, object, n, generation, w)
}
