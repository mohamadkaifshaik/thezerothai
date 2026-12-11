package rankings

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	colProfiles    = "rankingsProfiles"
	colEvents      = "rankingsEvents"
	colDaily       = "rankingsDaily"
	colSnapshots   = "rankingsSnapshots"
	colUserRanks   = "rankingsUserRanks"
	colIdempotency = "idempotency"
)

// FirestoreRepo implements Repo on Cloud Firestore.
type FirestoreRepo struct {
	client *firestore.Client
}

// NewFirestoreRepo creates a Firestore-backed rankings Repo.
func NewFirestoreRepo(client *firestore.Client) *FirestoreRepo {
	return &FirestoreRepo{client: client}
}

var _ Repo = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) GetProfile(ctx context.Context, uid string) (*RankingProfile, error) {
	snap, err := r.client.Collection(colProfiles).Doc(uid).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, nil
		}
		return nil, logger.RedactErr(fmt.Errorf("rankings: get profile %s: %w", logger.HashUID(uid), err), uid)
	}
	var p RankingProfile
	if err := snap.DataTo(&p); err != nil {
		return nil, fmt.Errorf("rankings: decode profile: %w", err)
	}
	return &p, nil
}

func (r *FirestoreRepo) GetProfiles(ctx context.Context, uids []string) (map[string]RankingProfile, error) {
	out := make(map[string]RankingProfile, len(uids))
	if len(uids) == 0 {
		return out, nil
	}
	seen := make(map[string]bool, len(uids))
	refs := make([]*firestore.DocumentRef, 0, len(uids))
	for _, uid := range uids {
		if uid == "" || seen[uid] {
			continue
		}
		seen[uid] = true
		refs = append(refs, r.client.Collection(colProfiles).Doc(uid))
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("rankings: get profiles: %w", err)
	}
	for _, snap := range snaps {
		if !snap.Exists() {
			continue
		}
		var p RankingProfile
		if err := snap.DataTo(&p); err != nil {
			return nil, fmt.Errorf("rankings: decode profile: %w", err)
		}
		out[snap.Ref.ID] = p
	}
	return out, nil
}

func (r *FirestoreRepo) ListOptedInProfiles(ctx context.Context) ([]RankingProfile, error) {
	docs, err := r.client.Collection(colProfiles).Where("optedIn", "==", true).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("rankings: list opted-in profiles: %w", err)
	}
	out := make([]RankingProfile, 0, len(docs))
	for _, d := range docs {
		var p RankingProfile
		if err := d.DataTo(&p); err != nil {
			continue
		}
		out = append(out, p)
	}
	return out, nil
}

func (r *FirestoreRepo) SetProfile(ctx context.Context, uid, idemKey, reqHash string, next RankingProfile, now time.Time) (RankingProfile, bool, error) {
	var result RankingProfile
	var replayed bool

	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		idemRef := r.client.Collection(colIdempotency).Doc(idemKey)
		if snap, err := tx.Get(idemRef); err == nil {
			var existing struct {
				RequestHash string `firestore:"requestHash"`
			}
			_ = snap.DataTo(&existing)
			if existing.RequestHash != "" && existing.RequestHash != reqHash {
				return ErrKeyReused
			}
			// Replayed: return stored profile.
			profSnap, err := tx.Get(r.client.Collection(colProfiles).Doc(uid))
			if err == nil {
				_ = profSnap.DataTo(&result)
			}
			replayed = true
			return nil
		} else if status.Code(err) != codes.NotFound {
			return err
		}

		profRef := r.client.Collection(colProfiles).Doc(uid)
		if snap, err := tx.Get(profRef); err == nil {
			var cur RankingProfile
			if err := snap.DataTo(&cur); err != nil {
				return err
			}
			applied, err := ApplyRegionChange(&cur, next, now)
			if err != nil {
				return err
			}
			next = applied
		} else if status.Code(err) != codes.NotFound {
			return err
		} else {
			applied, err := ApplyRegionChange(nil, next, now)
			if err != nil {
				return err
			}
			next = applied
		}

		if err := tx.Set(profRef, next); err != nil {
			return err
		}
		if err := tx.Set(idemRef, map[string]any{
			"requestHash": reqHash,
			"createdAt":   now.UTC(),
			"expireAt":    now.UTC().Add(idempotency.TTL),
		}); err != nil {
			return err
		}
		result = next
		return nil
	})
	if err != nil {
		return RankingProfile{}, false, err
	}
	return result, replayed, nil
}

