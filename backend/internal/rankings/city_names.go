package rankings

import (
	"context"
	"fmt"
	"strings"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// The City tier used to be stored as "district": districtCode and districtName on profiles and daily scores, scope
// "district" on boards, and board keys that start with "district_". Everything is written with the city names now.
// This file is the only place that still knows the old ones: it reads documents written before the rename, and
// MigrateCityNames rewrites them. Once that has run in every environment the file can go.
const (
	legacyCityCode   = "districtCode"
	legacyCityName   = "districtName"
	legacyCityScope  = "district"
	legacyCityPrefix = legacyCityScope + "_"
	cityPrefix       = string(ScopeCity) + "_"
)

// legacyField returns a string field of d, or "" when it is missing or not a string.
func legacyField(d *firestore.DocumentSnapshot, field string) string {
	v, err := d.DataAt(field)
	if err != nil {
		return ""
	}
	s, _ := v.(string)
	return s
}

func decodeProfile(d *firestore.DocumentSnapshot) (RankingProfile, error) {
	var p RankingProfile
	if err := d.DataTo(&p); err != nil {
		return RankingProfile{}, err
	}
	if p.CityCode == "" {
		p.CityCode, p.CityName = legacyField(d, legacyCityCode), legacyField(d, legacyCityName)
	}
	return p, nil
}

func decodeDaily(d *firestore.DocumentSnapshot) (DailyScore, error) {
	var s DailyScore
	if err := d.DataTo(&s); err != nil {
		return DailyScore{}, err
	}
	if s.CityCode == "" {
		s.CityCode = legacyField(d, legacyCityCode)
	}
	return s, nil
}

func decodeBoard(d *firestore.DocumentSnapshot) (BoardSnapshot, error) {
	var b BoardSnapshot
	if err := d.DataTo(&b); err != nil {
		return BoardSnapshot{}, err
	}
	b.BoardKey, b.Scope = currentBoardKey(b.BoardKey), currentScope(b.Scope)
	return b, nil
}

func currentScope(s Scope) Scope {
	if s == legacyCityScope {
		return ScopeCity
	}
	return s
}

// currentBoardKey turns an old "district_..." key into its "city_..." form; any other key is returned as is.
func currentBoardKey(key string) string {
	if rest, ok := strings.CutPrefix(key, legacyCityPrefix); ok {
		return cityPrefix + rest
	}
	return key
}

func legacyBoardKey(key string) string {
	if rest, ok := strings.CutPrefix(key, cityPrefix); ok {
		return legacyCityPrefix + rest
	}
	return key
}

// CityNamesMigration counts what MigrateCityNames changed (or, in a dry run, would change).
type CityNamesMigration struct {
	Profiles, DailyScores, Boards int
	// BoardsPending: the published boards still use the old names, so none was deleted. The next rollup publishes
	// them under the new names; run the migration again after it.
	BoardsPending bool
}

// MigrateCityNames renames the stored district fields to the city ones and deletes the boards left under old keys.
// It is safe to repeat and to run while the service is live, but only once every serving revision reads the new names.
func (r *FirestoreRepo) MigrateCityNames(ctx context.Context, dryRun bool) (CityNamesMigration, error) {
	var res CityNamesMigration
	var err error
	if res.Profiles, err = r.renameCityFields(ctx, colProfiles, dryRun); err != nil {
		return res, err
	}
	if res.DailyScores, err = r.renameCityFields(ctx, colDaily, dryRun); err != nil {
		return res, err
	}
	meta, err := r.GetRollupMeta(ctx)
	if err != nil {
		return res, err
	}
	if meta != nil && !meta.CityKeys {
		res.BoardsPending = true
		return res, nil
	}
	res.Boards, err = r.deleteLegacyBoards(ctx, dryRun)
	return res, err
}

func (r *FirestoreRepo) renameCityFields(ctx context.Context, col string, dryRun bool) (int, error) {
	n := 0
	// Ordering by the old field returns only the documents that still have it.
	q := r.client.Collection(col).OrderBy(legacyCityCode, firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc)
	err := eachPage(ctx, q, func(d *firestore.DocumentSnapshot) error {
		if dryRun {
			n++
			return nil
		}
		changed := false
		err := r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
			changed = false
			// Read again: the owner may have changed region, or erased the account, since the page was listed.
			cur, err := tx.Get(d.Ref)
			if status.Code(err) == codes.NotFound {
				return nil
			}
			if err != nil {
				return err
			}
			var ups []firestore.Update
			for _, f := range [][2]string{{legacyCityCode, "cityCode"}, {legacyCityName, "cityName"}} {
				old, err := cur.DataAt(f[0])
				if err != nil {
					continue // not on this document
				}
				if _, err := cur.DataAt(f[1]); err != nil {
					ups = append(ups, firestore.Update{Path: f[1], Value: old})
				}
				ups = append(ups, firestore.Update{Path: f[0], Value: firestore.Delete})
			}
			if len(ups) == 0 {
				return nil
			}
			changed = true
			return tx.Update(d.Ref, ups)
		})
		if err == nil && changed {
			n++
		}
		return err
	})
	if err != nil {
		return n, fmt.Errorf("rankings: rename city fields in %s: %w", col, err)
	}
	return n, nil
}

func (r *FirestoreRepo) deleteLegacyBoards(ctx context.Context, dryRun bool) (int, error) {
	n := 0
	batch := store.NewFirestoreBatch(r.client)
	queued := 0
	flush := func() error {
		if queued == 0 {
			return nil
		}
		if err := batch.Commit(ctx); err != nil {
			return err
		}
		n += queued
		batch, queued = store.NewFirestoreBatch(r.client), 0
		return nil
	}
	q := r.client.Collection(colSnapshots).Where("scope", "==", legacyCityScope).OrderBy(firestore.DocumentID, firestore.Asc)
	err := eachPage(ctx, q, func(d *firestore.DocumentSnapshot) error {
		if dryRun {
			n++
			return nil
		}
		batch.Delete(d.Ref)
		if queued++; queued < purgeBatchLimit {
			return nil
		}
		return flush()
	})
	if err == nil {
		err = flush()
	}
	if err != nil {
		return n, fmt.Errorf("rankings: delete old city boards: %w", err)
	}
	return n, nil
}
