// weeks.go: a creator's place in their city, noted once a week. The boards hold only today's places.
package rankings

import (
	"context"
	"fmt"
	"slices"
	"sort"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// weeksKept is how many weeks are kept and shown.
const weeksKept = 6

// WeekPlace is the place on the week's city board as the first rollup of a week found it.
type WeekPlace struct {
	// Week is that week's Monday, YYYYMMDD in IST.
	Week        string `firestore:"week"`
	RegionEpoch string `firestore:"regionEpoch,omitempty"`
	CityCode    string `firestore:"cityCode"`
	Rank        int32  `firestore:"rank"`
}

// weeksDoc is rankingsUserRanks/weeks_{uid}: beside the ranks, so that a withdrawal and an erasure, which look for the uid
// field, take it with them.
type weeksDoc struct {
	UID       string      `firestore:"uid"`
	Weeks     []WeekPlace `firestore:"weeks"`
	UpdatedAt time.Time   `firestore:"updatedAt"`
	ExpireAt  time.Time   `firestore:"expireAt"`
}

func weeksID(uid string) string { return "weeks_" + uid }

// weekOf is the Monday of the week the rollup at now belongs to.
func weekOf(now time.Time) string {
	day := now.In(istLocation).Add(-rollupSlotOffset)
	return day.AddDate(0, 0, -(int(day.Weekday())+6)%7).Format("20060102")
}

// withWeek is weeks with p in its place, oldest first, at most weeksKept.
func withWeek(weeks []WeekPlace, p WeekPlace) []WeekPlace {
	out := slices.DeleteFunc(slices.Clone(weeks), func(w WeekPlace) bool { return w.Week == p.Week })
	out = append(out, p)
	sort.Slice(out, func(i, j int) bool { return out[i].Week < out[j].Week })
	return out[max(0, len(out)-weeksKept):]
}

// weeksIn is uid's kept places in the city they are in now, since they came.
func (s *Service) weeksIn(ctx context.Context, uid string, prof *RankingProfile) ([]WeekPlace, error) {
	weeks, err := s.repo.GetWeeks(ctx, uid)
	if err != nil {
		return nil, err
	}
	return slices.DeleteFunc(slices.Clone(weeks), func(w WeekPlace) bool {
		return w.CityCode != prof.CityCode || w.RegionEpoch != prof.RegionEpoch
	}), nil
}

// GetWeeks implements Repo.
func (r *FirestoreRepo) GetWeeks(ctx context.Context, uid string) ([]WeekPlace, error) {
	docs, err := r.client.GetAll(ctx, []*firestore.DocumentRef{r.client.Collection(colUserRanks).Doc(weeksID(uid))})
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("rankings: get weeks %s: %w", logger.HashUID(uid), err), uid)
	}
	doc, err := decodeWeeks(docs[0])
	return doc.Weeks, err
}

func decodeWeeks(snap *firestore.DocumentSnapshot) (weeksDoc, error) {
	var doc weeksDoc
	if !snap.Exists() {
		return doc, nil
	}
	if err := snap.DataTo(&doc); err != nil {
		return doc, fmt.Errorf("rankings: decode weeks: %w", err)
	}
	return doc, nil
}

// NoteWeek implements Repo: one read and one write per creator, in pages fenced by the rollup's lease.
func (r *FirestoreRepo) NoteWeek(ctx context.Context, places map[string]WeekPlace, now time.Time) error {
	uids := make([]string, 0, len(places))
	for uid := range places {
		uids = append(uids, uid)
	}
	sort.Strings(uids)
	stage := pinned(ctx).stage
	const page = 200
	for i := 0; i < len(uids); i += page {
		part := uids[i:min(i+page, len(uids))]
		refs := make([]*firestore.DocumentRef, len(part))
		for j, uid := range part {
			refs[j] = r.client.Collection(colUserRanks).Doc(weeksID(uid))
		}
		write := func(tx *firestore.Transaction) error {
			snaps, err := tx.GetAll(refs)
			if err != nil {
				return err
			}
			next := make([]weeksDoc, len(part))
			for j, snap := range snaps {
				doc, err := decodeWeeks(snap)
				if err != nil {
					return err
				}
				next[j] = weeksDoc{UID: part[j], Weeks: withWeek(doc.Weeks, places[part[j]]), UpdatedAt: now.UTC(), ExpireAt: now.UTC().Add(UserRankTTL)}
			}
			for j := range next {
				if err := tx.Set(refs[j], next[j]); err != nil {
					return err
				}
			}
			return nil
		}
		var err error
		if stage != nil {
			err = r.fenced(ctx, stage, write)
		} else {
			err = r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error { return write(tx) })
		}
		if err != nil {
			return fmt.Errorf("rankings: note week: %w", err)
		}
	}
	return nil
}
