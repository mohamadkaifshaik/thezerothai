package rankings

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"sort"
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
	colMeta        = "rankingsMeta"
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
	p, err := decodeProfile(snap)
	if err != nil {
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
		p, err := decodeProfile(snap)
		if err != nil {
			return nil, fmt.Errorf("rankings: decode profile: %w", err)
		}
		out[snap.Ref.ID] = p
	}
	return out, nil
}

func (r *FirestoreRepo) ListOptedInProfiles(ctx context.Context) ([]RankingProfile, error) {
	var out []RankingProfile
	q := r.client.Collection(colProfiles).Where("optedIn", "==", true).OrderBy(firestore.DocumentID, firestore.Asc)
	err := eachPage(ctx, q, func(d *firestore.DocumentSnapshot) error {
		p, err := decodeProfile(d)
		if err != nil {
			return err
		}
		out = append(out, p)
		return nil
	})
	if err != nil {
		return nil, fmt.Errorf("rankings: list opted-in profiles: %w", err)
	}
	return out, nil
}

// Use a snapshot cursor so equal sort keys at a page boundary do not lose rows.
func eachPage(ctx context.Context, base firestore.Query, consume func(*firestore.DocumentSnapshot) error) error {
	const limit = 250
	base = base.Limit(limit)
	q := base
	for {
		rows, err := q.Documents(ctx).GetAll()
		if err != nil {
			return err
		}
		for _, row := range rows {
			if err := consume(row); err != nil {
				return err
			}
		}
		if len(rows) < limit {
			return nil
		}
		q = base.StartAfter(rows[len(rows)-1])
	}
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
			if err := snap.DataTo(&existing); err != nil {
				return err
			}
			if existing.RequestHash != "" && existing.RequestHash != reqHash {
				return ErrKeyReused
			}
			// Replayed: return stored profile.
			profSnap, err := tx.Get(r.client.Collection(colProfiles).Doc(uid))
			if err == nil {
				if result, err = decodeProfile(profSnap); err != nil {
					return err
				}
			} else if status.Code(err) != codes.NotFound {
				return err
			}
			replayed = true
			return nil
		} else if status.Code(err) != codes.NotFound {
			return err
		}

		profRef := r.client.Collection(colProfiles).Doc(uid)
		if snap, err := tx.Get(profRef); err == nil {
			cur, err := decodeProfile(snap)
			if err != nil {
				return err
			}
			if cur.OptedIn && cur.CityCode == next.CityCode {
				next.RegionEpoch = cur.RegionEpoch
			} else {
				next.RegionEpoch = idempotency.HashRequest(idemKey)
			}
			applied, err := ApplyRegionChange(&cur, next, now)
			if err != nil {
				return err
			}
			next = applied
		} else if status.Code(err) != codes.NotFound {
			return err
		} else {
			next.RegionEpoch = idempotency.HashRequest(idemKey)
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
			if err := snap.DataTo(&existing); err != nil {
				return err
			}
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
			p, err := decodeProfile(snap)
			if err != nil {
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
	Beacons  []string  `firestore:"beacons,omitempty"`
	ExpireAt time.Time `firestore:"expireAt"`
	// Days is what one person gave one creator, by IST day.
	Days map[string]PairDay `firestore:"days,omitempty"`
}

// RecordScoreEvent awards one deduplicated, capped event in one transaction. The creator's profile is read first: a
// creator who is not opted in costs one read and no writes.
func (r *FirestoreRepo) RecordScoreEvent(ctx context.Context, p RecordEventParams) (bool, error) {
	var recorded bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		recorded = false
		var creator *RankingProfile
		if snap, err := tx.Get(r.client.Collection(colProfiles).Doc(p.CreatorUID)); err == nil {
			prof, err := decodeProfile(snap)
			if err != nil {
				return err
			}
			creator = &prof
		} else if status.Code(err) != codes.NotFound {
			return err
		}
		if creator == nil || !creator.OptedIn {
			return nil
		}

		evRef := r.client.Collection(colEvents).Doc(p.EventKey)
		var ledger *LedgerEntry
		if snap, err := tx.Get(evRef); err == nil {
			var le LedgerEntry
			if err := snap.DataTo(&le); err != nil {
				return err
			}
			ledger = &le
		} else if status.Code(err) != codes.NotFound {
			return err
		}
		if ledger != nil && !ledger.Revoked {
			return nil
		}

		var caps CapState
		readCap := func(key string) (*firestore.DocumentRef, eventCapDoc, error) {
			if key == "" {
				return nil, eventCapDoc{}, nil
			}
			ref := r.client.Collection(colEvents).Doc(key)
			var c eventCapDoc
			snap, err := tx.Get(ref)
			if err == nil {
				if err := snap.DataTo(&c); err != nil {
					return nil, c, err
				}
				return ref, c, nil
			}
			if status.Code(err) == codes.NotFound {
				return ref, c, nil
			}
			return nil, c, err
		}
		dailyRef, dailyCap, err := readCap(capKeyIf(p.DailyCapKey, p.DailyCapLimit > 0))
		if err != nil {
			return err
		}
		planRef, planCap, err := readCap(capKeyIf(p.PlanCapKey, p.PlanCapLimit > 0))
		if err != nil {
			return err
		}
		pairRef, pairCap, err := readCap(p.PairCapKey)
		if err != nil {
			return err
		}
		orgRef, orgCap, err := readCap(capKeyIf(p.OrgCapKey, p.OrgCapLimit > 0))
		if err != nil {
			return err
		}
		caps = CapState{Daily: dailyCap.Count, Plan: planCap.Count, PairDays: pairCap.Days, OrgPlans: orgCap.Beacons}
		if !AwardAllowed(p, creator, ledger, caps) {
			return nil
		}

		dailyRefDoc := r.client.Collection(colDaily).Doc(dailyID(p.CreatorUID, p.Day, creator.RegionEpoch))
		var daily DailyScore
		if snap, err := tx.Get(dailyRefDoc); err == nil {
			if daily, err = decodeDaily(snap); err != nil {
				return err
			}
		} else if status.Code(err) != codes.NotFound {
			return err
		}
		daily.RegionEpoch = creator.RegionEpoch
		daily.UID, daily.Day = p.CreatorUID, p.Day
		// The profile was just read: tag the day with the creator's current region.
		daily.CountryCode, daily.StateCode, daily.CityCode = creator.CountryCode, creator.StateCode, creator.CityCode
		daily.award(p)
		daily.UpdatedAt = p.Now.UTC()
		daily.ExpireAt = p.Now.UTC().Add(DailyScoreTTL)

		now := p.Now.UTC()
		if err := tx.Set(evRef, LedgerEntry{
			RegionEpoch: creator.RegionEpoch, At: now, ExpireAt: now.Add(EventLedgerTTL),
			CreatorUID: p.CreatorUID, ActorUID: p.ActorUID, ContentID: p.ContentID, SourceID: p.SourceID,
			Kind: p.Kind, Day: p.Day, Delta: p.Delta,
		}); err != nil {
			return err
		}
		if dailyRef != nil {
			if err := tx.Set(dailyRef, eventCapDoc{Count: dailyCap.Count + 1, ExpireAt: now.Add(48 * time.Hour)}); err != nil {
				return err
			}
		}
		if planRef != nil {
			if err := tx.Set(planRef, eventCapDoc{Count: planCap.Count + 1, ExpireAt: now.Add(EventLedgerTTL)}); err != nil {
				return err
			}
		}
		if pairRef != nil {
			// Revocations never refund the pair cap: like/unlike loops burn it instead of farming points.
			if err := tx.Set(pairRef, eventCapDoc{Days: pairAfter(pairCap.Days, p), ExpireAt: now.Add(pairLimitTTL)}); err != nil {
				return err
			}
		}
		if orgRef != nil && !containsStr(orgCap.Beacons, p.ContentID) {
			if err := tx.Set(orgRef, eventCapDoc{Beacons: append(orgCap.Beacons, p.ContentID), ExpireAt: now.Add(48 * time.Hour)}); err != nil {
				return err
			}
		}
		if err := tx.Set(dailyRefDoc, daily); err != nil {
			return err
		}
		recorded = true
		return nil
	})
	return recorded, err
}