func (r *FirestoreRepo) ClearProfile(ctx context.Context, uid, idemKey, reqHash string, now time.Time) (bool, error) {
	var replayed bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		idemRef := r.client.Collection(colIdempotency).Doc(idemKey)
		if snap, err := tx.Get(idemRef); err == nil {
			var existing struct {
				RequestHash string `firestore:"requestHash"`
			}
			_ = snap.DataTo(&existing)
			if existing.RequestHash != "" && existing.RequestHash != reqHash {
				return ErrKeyReused
			}
			replayed = true
			return nil
		} else if status.Code(err) != codes.NotFound {
			return err
		}

		profRef := r.client.Collection(colProfiles).Doc(uid)
		var cur *RankingProfile
		if snap, err := tx.Get(profRef); err == nil {
			var p RankingProfile
			if err := snap.DataTo(&p); err != nil {
				return err
			}
			cur = &p
		} else if status.Code(err) != codes.NotFound {
			return err
		}
		if tomb, keep := WithdrawalTombstone(cur, now); keep {
			if err := tx.Set(profRef, tomb); err != nil {
				return err
			}
		} else if err := tx.Delete(profRef); err != nil {
			return err
		}
		return tx.Set(idemRef, map[string]any{
			"requestHash": reqHash,
			"createdAt":   now.UTC(),
			"expireAt":    now.UTC().Add(idempotency.TTL),
		})
	})
	return replayed, err
}

type eventCapDoc struct {
	Count    int       `firestore:"count"`
	ExpireAt time.Time `firestore:"expireAt"`
}

func (r *FirestoreRepo) RecordScoreEvent(ctx context.Context, p RecordEventParams) (bool, error) {
	var recorded bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		evRef := r.client.Collection(colEvents).Doc(p.EventKey)
		if _, err := tx.Get(evRef); err == nil {
			// Already awarded (deduplicated).
			return nil
		} else if status.Code(err) != codes.NotFound {
			return err
		}

		// Optional anti-gaming daily cap check (e.g. max 3 plan check-ins per attendee/day).
		var dailyCapRef *firestore.DocumentRef
		var dailyCapCount int
		if p.DailyCapKey != "" && p.DailyCapLimit > 0 {
			dailyCapRef = r.client.Collection(colEvents).Doc(p.DailyCapKey)
			if snap, err := tx.Get(dailyCapRef); err == nil {
				var c eventCapDoc
				_ = snap.DataTo(&c)
				if c.Count >= p.DailyCapLimit {
					return nil
				}
				dailyCapCount = c.Count
			} else if status.Code(err) != codes.NotFound {
				return err
			}
		}

		// Optional per-plan cap check (e.g. max 10 checked-in attendees per plan).
		var planCapRef *firestore.DocumentRef
		var planCapCount int
		if p.PlanCapKey != "" && p.PlanCapLimit > 0 {
			planCapRef = r.client.Collection(colEvents).Doc(p.PlanCapKey)
			if snap, err := tx.Get(planCapRef); err == nil {
				var c eventCapDoc
				_ = snap.DataTo(&c)
				if c.Count >= p.PlanCapLimit {
					return nil
				}
				planCapCount = c.Count
			} else if status.Code(err) != codes.NotFound {
				return err
			}
		}

		// Read creator's current daily doc (and optional profile for geo tags).
		dailyID := fmt.Sprintf("%s_%s", p.CreatorUID, p.Day)
		dailyRef := r.client.Collection(colDaily).Doc(dailyID)
		var daily DailyScore
		if snap, err := tx.Get(dailyRef); err == nil {
			_ = snap.DataTo(&daily)
		} else if status.Code(err) != codes.NotFound {
			return err
		} else {
			daily = DailyScore{
				UID: p.CreatorUID,
				Day: p.Day,
			}
			if profSnap, err := tx.Get(r.client.Collection(colProfiles).Doc(p.CreatorUID)); err == nil {
				var prof RankingProfile
				if err := profSnap.DataTo(&prof); err == nil && prof.OptedIn {
					daily.CountryCode = prof.CountryCode
					daily.StateCode = prof.StateCode
					daily.DistrictCode = prof.DistrictCode
				}
			}
		}

		daily.Breakdown.Add(p.Delta)
		daily.UpdatedAt = p.Now.UTC()
		daily.ExpireAt = p.Now.UTC().Add(DailyScoreTTL)

		if err := tx.Set(evRef, map[string]any{
			"at":       p.Now.UTC(),
			"expireAt": p.Now.UTC().Add(EventLedgerTTL),
		}); err != nil {
			return err
		}
		if dailyCapRef != nil {
			if err := tx.Set(dailyCapRef, eventCapDoc{
				Count:    dailyCapCount + 1,
				ExpireAt: p.Now.UTC().Add(48 * time.Hour),
			}); err != nil {
				return err
			}
		}
		if planCapRef != nil {
			if err := tx.Set(planCapRef, eventCapDoc{
				Count:    planCapCount + 1,
				ExpireAt: p.Now.UTC().Add(EventLedgerTTL),
			}); err != nil {
				return err
			}
		}
		if err := tx.Set(dailyRef, daily); err != nil {
			return err
		}
		recorded = true
		return nil
	})
	return recorded, err
}

