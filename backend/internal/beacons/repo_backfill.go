package beacons

// repo_backfill.go is `opsctl beacon backfill-membership-ttl` (audit P1-1): membership rows written before they carried
// expireAt never leave, because Firestore TTL skips a document without the field. One page scans the beaconMemberships
// collection group in document order, reads the beacons of the rows that lack expireAt (one GetAll) and stamps each
// row with its beacon's expireAt, or with now when the beacon is already gone (the TTL sweep then removes the dangling
// row). Field-level Update (it requires the document to exist), so a row erased in between stays erased. Repeatable: a stamped
// row is skipped.

import (
	"context"
	"fmt"
	"strings"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// maxBackfillPage bounds one backfill page: one batch of at most this many updates (Firestore allows 500 writes).
const maxBackfillPage = 400

// MembershipBackfillPage is one page of BackfillMembershipTTL: rows scanned, rows stamped from a live beacon, rows
// stamped now because their beacon is gone, and the cursor of the next page ("" when the scan is done).
type MembershipBackfillPage struct {
	Scanned  int
	Stamped  int
	Dangling int
	Next     string
}

// MembershipTTLBackfiller stamps expireAt on the membership rows that lack it. *FirestoreRepo implements it.
type MembershipTTLBackfiller interface {
	// BackfillMembershipTTL works through one page after the cursor after ("" = the start), at most limit rows (clamped
	// to 1..maxBackfillPage). dryRun reads and counts only.
	BackfillMembershipTTL(ctx context.Context, after string, limit int, dryRun bool, now time.Time) (MembershipBackfillPage, error)
}

var _ MembershipTTLBackfiller = (*FirestoreRepo)(nil)

// relPath is ref's path below the database root (users/{uid}/beaconMemberships/{id}), the form the cursor takes.
func relPath(ref *firestore.DocumentRef) string {
	const root = "/documents/"
	if i := strings.Index(ref.Path, root); i >= 0 {
		return ref.Path[i+len(root):]
	}
	return ref.Path
}

// needsTTL reports whether a membership row's data lacks a usable expireAt.
func needsTTL(data map[string]any) bool {
	t, ok := data["expireAt"].(time.Time)
	return !ok || t.IsZero()
}

// BackfillMembershipTTL implements MembershipTTLBackfiller.
func (r *FirestoreRepo) BackfillMembershipTTL(ctx context.Context, after string, limit int, dryRun bool, now time.Time) (MembershipBackfillPage, error) {
	var out MembershipBackfillPage
	if err := r.readable(); err != nil {
		return out, err
	}
	limit = min(max(limit, 1), maxBackfillPage)
	q := r.client.CollectionGroup(membershipsSubcollection).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(r.client.Doc(after))
	}
	rows, err := q.Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return out, fmt.Errorf("beacons: backfill membership ttl: scan: %w", err)
	}
	out.Scanned = len(rows)
	if len(rows) == limit {
		out.Next = relPath(rows[len(rows)-1].Ref)
	}
	var todo []*firestore.DocumentSnapshot
	var refs []*firestore.DocumentRef
	for _, s := range rows {
		if needsTTL(s.Data()) {
			todo = append(todo, s)
			refs = append(refs, r.ref(s.Ref.ID))
		}
	}
	if len(todo) == 0 {
		return out, nil
	}
	beacons, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return out, fmt.Errorf("beacons: backfill membership ttl: beacons: %w", err)
	}
	b := store.NewFirestoreBatch(r.client)
	for i, s := range todo {
		expire := now.UTC()
		if bs := beacons[i]; bs != nil && bs.Exists() {
			var d beaconDoc
			if err := bs.DataTo(&d); err != nil {
				return out, fmt.Errorf("beacons: backfill membership ttl: decode beacon: %w", err)
			}
			expire = d.ExpireAt.UTC()
			if expire.IsZero() {
				expire = d.StartAt.UTC().Add(ExpireAfterStart)
			}
			out.Stamped++
		} else {
			out.Dangling++
		}
		b.Update(s.Ref, []firestore.Update{{Path: "expireAt", Value: expire}}) // Update fails on a missing doc: never recreates one
	}
	if dryRun {
		return out, nil
	}
	if err := b.Commit(ctx); err != nil {
		// A row erased since the scan fails its Update and the whole batch: rerun the same page.
		return out, fmt.Errorf("beacons: backfill membership ttl: commit: %w", err)
	}
	return out, nil
}