func capKeyIf(key string, on bool) string {
	if !on {
		return ""
	}
	return key
}

// RevokeScoreEvent takes back the first live award among eventKeys whose kind is in kinds.
func (r *FirestoreRepo) RevokeScoreEvent(ctx context.Context, eventKeys []string, kinds []EventKind) (bool, error) {
	var revoked bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		revoked = false
		for _, key := range eventKeys {
			ref := r.client.Collection(colEvents).Doc(key)
			snap, err := tx.Get(ref)
			if status.Code(err) == codes.NotFound {
				continue
			}
			if err != nil {
				return err
			}
			var le LedgerEntry
			if err := snap.DataTo(&le); err != nil {
				return err
			}
			if le.Revoked || le.CreatorUID == "" || !kindIn(le.Kind, kinds) {
				continue
			}
			ok, err := r.revokeInTx(tx, ref, le)
			revoked = ok
			return err
		}
		return nil
	})
	return revoked, err
}

// revokePage is how many awards RevokeContentEvents takes back in one transaction.
const revokePage = 100

// RevokeContentEvents takes the awards back a page at a time, each page in one transaction: DeletePost waits for this.
// Revoked awards are skipped on redelivery.
func (r *FirestoreRepo) RevokeContentEvents(ctx context.Context, postID string) (int, error) {
	if postID == "" {
		return 0, nil
	}
	n := 0
	for _, field := range []string{"contentId", "sourceId"} {
		base := r.client.Collection(colEvents).Where(field, "==", postID).OrderBy(firestore.DocumentID, firestore.Asc).Limit(revokePage)
		q := base
		for {
			docs, err := q.Documents(ctx).GetAll()
			if err != nil {
				return n, fmt.Errorf("rankings: list awards: %w", err)
			}
			var live []*firestore.DocumentRef
			for _, d := range docs {
				var entry LedgerEntry
				if err := d.DataTo(&entry); err != nil {
					return n, err
				}
				if !entry.Revoked {
					live = append(live, d.Ref)
				}
			}
			took, err := r.revokeAwards(ctx, live, postID)
			n += took
			if err != nil {
				return n, err
			}
			if len(docs) < revokePage {
				break
			}
			q = base.StartAfter(docs[len(docs)-1].Ref.ID)
		}
	}
	return n, nil
}

