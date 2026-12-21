package ratelimit

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// SharedCounter is a per-IST-day counter every API instance sees, so a DailyCap backed by one holds across instances
// and cold starts (the in-memory DailyCap alone multiplies by instance count). id names one (cap, key, day) counter.
type SharedCounter interface {
	// Reserve counts n units on id if that keeps it at or under limit, all or nothing, and reports whether it did.
	Reserve(ctx context.Context, id string, n, limit int64, expireAt time.Time) (bool, error)
	// Release takes back n units from id, never below 0.
	Release(ctx context.Context, id string, n int64) error
}

const (
	// SharedCapsCollection holds the shared daily counters: sharedDailyCaps/{name}_{yyyy-mm-dd}_{sha256(key)[:32]}. Each doc
	// is {n, expireAt}; it names no uid (the key is hashed), and a TTL policy on expireAt deletes it two days on.
	SharedCapsCollection = "sharedDailyCaps"

	// sharedCapTTL is how long past the write a counter lives: the rest of its IST day plus a day of slack. The code never
	// relies on the TTL, because the day is part of the doc id.
	sharedCapTTL = 48 * time.Hour

	// sharedCapTimeout bounds one shared check. Past it the cap falls back to the in-memory counter (fail open to the
	// pre-shared behaviour), so a slow Firestore never stalls the request behind it.
	sharedCapTimeout = 2 * time.Second
)

// WithShared backs d with c under name (the limit name, which keeps caps apart in the shared collection) and returns d.
// The context-taking methods (AllowCtx, AllowNCtx, AllowNUpToCtx, RefundCtx) then also count on c; the others stay
// local. A nil c leaves d local. The local counter is still charged first, so an instance never admits more than it did
// before, and a Firestore error admits on the local answer alone.
func (d *DailyCap) WithShared(c SharedCounter, name string) *DailyCap {
	d.shared = c
	d.sharedName = name
	return d
}

// Shared reports whether d counts on a shared counter (guard tests).
func (d *DailyCap) Shared() bool { return d.shared != nil }

// AllowCtx is Allow, counted on the shared counter too when d has one.
func (d *DailyCap) AllowCtx(ctx context.Context, key string) bool {
	return d.AllowNUpToCtx(ctx, key, 1, d.limit)
}

// AllowNCtx is AllowN, counted on the shared counter too when d has one.
func (d *DailyCap) AllowNCtx(ctx context.Context, key string, n int64) bool {
	return d.AllowNUpToCtx(ctx, key, n, d.limit)
}

// AllowNUpToCtx is AllowNUpTo, counted on the shared counter too when d has one. Order: the local counter first (a
// cheap refusal needs no round trip), then the shared one. A shared refusal gives the local units back and is remembered
// for the rest of the IST day, so the same key's later calls of that size are refused locally: without that, every call
// from a capped key would reach Firestore (a Reserve is 1 read and up to 2 writes) and a capped client retrying all day
// would cost more writes than the free tier has (audit H4). A shared error is logged with the cap's name only (never the
// key) and the call is admitted on the local answer.
func (d *DailyCap) AllowNUpToCtx(ctx context.Context, key string, n, limit int64) bool {
	if !d.AllowNUpTo(key, n, limit) {
		return false
	}
	if d.shared == nil || n <= 0 {
		return true
	}
	now := d.now()
	sctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), sharedCapTimeout)
	defer cancel()
	ok, err := d.shared.Reserve(sctx, d.sharedID(key, now), n, min(limit, d.limit), now.UTC().Add(sharedCapTTL))
	if err != nil {
		slog.WarnContext(ctx, "ratelimit: shared daily cap unavailable, using the local count", "limit_name", d.sharedName, "err", err)
		return true
	}
	if !ok {
		d.refusedShared(key, n)
		return false
	}
	return true
}