func (r *FirestoreRepo) GetCreatorWindowScore(ctx context.Context, uid string, days []string) (ScoreBreakdown, error) {
	if len(days) == 0 {
		return ScoreBreakdown{}, nil
	}
	refs := make([]*firestore.DocumentRef, len(days))
	for i, d := range days {
		refs[i] = r.client.Collection(colDaily).Doc(fmt.Sprintf("%s_%s", uid, d))
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return ScoreBreakdown{}, err
	}
	var total ScoreBreakdown
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		var doc DailyScore
		if err := s.DataTo(&doc); err == nil {
			total.Add(doc.Breakdown)
		}
	}
	return total, nil
}

func (r *FirestoreRepo) ListDailyScoresInDays(ctx context.Context, days []string) ([]DailyScore, error) {
	if len(days) == 0 {
		return nil, nil
	}
	minDay := days[len(days)-1]
	docs, err := r.client.Collection(colDaily).Where("day", ">=", minDay).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("rankings: list daily scores: %w", err)
	}
	daySet := make(map[string]bool, len(days))
	for _, d := range days {
		daySet[d] = true
	}
	out := make([]DailyScore, 0, len(docs))
	for _, d := range docs {
		var ds DailyScore
		if err := d.DataTo(&ds); err != nil {
			continue
		}
		if daySet[ds.Day] {
			out = append(out, ds)
		}
	}
	return out, nil
}

func (r *FirestoreRepo) GetSnapshot(ctx context.Context, boardKey string) (*BoardSnapshot, error) {
	snap, err := r.client.Collection(colSnapshots).Doc(boardKey).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, nil
		}
		return nil, fmt.Errorf("rankings: get snapshot %s: %w", boardKey, err)
	}
	var b BoardSnapshot
	if err := snap.DataTo(&b); err != nil {
		return nil, fmt.Errorf("rankings: decode snapshot: %w", err)
	}
	return &b, nil
}

func (r *FirestoreRepo) PutSnapshot(ctx context.Context, snap BoardSnapshot) error {
	_, err := r.client.Collection(colSnapshots).Doc(snap.BoardKey).Set(ctx, snap)
	return err
}