// revokeAwards takes back those of refs (at most revokePage) that postID still carries, in one transaction: each day is
// read and written once. All reads come before the writes.
func (r *FirestoreRepo) revokeAwards(ctx context.Context, refs []*firestore.DocumentRef, postID string) (took int, err error) {
	if len(refs) == 0 {
		return 0, nil
	}
	err = r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		took = 0
		snaps, err := tx.GetAll(refs)
		if err != nil {
			return err
		}
		var awards []*firestore.DocumentRef
		byDay := map[string][]LedgerEntry{}
		for _, s := range snaps {
			if !s.Exists() {
				continue
			}
			var le LedgerEntry
			if err := s.DataTo(&le); err != nil {
				return err
			}
			if le.Revoked || le.CreatorUID == "" || (le.ContentID != postID && le.SourceID != postID) {
				continue
			}
			awards = append(awards, s.Ref)
			id := dailyID(le.CreatorUID, le.Day, le.RegionEpoch)
			byDay[id] = append(byDay[id], le)
		}
		if len(awards) == 0 {
			return nil
		}
		var dayRefs []*firestore.DocumentRef
		for id := range byDay {
			dayRefs = append(dayRefs, r.client.Collection(colDaily).Doc(id))
		}
		days, err := tx.GetAll(dayRefs)
		if err != nil {
			return err
		}
		for _, s := range days {
			if !s.Exists() {
				continue
			}
			day, err := decodeDaily(s)
			if err != nil {
				return err
			}
			for _, le := range byDay[s.Ref.ID] {
				day.revoke(le)
			}
			if err := tx.Set(s.Ref, day); err != nil {
				return err
			}
		}
		for _, ref := range awards {
			if err := tx.Update(ref, []firestore.Update{{Path: "revoked", Value: true}}); err != nil {
				return err
			}
		}
		took = len(awards)
		return nil
	})
	if err != nil {
		return 0, fmt.Errorf("rankings: take back awards: %w", err)
	}
	return took, nil
}