// RefundCtx is Refund, given back on the shared counter too when d has one. It runs detached from ctx's cancellation,
// so a refund after the caller hung up still lands; a failure is logged and keeps the units counted (the safe side).
func (d *DailyCap) RefundCtx(ctx context.Context, key string, n int64) {
	if n <= 0 {
		return
	}
	d.Refund(key, n)
	if d.shared == nil {
		return
	}
	sctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), sharedCapTimeout)
	defer cancel()
	if err := d.shared.Release(sctx, d.sharedID(key, d.now()), n); err != nil {
		slog.WarnContext(ctx, "ratelimit: shared daily cap refund failed", "limit_name", d.sharedName, "err", err)
	}
}

// sharedID is the counter id of key on now's IST day. The key is hashed: it holds a uid (and sometimes a second id), and
// a Firestore document id is logged by errors and visible in the console.
func (d *DailyCap) sharedID(key string, now time.Time) string {
	sum := sha256.Sum256([]byte(key))
	return d.sharedName + "_" + quota.TodayAt(now) + "_" + hex.EncodeToString(sum[:16])
}

// FirestoreCounter is the SharedCounter on Firestore: one doc per (cap, key, IST day), counted with a server-side
// increment and read back, never in a transaction. A transaction locks the doc, so a burst of parallel calls from one
// account (attacker-controlled) queues on the lock until the calls time out, and a timeout admits on the local count:
// the burst would walk past the shared cap. Increments commute and take no lock.
//
// Why increment-then-read never admits more than limit: an admitted call never takes its units back, so the counter is
// always at least the admitted units whose increments have landed. Take the admitted call whose increment landed last:
// its read came after every admitted increment, and it read at most limit. Two calls that both cross the limit at the
// same moment can both be refused although one would have fit; that only errs on the strict side, at the boundary.
type FirestoreCounter struct {
	client *firestore.Client
}

// NewFirestoreCounter builds the Firestore SharedCounter.
func NewFirestoreCounter(client *firestore.Client) *FirestoreCounter {
	return &FirestoreCounter{client: client}
}

func (f *FirestoreCounter) ref(id string) *firestore.DocumentRef {
	return f.client.Collection(SharedCapsCollection).Doc(id)
}

// Reserve implements SharedCounter: increment by n, read the total back, and take the n back when it passed limit. A
// refusal costs two writes and a read; an admission a write and a read.
func (f *FirestoreCounter) Reserve(ctx context.Context, id string, n, limit int64, expireAt time.Time) (bool, error) {
	ref := f.ref(id)
	if _, err := ref.Set(ctx, map[string]any{"n": firestore.Increment(n), "expireAt": expireAt}, firestore.MergeAll); err != nil {
		return false, fmt.Errorf("ratelimit: shared reserve: %w", err)
	}
	snap, err := ref.Get(ctx)
	if err != nil {
		// The units are counted but the answer is unknown: keep them (the strict side) and let the caller fall back.
		return false, fmt.Errorf("ratelimit: shared reserve read: %w", err)
	}
	if countOf(snap) <= limit {
		return true, nil
	}
	// Refused either way: if the give-back fails, the units stay counted until the day rolls over (the strict side).
	_, _ = ref.Update(ctx, []firestore.Update{{Path: "n", Value: firestore.Increment(-n)}})
	return false, nil
}

// Release implements SharedCounter: it gives back at most what the counter holds, so a refund that lands on a fresh
// day's (or a missing) counter never drives it below 0 and grants nothing extra. The read and the decrement are not
// atomic; a concurrent reserve in between only makes the floor less exact, never the cap looser than n units.
func (f *FirestoreCounter) Release(ctx context.Context, id string, n int64) error {
	ref := f.ref(id)
	snap, err := ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return nil
	}
	if err != nil {
		return fmt.Errorf("ratelimit: shared release read: %w", err)
	}
	give := min(n, countOf(snap))
	if give <= 0 {
		return nil
	}
	if _, err := ref.Update(ctx, []firestore.Update{{Path: "n", Value: firestore.Increment(-give)}}); err != nil {
		return fmt.Errorf("ratelimit: shared release: %w", err)
	}
	return nil
}

// countOf is a counter doc's n; a doc without one has counted nothing.
func countOf(snap *firestore.DocumentSnapshot) int64 {
	v, err := snap.DataAt("n")
	if err != nil {
		return 0
	}
	n, _ := v.(int64)
	return n
}
