package keys

import (
	"context"
	"encoding/base64"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// claim_replay.go makes ClaimKeyPackages safe to send again. The batch that takes a one-time package also creates a
// record of it for (caller, idempotency_key, target, device), so the same call sent again after a lost answer, or after a
// later device failed, gets the package it already took instead of taking another. The record holds the public package
// bytes until its 24 h TTL. A last-resort package is not consumed, so it needs none.

type claimKeyCtx struct{}

// claimKey names one claim call: the caller and its idempotency_key.
type claimKey struct{ uid, key string }

// withClaimKey has Repo.Claim replay what this caller already took under key.
func withClaimKey(ctx context.Context, uid, key string) context.Context {
	return context.WithValue(ctx, claimKeyCtx{}, claimKey{uid: uid, key: key})
}

const (
	claimRPC           = "ClaimKeyPackages"
	claimResultPackage = "keyPackage"
)

// claimRecord is the record of what a claim took from one device; nil without a key (withClaimKey).
type claimRecord struct {
	uid string
	ref *firestore.DocumentRef
}

func (r *FirestoreRepo) claimRecordOf(ctx context.Context, targetUID, deviceID string) *claimRecord {
	k, ok := ctx.Value(claimKeyCtx{}).(claimKey)
	if !ok || k.key == "" {
		return nil
	}
	id := idempotency.Key(k.uid, claimRPC, k.key+"|"+targetUID+"|"+deviceID)
	return &claimRecord{uid: k.uid, ref: idempotency.New(r.client).Ref(id)}
}

// read returns the package this call took before, nil when it took none.
func (c *claimRecord) read(ctx context.Context) ([]byte, error) {
	if c == nil {
		return nil, nil
	}
	snap, err := c.ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("keys: read claim record: %w", err)
	}
	var rec idempotency.Record
	if err := snap.DataTo(&rec); err != nil {
		return nil, fmt.Errorf("keys: decode claim record: %w", err)
	}
	pkg, err := base64.StdEncoding.DecodeString(rec.Result[claimResultPackage])
	if err != nil {
		return nil, fmt.Errorf("keys: decode claimed package: %w", err)
	}
	return pkg, nil
}

// stage adds the record of pkg to the batch that takes it.
func (c *claimRecord) stage(b store.Batch, pkg []byte) {
	if c == nil {
		return
	}
	b.Create(c.ref, idempotency.Record{
		UID: c.uid, RPC: claimRPC, ExpireAt: time.Now().Add(idempotency.TTL),
		Result: map[string]string{claimResultPackage: base64.StdEncoding.EncodeToString(pkg)},
	})
}