// revokeInTx subtracts le.Delta from its day and marks the ledger entry revoked. Reads the day first (all reads
// before writes).
func (r *FirestoreRepo) revokeInTx(tx *firestore.Transaction, ref *firestore.DocumentRef, le LedgerEntry) (bool, error) {
	if err := r.subtractAward(tx, le); err != nil {
		return false, err
	}
	if err := tx.Update(ref, []firestore.Update{{Path: "revoked", Value: true}}); err != nil {
		return false, err
	}
	return true, nil
}

func kindIn(k EventKind, kinds []EventKind) bool {
	for _, v := range kinds {
		if v == k {
			return true
		}
	}
	return false
}

func (r *FirestoreRepo) GetCreatorWindowScore(ctx context.Context, uid string, days []string) (ScoreBreakdown, error) {
	if len(days) == 0 {
		return ScoreBreakdown{}, nil
	}
	prof, err := r.GetProfile(ctx, uid)
	if err != nil || prof == nil || !prof.OptedIn {
		return ScoreBreakdown{}, err
	}
	refs := make([]*firestore.DocumentRef, len(days))
	for i, d := range days {
		refs[i] = r.client.Collection(colDaily).Doc(dailyID(uid, d, prof.RegionEpoch))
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
		doc, err := decodeDaily(s)
		if err != nil {
			return ScoreBreakdown{}, err
		}
		if prof.CountsInRegion(doc.Day) && doc.RegionEpoch == prof.RegionEpoch && (doc.CityCode == "" || prof.CityCode == doc.CityCode) {
			total.Add(doc.Breakdown)
		}
	}
	return total, nil
}

func (r *FirestoreRepo) StreamDailyScoresInDays(ctx context.Context, days []string, fn func(DailyScore) error) error {
	if len(days) == 0 {
		return nil
	}
	minDay, maxDay := days[0], days[0]
	daySet := make(map[string]bool, len(days))
	for _, day := range days {
		daySet[day] = true
		minDay = min(day, minDay)
		maxDay = max(day, maxDay)
	}
	q := r.client.Collection(colDaily).Where("day", ">=", minDay).Where("day", "<=", maxDay).OrderBy("day", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc).
		// Everything but the tally's posts, which only a scoring write needs.
		Select("regionEpoch", "uid", "day", "countryCode", "stateCode", "cityCode", legacyCityCode, "breakdown", "updatedAt",
			"tally.people", "tally.partial")
	return eachPage(ctx, q, func(d *firestore.DocumentSnapshot) error {
		row, err := decodeDaily(d)
		if err != nil {
			return err
		}
		if daySet[row.Day] {
			return fn(row)
		}
		return nil
	})
}

func (r *FirestoreRepo) GetSnapshot(ctx context.Context, boardKey string) (*BoardSnapshot, error) {
	if stage := pinned(ctx).stage; stage != nil {
		return stage.prev[boardKey], nil
	}
	ed, err := r.current(ctx)
	if err != nil {
		return nil, err
	}
	snap, err := r.client.Collection(colSnapshots).Doc(ed.boardID(boardKey)).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, nil
		}
		return nil, fmt.Errorf("rankings: get snapshot %s: %w", boardKey, err)
	}
	b, err := decodeBoard(snap)
	if err != nil {
		return nil, fmt.Errorf("rankings: decode snapshot: %w", err)
	}
	if b.Generation != ed.generation {
		return nil, nil
	}
	return &b, nil
}