func (r *FirestoreRepo) GetUserRank(ctx context.Context, uid, boardKey string) (*UserRankDoc, error) {
	id := fmt.Sprintf("%s_%s", uid, boardKey)
	snap, err := r.client.Collection(colUserRanks).Doc(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, nil
		}
		return nil, logger.RedactErr(fmt.Errorf("rankings: get user rank %s: %w", logger.HashUID(uid), err), uid)
	}
	var doc UserRankDoc
	if err := snap.DataTo(&doc); err != nil {
		return nil, fmt.Errorf("rankings: decode user rank: %w", err)
	}
	return &doc, nil
}

func (r *FirestoreRepo) PutUserRanks(ctx context.Context, docs []UserRankDoc) error {
	if len(docs) == 0 {
		return nil
	}
	const chunk = 400
	for i := 0; i < len(docs); i += chunk {
		end := min(i+chunk, len(docs))
		b := store.NewFirestoreBatch(r.client)
		for _, doc := range docs[i:end] {
			id := fmt.Sprintf("%s_%s", doc.UID, doc.BoardKey)
			b.Set(r.client.Collection(colUserRanks).Doc(id), doc)
		}
		if err := b.Commit(ctx); err != nil {
			return err
		}
	}
	return nil
}

func (r *FirestoreRepo) DeleteUserRanks(ctx context.Context, uid string) error {
	docs, err := r.client.Collection(colUserRanks).Where("uid", "==", uid).Select().Documents(ctx).GetAll()
	if err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: list user ranks %s: %w", logger.HashUID(uid), err), uid)
	}
	for i := 0; i < len(docs); i += 400 {
		b := store.NewFirestoreBatch(r.client)
		for _, d := range docs[i:min(i+400, len(docs))] {
			b.Delete(d.Ref)
		}
		if err := b.Commit(ctx); err != nil {
			return logger.RedactErr(fmt.Errorf("rankings: delete user ranks %s: %w", logger.HashUID(uid), err), uid)
		}
	}
	return nil
}

// PurgeUser erases the caller's rankingsProfile, rankingsDaily, and rankingsUserRanks documents on account deletion.
func (r *FirestoreRepo) PurgeUser(ctx context.Context, uid string) error {
	if _, err := r.client.Collection(colProfiles).Doc(uid).Delete(ctx); err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: purge profile %s: %w", logger.HashUID(uid), err), uid)
	}
	for _, col := range []string{colDaily, colUserRanks} {
		docs, err := r.client.Collection(col).Where("uid", "==", uid).Select().Documents(ctx).GetAll()
		if err != nil {
			return logger.RedactErr(fmt.Errorf("rankings: purge %s %s: %w", col, logger.HashUID(uid), err), uid)
		}
		if len(docs) == 0 {
			continue
		}
		b := store.NewFirestoreBatch(r.client)
		for _, d := range docs {
			b.Delete(d.Ref)
		}
		if err := b.Commit(ctx); err != nil {
			return logger.RedactErr(fmt.Errorf("rankings: purge commit %s %s: %w", col, logger.HashUID(uid), err), uid)
		}
	}
	return nil
}

// ExportUser writes the user's rankings profile and daily scores as JSON for DPDP data export.
func (r *FirestoreRepo) ExportUser(ctx context.Context, uid string, w io.Writer) error {
	prof, err := r.GetProfile(ctx, uid)
	if err != nil {
		return err
	}
	docs, err := r.client.Collection(colDaily).Where("uid", "==", uid).Documents(ctx).GetAll()
	if err != nil {
		return err
	}
	daily := make([]DailyScore, 0, len(docs))
	for _, d := range docs {
		var ds DailyScore
		if err := d.DataTo(&ds); err == nil {
			daily = append(daily, ds)
		}
	}
	payload := map[string]any{
		"profile":     prof,
		"dailyScores": daily,
	}
	enc := json.NewEncoder(w)
	return enc.Encode(payload)
}
