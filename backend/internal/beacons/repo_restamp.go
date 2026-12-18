package beacons

// repo_restamp.go is `opsctl beacon restamp-areas` (location audit P2, 2026-12-18): a plan's areaId, cityId and
// nearAreaIds are copied from the catalogue when the plan is created or its area is set (area.go denormalise), so a
// catalogue release that edits an area's neighbours, or retires an area into a successor, leaves live plans on the old
// copy: Nearby then misses them for the new neighbours and for anyone whose stored area moved to the successor. One page
// scans beacons/ in document order and, for each live plan (expireAt after now) that has an area, re-derives the three
// fields from the catalogue in this binary: Resolve follows a retired id to its successor, and a plan whose area no
// longer resolves (retired with no successor) is left as it is and counted. Each rewrite is its own transaction that
// derives again from the document it reads, so an organiser's concurrent area change wins. Repeatable: a plan already
// in step writes nothing.

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

// AreaRestampPage is one page of RestampAreas: beacons scanned, live plans with an area, plans rewritten (or that a dry
// run would rewrite), plans whose area no longer resolves, and the cursor of the next page ("" when the scan is done).
type AreaRestampPage struct {
	Scanned    int
	WithArea   int
	Restamped  int
	Unresolved int
	Next       string
}

// AreaRestamper brings live plans' stored areas in step with a catalogue. *FirestoreRepo implements it.
type AreaRestamper interface {
	// RestampAreas works through one page after the beacon id after ("" = the start), at most limit beacons (clamped to
	// 1..maxBackfillPage). dryRun reads and counts only.
	RestampAreas(ctx context.Context, cat location.Catalog, after string, limit int, dryRun bool, now time.Time) (AreaRestampPage, error)
}

var _ AreaRestamper = (*FirestoreRepo)(nil)

// restampUpdates are the field-level writes that bring d's stored area in step with cat (and move d to it): nil when d
// has no area, is already in step, or its area no longer resolves (unresolved is then true).
func restampUpdates(cat location.Catalog, d *beaconDoc) (updates []firestore.Update, unresolved bool) {
	if d.AreaID == "" || cat == nil {
		return nil, false
	}
	a, ok := cat.Resolve(d.AreaID)
	if !ok {
		return nil, true
	}
	want := denormalise(a)
	if want.AreaID == d.AreaID && want.CityID == d.CityID && slices.Equal(want.NearAreaIDs, d.NearAreaIDs) {
		return nil, false
	}
	d.AreaID, d.CityID, d.NearAreaIDs = want.AreaID, want.CityID, want.NearAreaIDs
	return []firestore.Update{
		{Path: "areaId", Value: want.AreaID}, {Path: "cityId", Value: want.CityID}, {Path: "nearAreaIds", Value: want.NearAreaIDs},
	}, false
}

// RestampAreas implements AreaRestamper.
func (r *FirestoreRepo) RestampAreas(ctx context.Context, cat location.Catalog, after string, limit int, dryRun bool, now time.Time) (AreaRestampPage, error) {
	var out AreaRestampPage
	if err := r.readable(); err != nil {
		return out, err
	}
	if cat == nil {
		return out, fmt.Errorf("beacons: restamp areas: no catalogue")
	}
	limit = min(max(limit, 1), maxBackfillPage)
	q := r.col().OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(r.ref(after))
	}
	snaps, err := q.Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return out, fmt.Errorf("beacons: restamp areas: scan: %w", err)
	}
	out.Scanned = len(snaps)
	if len(snaps) == limit {
		out.Next = snaps[len(snaps)-1].Ref.ID
	}
	for _, s := range snaps {
		var d beaconDoc
		if err := s.DataTo(&d); err != nil {
			return out, fmt.Errorf("beacons: restamp areas: decode: %w", err)
		}
		if d.AreaID == "" || !d.ExpireAt.After(now) {
			continue
		}
		out.WithArea++
		updates, unresolved := restampUpdates(cat, &d)
		if unresolved {
			out.Unresolved++
		}
		if len(updates) == 0 {
			continue
		}
		if dryRun {
			out.Restamped++
			continue
		}
		changed, err := r.operatorUpdate(ctx, s.Ref.ID, now, func(cur *beaconDoc) []firestore.Update {
			u, _ := restampUpdates(cat, cur)
			return u
		})
		if err != nil {
			// A beacon purged since the scan is ErrNotFound: nothing to bring in step. Anything else stops the page; rerun it.
			if errors.Is(err, ErrNotFound) {
				continue
			}
			return out, fmt.Errorf("beacons: restamp areas: %w", err)
		}
		if changed {
			out.Restamped++
		}
	}
	return out, nil
}