func (r *FirestoreRepo) PutSnapshot(ctx context.Context, snap BoardSnapshot) error {
	if stage := pinned(ctx).stage; stage != nil {
		stage.docs[snap.BoardKey] = snap
		return nil
	}
	_, err := r.client.Collection(colSnapshots).Doc(snap.BoardKey).Set(ctx, snap)
	return err
}

func (r *FirestoreRepo) RemoveFromSnapshot(ctx context.Context, boardKey, uid string) error {
	ed, err := r.current(ctx)
	if err != nil {
		return err
	}
	ref := r.client.Collection(colSnapshots).Doc(ed.boardID(boardKey))
	return r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return nil
			}
			return fmt.Errorf("rankings: get snapshot %s: %w", boardKey, err)
		}
		b, err := decodeBoard(snap)
		if err != nil {
			return fmt.Errorf("rankings: decode snapshot %s: %w", boardKey, err)
		}
		kept := b.Entries[:0:0]
		for _, e := range b.Entries {
			if e.UID != uid {
				kept = append(kept, e)
			}
		}
		if len(kept) == len(b.Entries) {
			return nil
		}
		b.Entries = kept
		b.ContentHash = snapshotHash(b)
		// Only what changed: writing all of b would put the new scope on a board stored under its old key, and
		// MigrateCityNames finds the old boards by their old scope.
		return tx.Update(ref, []firestore.Update{{Path: "entries", Value: b.Entries}, {Path: "contentHash", Value: b.ContentHash}})
	})
}

func (r *FirestoreRepo) GetUserRanks(ctx context.Context, uid string) (map[string]UserRankDoc, bool, error) {
	ed, err := r.current(ctx)
	if err != nil {
		return nil, false, err
	}
	snap, err := r.client.Collection(colUserRanks).Doc(ed.id(uid)).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, false, nil
		}
		return nil, false, logger.RedactErr(fmt.Errorf("rankings: get user ranks %s: %w", logger.HashUID(uid), err), uid)
	}
	var doc userRanksDoc
	if err := snap.DataTo(&doc); err != nil {
		return nil, false, logger.RedactErr(fmt.Errorf("rankings: decode user ranks %s: %w", logger.HashUID(uid), err), uid)
	}
	if doc.Generation != ed.generation {
		return nil, false, nil
	}
	ranks := make(map[string]UserRankDoc, len(doc.Ranks))
	for k, v := range doc.Ranks {
		k = currentBoardKey(k)
		v.UID, v.BoardKey, v.Scope = uid, k, currentScope(v.Scope)
		ranks[k] = v
	}
	return ranks, true, nil
}

// PutUserRanks writes one rankingsUserRanks/{uid} document per creator holding all of that creator's board ranks from
// this run (a whole-document Set: boards the creator left drop out).
func (r *FirestoreRepo) PutUserRanks(ctx context.Context, docs []UserRankDoc) error {
	grouped := groupUserRanks(docs)
	uids := make([]string, 0, len(grouped))
	for uid := range grouped {
		uids = append(uids, uid)
	}
	sort.Strings(uids)
	if stage := pinned(ctx).stage; stage != nil {
		return r.stageRanks(ctx, stage, grouped, uids)
	}
	const chunk = 400
	for i := 0; i < len(uids); i += chunk {
		b := store.NewFirestoreBatch(r.client)
		for _, uid := range uids[i:min(i+chunk, len(uids))] {
			b.Set(r.client.Collection(colUserRanks).Doc(uid), grouped[uid])
		}
		if err := b.Commit(ctx); err != nil {
			return err
		}
	}
	return nil
}

func groupUserRanks(docs []UserRankDoc) map[string]userRanksDoc {
	out := make(map[string]userRanksDoc)
	for _, d := range docs {
		g, ok := out[d.UID]
		if !ok {
			g = userRanksDoc{UID: d.UID, Ranks: map[string]UserRankDoc{}}
		}
		key := d.BoardKey
		d.UID, d.BoardKey = "", "" // implied by the document id and the map key
		if key != "" {             // an empty board key only makes sure the creator's document exists
			g.Ranks[key] = d
		}
		if d.UpdatedAt.After(g.UpdatedAt) {
			g.UpdatedAt, g.ExpireAt = d.UpdatedAt, d.ExpireAt
		}
		out[g.UID] = g
	}
	return out
}

// DeleteUserRanks removes uid's rank document, and any per-board documents an older rollup left.
func (r *FirestoreRepo) DeleteUserRanks(ctx context.Context, uid string) error {
	col := r.client.Collection(colUserRanks)
	if _, err := col.Doc(uid).Delete(ctx); err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: delete user rank: %w", err), uid)
	}
	for {
		docs, err := col.Where("uid", "==", uid).Select().Limit(purgeBatchLimit).Documents(ctx).GetAll()
		if err != nil {
			return logger.RedactErr(fmt.Errorf("rankings: list user ranks: %w", err), uid)
		}
		if len(docs) == 0 {
			return nil
		}
		b := store.NewFirestoreBatch(r.client)
		for _, d := range docs {
			b.Delete(d.Ref)
		}
		if err := b.Commit(ctx); err != nil {
			return logger.RedactErr(fmt.Errorf("rankings: delete user ranks: %w", err), uid)
		}
		if len(docs) < purgeBatchLimit {
			return nil
		}
	}
}

type leaseDoc struct {
	Holder string    `firestore:"holder"`
	Until  time.Time `firestore:"until"`
}

func (r *FirestoreRepo) AcquireLease(ctx context.Context, name, holder string, now time.Time, ttl time.Duration) (bool, error) {
	ref := r.client.Collection(colMeta).Doc(name)
	var got bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		got = false
		snap, err := tx.Get(ref)
		if err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		if err == nil {
			var l leaseDoc
			if err := snap.DataTo(&l); err != nil {
				return err
			}
			if l.Until.After(now) {
				return nil
			}
		}
		got = true
		return tx.Set(ref, leaseDoc{Holder: holder, Until: now.Add(ttl)})
	})
	return got, err
}

func (r *FirestoreRepo) ReleaseLease(ctx context.Context, name, holder string) error {
	ref := r.client.Collection(colMeta).Doc(name)
	return r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			return nil
		}
		if err != nil {
			return err
		}
		var l leaseDoc
		if err := snap.DataTo(&l); err != nil || l.Holder != holder {
			return err
		}
		return tx.Delete(ref)
	})
}

func (r *FirestoreRepo) GetRollupMeta(ctx context.Context) (*RollupMeta, error) {
	snap, err := r.client.Collection(colMeta).Doc("rollup").Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return nil, nil
		}
		return nil, fmt.Errorf("rankings: get rollup meta: %w", err)
	}
	var m RollupMeta
	if err := snap.DataTo(&m); err != nil {
		return nil, fmt.Errorf("rankings: decode rollup meta: %w", err)
	}
	for i, key := range m.Boards {
		m.Boards[i] = currentBoardKey(key)
	}
	return &m, nil
}

func (r *FirestoreRepo) PutRollupMeta(ctx context.Context, m RollupMeta) error {
	m.CityKeys = true
	if stage := pinned(ctx).stage; stage != nil {
		m.Generation, m.Slot = stage.generation, stage.slot
		return r.fenced(ctx, stage, func(tx *firestore.Transaction) error { return tx.Set(r.client.Collection(colMeta).Doc("rollup"), m) })
	}
	_, err := r.client.Collection(colMeta).Doc("rollup").Set(ctx, m)
	return err
}

const purgeBatchLimit = 400

// PurgeUser erases the caller's rankingsProfile, rankingsDaily, and rankingsUserRanks documents on account deletion.
func (r *FirestoreRepo) PurgeUser(ctx context.Context, uid string) error {
	if _, err := r.client.Collection(colProfiles).Doc(uid).Delete(ctx); err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: purge profile %s: %w", logger.HashUID(uid), err), uid)
	}
	if _, err := r.client.Collection(colUserRanks).Doc(uid).Delete(ctx); err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: purge user rank %s: %w", logger.HashUID(uid), err), uid)
	}
	if err := r.purgeAwards(ctx, uid); err != nil {
		return logger.RedactErr(fmt.Errorf("rankings: purge awards: %w", err), uid)
	}
	for _, col := range []string{colDaily, colUserRanks} {
		for {
			docs, err := r.client.Collection(col).Where("uid", "==", uid).Select().Limit(purgeBatchLimit).Documents(ctx).GetAll()
			if err != nil {
				return logger.RedactErr(fmt.Errorf("rankings: purge %s %s: %w", col, logger.HashUID(uid), err), uid)
			}
			if len(docs) == 0 {
				break
			}
			b := store.NewFirestoreBatch(r.client)
			for _, d := range docs {
				b.Delete(d.Ref)
			}
			if err := b.Commit(ctx); err != nil {
				return logger.RedactErr(fmt.Errorf("rankings: purge commit %s %s: %w", col, logger.HashUID(uid), err), uid)
			}
			if len(docs) < purgeBatchLimit {
				break
			}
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
	base := r.client.Collection(colDaily).Where("uid", "==", uid).OrderBy(firestore.DocumentID, firestore.Asc).Limit(100)
	q := base
	daily := []DailyScore{}
	for {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return err
		}
		for _, d := range docs {
			ds, err := decodeDaily(d)
			if err != nil {
				return err
			}
			daily = append(daily, ds)
		}
		if len(docs) < 100 {
			break
		}
		q = base.StartAfter(docs[len(docs)-1].Ref.ID)
	}
	weeks, err := r.GetWeeks(ctx, uid)
	if err != nil {
		return err
	}
	payload := map[string]any{
		"profile":     prof,
		"dailyScores": daily,
		"weekPlaces":  append([]WeekPlace{}, weeks...),
	}
	enc := json.NewEncoder(w)
	return enc.Encode(payload)
}

// Separate two moves on the same IST day. Older awards retain the original document ID.
func dailyID(uid, day, epoch string) string {
	if epoch == "" {
		return uid + "_" + day
	}
	return uid + "_" + day + "_" + epoch
}

// purgeAwards removes both sides of a personal award. If the departing account
// supplied the interaction, subtract it from the surviving creator exactly once.
// The caps are not refunded, so a withdrawal cannot reset another actor's limits.
func (r *FirestoreRepo) purgeAwards(ctx context.Context, uid string) error {
	for _, field := range []string{"creatorUid", "actorUid"} {
		for {
			docs, err := r.client.Collection(colEvents).Where(field, "==", uid).Select().Limit(100).Documents(ctx).GetAll()
			if err != nil {
				return err
			}
			for _, d := range docs {
				err = r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
					snap, err := tx.Get(d.Ref)
					if status.Code(err) == codes.NotFound {
						return nil
					}
					if err != nil {
						return err
					}
					var le LedgerEntry
					if err := snap.DataTo(&le); err != nil {
						return err
					}
					if le.ActorUID != uid && le.CreatorUID != uid {
						return nil
					}
					if le.ActorUID == uid && le.CreatorUID != "" && le.CreatorUID != uid && !le.Revoked {
						if err := r.subtractAward(tx, le); err != nil {
							return err
						}
					}
					return tx.Delete(d.Ref)
				})
				if err != nil {
					return err
				}
			}
			if len(docs) < 100 {
				break
			}
		}
	}
	return nil
}

func (r *FirestoreRepo) subtractAward(tx *firestore.Transaction, le LedgerEntry) error {
	dailyRef := r.client.Collection(colDaily).Doc(dailyID(le.CreatorUID, le.Day, le.RegionEpoch))
	snap, err := tx.Get(dailyRef)
	if err != nil && status.Code(err) != codes.NotFound {
		return err
	}
	if err == nil {
		daily, err := decodeDaily(snap)
		if err != nil {
			return err
		}
		daily.revoke(le)
		if err := tx.Set(dailyRef, daily); err != nil {
			return err
		}
	}
	return nil
}
