package beacons

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// The idempotency doc id is hashed with these rpc names.
const (
	rpcRequestToJoin        = "RequestToJoin"
	rpcWithdrawJoinRequest  = "WithdrawJoinRequest"
	rpcRespondToJoinRequest = "RespondToJoinRequest"
	rpcLeaveBeacon          = "LeaveBeacon"
	rpcRemoveParticipant    = "RemoveParticipant"
)

// participantDoc is beacons/{beaconId}/beaconParticipants/{uid}. uid is repeated as a field so the lifecycle sweep and
// collection-group reads see it; expireAt is the beacon's (its own TTL policy, R11).
type participantDoc struct {
	CheckedInAt time.Time `firestore:"checkedInAt,omitempty"`
	UID         string    `firestore:"uid"`
	State       string    `firestore:"state"`
	Note        string    `firestore:"note"`
	RequestedAt time.Time `firestore:"requestedAt"`
	RespondedAt time.Time `firestore:"respondedAt"`
	ExpireAt    time.Time `firestore:"expireAt"`
}

func (d participantDoc) participant(beaconID string) Participant {
	return Participant{BeaconID: beaconID, UID: d.UID, State: d.State, Note: d.Note, RequestedAt: d.RequestedAt, RespondedAt: d.RespondedAt, ExpireAt: d.ExpireAt}
}

// participantRef is beacons/{beaconId}/beaconParticipants/{uid}.
func (r *FirestoreRepo) participantRef(beaconID, uid string) *firestore.DocumentRef {
	return r.ref(beaconID).Collection(participantsSubcollection).Doc(uid)
}

// getBeacon reads beacons/{id} inside tx with no owner check: ErrNotFound when missing.
func (r *FirestoreRepo) getBeacon(ctx context.Context, tx *firestore.Transaction, id string) (beaconDoc, error) {
	snap, err := tx.Get(r.ref(id))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return beaconDoc{}, ErrNotFound
		}
		return beaconDoc{}, fmt.Errorf("beacons: get beacon: %w", err)
	}
	var d beaconDoc
	if err := snap.DataTo(&d); err != nil {
		return beaconDoc{}, fmt.Errorf("beacons: decode beacon: %w", err)
	}
	return d, nil
}

// getParticipantTx reads the row inside tx; exists is false when there is none.
func (r *FirestoreRepo) getParticipantTx(ctx context.Context, tx *firestore.Transaction, beaconID, uid string) (participantDoc, bool, error) {
	snap, err := tx.Get(r.participantRef(beaconID, uid))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return participantDoc{}, false, nil
		}
		return participantDoc{}, false, fmt.Errorf("beacons: get participant: %w", err)
	}
	var d participantDoc
	if err := snap.DataTo(&d); err != nil {
		return participantDoc{}, false, fmt.Errorf("beacons: decode participant: %w", err)
	}
	return d, true, nil
}

// countPending counts uid's live requests (membership rows whose pendingUntil, the beacon's endAt, is ahead of now),
// inside tx, stopping at limit (single-field range index, R10). A request on a beacon that ended stops counting.
func (r *FirestoreRepo) countPending(ctx context.Context, tx *firestore.Transaction, uid string, limit int, now time.Time) (int64, error) {
	q := r.client.Collection(usersCollection).Doc(uid).Collection(membershipsSubcollection).Where("pendingUntil", ">", now.UTC()).Limit(limit)
	res, err := q.NewAggregationQuery().WithCount("n").Transaction(tx).Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("beacons: count pending: %w", err)
	}
	var out struct {
		N int64 `firestore:"n"`
	}
	if err := res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("beacons: count decode: %w", err)
	}
	return out.N, nil
}

// stalePending returns, in input order, the ids among a requester's counted pending rows whose beacon can no longer
// answer the request (B08): missing from beacons (a nil entry or no entry: purged), CANCELLED, or ENDED at now. A
// cancel never touches the requesters' membership rows, so their pendingUntil (the beacon's endAt) kept them counted
// until the beacon would have ended.
func stalePending(ids []string, beacons map[string]*Beacon, now time.Time) []string {
	var out []string
	for _, id := range ids {
		b := beacons[id]
		if b == nil {
			out = append(out, id)
			continue
		}
		if s := b.EffectiveStatus(now); s == StatusCancelled || s == StatusEnded {
			out = append(out, id)
		}
	}
	return out
}

// reclaimPending runs only on the RequestToJoin refusal path (counted >= limit): it reads, inside tx, the <= limit
// rows countPending counted and their beacons (one GetAll, no new index) and returns how many rows were counted and
// which of them are stale (stalePending). The caller clears pendingUntil on the stale rows in the same transaction.
func (r *FirestoreRepo) reclaimPending(ctx context.Context, tx *firestore.Transaction, uid string, limit int, now time.Time) (int, []string, error) {
	q := r.client.Collection(usersCollection).Doc(uid).Collection(membershipsSubcollection).Where("pendingUntil", ">", now.UTC()).Limit(limit)
	snaps, err := tx.Documents(q).GetAll()
	if err != nil {
		return 0, nil, fmt.Errorf("beacons: list pending: %w", err)
	}
	if len(snaps) == 0 {
		return 0, nil, nil
	}
	ids := make([]string, 0, len(snaps))
	refs := make([]*firestore.DocumentRef, 0, len(snaps))
	for _, s := range snaps {
		ids = append(ids, s.Ref.ID)
		refs = append(refs, r.ref(s.Ref.ID))
	}
	beaconSnaps, err := tx.GetAll(refs)
	if err != nil {
		return 0, nil, fmt.Errorf("beacons: get pending beacons: %w", err)
	}
	found := make(map[string]*Beacon, len(beaconSnaps))
	for i, s := range beaconSnaps {
		if s == nil || !s.Exists() {
			continue
		}
		var d beaconDoc
		if err := s.DataTo(&d); err != nil {
			return 0, nil, fmt.Errorf("beacons: decode pending beacon: %w", err)
		}
		b := d.beacon(ids[i])
		found[ids[i]] = &b
	}
	return len(snaps), stalePending(ids, found, now), nil
}

// replayParticipation answers a replay of a participation write from the beacon and the target's row as they are now.
func (r *FirestoreRepo) replayParticipation(ctx context.Context, tx *firestore.Transaction, rec idempotency.Record) (ParticipantResult, error) {
	id, target := rec.Result["id"], rec.Result["uid"]
	if id == "" || target == "" {
		return ParticipantResult{}, ErrNotFound
	}
	d, err := r.getBeacon(ctx, tx, id)
	if err != nil {
		return ParticipantResult{}, err
	}
	pd, _, err := r.getParticipantTx(ctx, tx, id, target)
	if err != nil {
		return ParticipantResult{}, err
	}
	return ParticipantResult{Outcome: Replayed, Beacon: d.beacon(id), Participant: pd.participant(id)}, nil
}

// checkLive refuses a mutation on a CANCELLED or ENDED beacon.
func checkLive(d beaconDoc, id string, now time.Time) error {
	switch d.beacon(id).EffectiveStatus(now) {
	case StatusCancelled:
		return ErrCancelled
	case StatusEnded:
		return ErrEnded
	}
	return nil
}

func idemResult(beaconID, target string) map[string]string {
	return map[string]string{"id": beaconID, "uid": target}
}

// Request implements Repo (RequestToJoin). Reads, fresh and in order: idempotency, the beacon, the caller's row, the
// caller's pending count. Refusals write nothing: ErrOrganiser, ErrCancelled, ErrEnded, ErrAlreadyRequested, ErrFull,
// ErrPendingLimit, in that order. An ACCEPTED caller is Unchanged (idempotency doc only), also on a FULL beacon. Otherwise the row is (re)written REQUESTED
// with the note and the beacon's expireAt, the membership row becomes requester/requested/pending. At the pending cap
// the counted rows are re-checked (reclaimPending): those whose beacon was cancelled or is gone stop pending and do
// not count.
func (r *FirestoreRepo) Request(ctx context.Context, p RequestParams) (ParticipantResult, error) {
	if err := r.ready(); err != nil {
		return ParticipantResult{}, err
	}
	var res ParticipantResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = ParticipantResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				res, err = r.replayParticipation(ctx, tx, rec)
			}
			return err
		}
		d, err := r.getBeacon(ctx, tx, p.BeaconID)
		if err != nil {
			return err
		}
		if d.OrganiserID == p.UID {
			return ErrOrganiser
		}
		if err := checkLive(d, p.BeaconID, p.Now); err != nil {
			return err
		}
		// The caller's own row answers before FULL: an ACCEPTED caller re-requesting a full beacon is the no-op
		// success, a REQUESTED one already_requested (a full beacon is full of other people).
		pd, exists, err := r.getParticipantTx(ctx, tx, p.BeaconID, p.UID)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		if exists && pd.State == PStateRequested {
			return ErrAlreadyRequested
		}
		if exists && pd.State == PStateAccepted {
			r.putIdemResult(b, p.Now, p.UID, p.IdemKey, rpcRequestToJoin, p.RequestHash, idemResult(p.BeaconID, p.UID))
			if err := b.Err(); err != nil {
				return err
			}
			res = ParticipantResult{Outcome: Unchanged, Beacon: d.beacon(p.BeaconID), Participant: pd.participant(p.BeaconID)}
			return nil
		}
		if d.Status == string(StatusFull) {
			return ErrFull
		}
		if p.Precheck != nil {
			if err := p.Precheck(ctx); err != nil {
				return err
			}
		}
		n, err := r.countPending(ctx, tx, p.UID, p.MaxPending, p.Now)
		if err != nil {
			return err
		}
		if n >= int64(p.MaxPending) {
			// B08: requests on cancelled (or ended, or purged) beacons stop counting. Every read happens before
			// the first write; a request still at the limit is refused and the transaction writes nothing.
			counted, stale, err := r.reclaimPending(ctx, tx, p.UID, p.MaxPending, p.Now)
			if err != nil {
				return err
			}
			if counted-len(stale) >= p.MaxPending {
				return ErrPendingLimit
			}
			for _, id := range stale {
				b.Set(r.membershipRef(p.UID, id), map[string]any{"pendingUntil": firestore.Delete}, firestore.MergeAll)
			}
		}
		pd = participantDoc{UID: p.UID, CheckedInAt: pd.CheckedInAt, State: PStateRequested, Note: p.Note, RequestedAt: p.Now.UTC(), ExpireAt: d.ExpireAt}
		b.Set(r.participantRef(p.BeaconID, p.UID), pd)
		b.Set(r.membershipRef(p.UID, p.BeaconID), membershipDoc{
			BeaconID: p.BeaconID, Role: RoleRequester, State: PStateRequested, PendingUntil: d.EndAt, CommunityID: d.CommunityID, StartAt: d.StartAt, EndAt: d.EndAt,
			ExpireAt: d.ExpireAt,
		})
		r.putIdemResult(b, p.Now, p.UID, p.IdemKey, rpcRequestToJoin, p.RequestHash, idemResult(p.BeaconID, p.UID))
		if err := b.Err(); err != nil {
			return err
		}
		res = ParticipantResult{Outcome: Written, Beacon: d.beacon(p.BeaconID), Participant: pd.participant(p.BeaconID)}
		return nil
	})
	store.NoteTxnAttempts(ctx, "beacons_txn_contention", attempts)
	return res, err
}

// transitionRule is what one of Withdraw, Leave and Remove does.
type transitionRule struct {
	rpc string
	// owned: the caller must organise the beacon (Remove).
	owned bool
	// live: refuse ENDED and CANCELLED beacons (Leave, Remove); Withdraw is allowed on a dead beacon so a stale
	// request can always be cleared.
	live bool
	// self: the caller acts on their own row (Withdraw, Leave), the way out of a plan, which the service does not gate on
	// visibility: no row is ErrNotFound and a row in another state is notIn, both checked before the live check, so a
	// caller learns nothing about the beacon beyond their own row (not even that it ended).
	self     bool
	from, to string
	notIn    error
}

// Withdraw implements Repo (WithdrawJoinRequest): the caller's REQUESTED row becomes WITHDRAWN and its membership row
// stops being pending, on a live, ended or cancelled beacon alike; no row is ErrNotFound, any other state is
// ErrNotRequested.
func (r *FirestoreRepo) Withdraw(ctx context.Context, p StateParams) (ParticipantResult, error) {
	return r.transition(ctx, p, transitionRule{rpc: rpcWithdrawJoinRequest, self: true, from: PStateRequested, to: PStateWithdrawn, notIn: ErrNotRequested})
}

// Leave implements Repo (LeaveBeacon): the caller's ACCEPTED row becomes LEFT, the beacon's acceptedCount drops and a
// FULL beacon reopens; no row is ErrNotFound (before the live check), any other state is ErrNotParticipant.
func (r *FirestoreRepo) Leave(ctx context.Context, p StateParams) (ParticipantResult, error) {
	return r.transition(ctx, p, transitionRule{rpc: rpcLeaveBeacon, self: true, live: true, from: PStateAccepted, to: PStateLeft, notIn: ErrNotParticipant})
}

// Remove implements Repo (RemoveParticipant): the organiser moves the target's ACCEPTED row to REMOVED with the same
// count rules as Leave; any other caller is ErrNotOrganiser.
func (r *FirestoreRepo) Remove(ctx context.Context, p StateParams) (ParticipantResult, error) {
	return r.transition(ctx, p, transitionRule{rpc: rpcRemoveParticipant, owned: true, live: true, from: PStateAccepted, to: PStateRemoved, notIn: ErrNotParticipant})
}

// transition is the shared body of Withdraw, Leave and Remove: idempotency, the beacon (owner-checked when owned), the
// target's row (missing on a self rule: ErrNotFound), the live check when the rule asks for it, the row in `from` (else
// notIn), then the row to `to`, the
// membership row no longer pending, and, when leaving an ACCEPTED seat, the beacon's count and status.
func (r *FirestoreRepo) transition(ctx context.Context, p StateParams, rule transitionRule) (ParticipantResult, error) {
	rpc, owned, from, to, notIn := rule.rpc, rule.owned, rule.from, rule.to, rule.notIn
	if err := r.ready(); err != nil {
		return ParticipantResult{}, err
	}
	var res ParticipantResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = ParticipantResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				res, err = r.replayParticipation(ctx, tx, rec)
			}
			return err
		}
		var d beaconDoc
		if owned {
			d, err = r.getOwned(ctx, tx, p.UID, p.BeaconID)
		} else {
			d, err = r.getBeacon(ctx, tx, p.BeaconID)
		}
		if err != nil {
			return err
		}
		pd, exists, err := r.getParticipantTx(ctx, tx, p.BeaconID, p.TargetUID)
		if err != nil {
			return err
		}
		if rule.self && !exists {
			return ErrNotFound
		}
		// A self rule answers the caller's own row before the beacon's state: a terminal row is notIn even on an ended
		// or cancelled beacon (Remove keeps live first).
		if rule.self && pd.State != from {
			return notIn
		}
		if rule.live {
			if err := checkLive(d, p.BeaconID, p.Now); err != nil {
				return err
			}
		}
		if !exists || pd.State != from {
			return notIn
		}
		b := store.NewFirestoreTxBatch(tx)
		now := p.Now.UTC()
		pd.State = to
		b.Update(r.participantRef(p.BeaconID, p.TargetUID), []firestore.Update{{Path: "state", Value: to}})
		b.Set(r.membershipRef(p.TargetUID, p.BeaconID), map[string]any{"state": to, "pendingUntil": firestore.Delete}, firestore.MergeAll)
		if from == PStateAccepted {
			d.AcceptedCount = max(d.AcceptedCount-1, 0)
			d.Status, d.UpdatedAt = string(liveStatus(d.AcceptedCount, d.OpenSpots)), now
			b.Update(r.ref(p.BeaconID), []firestore.Update{
				{Path: "acceptedCount", Value: d.AcceptedCount},
				{Path: "status", Value: d.Status},
				{Path: "updatedAt", Value: now},
			})
		}
		r.putIdemResult(b, p.Now, p.UID, p.IdemKey, rpc, p.RequestHash, idemResult(p.BeaconID, p.TargetUID))
		if err := b.Err(); err != nil {
			return err
		}
		res = ParticipantResult{Outcome: Written, Beacon: d.beacon(p.BeaconID), Participant: pd.participant(p.BeaconID)}
		return nil
	})
	store.NoteTxnAttempts(ctx, "beacons_txn_contention", attempts)
	return res, err
}

// Respond implements Repo (RespondToJoinRequest). Reads: idempotency (a hit replays; only a miss runs p.Precheck), the
// beacon (owner-checked), the target's row
// (REQUESTED else ErrNotRequested). ACCEPT at capacity is ErrFull and writes nothing; two racing accepts both read and
// write the beacon, so only one commits. Otherwise the row becomes ACCEPTED (respondedAt) with the beacon's count and
// status, or DECLINED; the membership row follows.
func (r *FirestoreRepo) Respond(ctx context.Context, p RespondParams) (ParticipantResult, error) {
	if err := r.ready(); err != nil {
		return ParticipantResult{}, err
	}
	var res ParticipantResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = ParticipantResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				res, err = r.replayParticipation(ctx, tx, rec)
			}
			return err
		}
		d, err := r.getOwned(ctx, tx, p.UID, p.BeaconID)
		if err != nil {
			return err
		}
		if err := checkLive(d, p.BeaconID, p.Now); err != nil {
			return err
		}
		if p.Precheck != nil {
			if err := p.Precheck(ctx, tx, d.CommunityID); err != nil {
				return err
			}
		}
		pd, exists, err := r.getParticipantTx(ctx, tx, p.BeaconID, p.TargetUID)
		if err != nil {
			return err
		}
		if !exists || pd.State != PStateRequested {
			return ErrNotRequested
		}
		b := store.NewFirestoreTxBatch(tx)
		now := p.Now.UTC()
		pd.RespondedAt = now
		if p.Accept {
			if d.AcceptedCount >= d.OpenSpots {
				return ErrFull
			}
			pd.State = PStateAccepted
			d.AcceptedCount++
			d.Status, d.UpdatedAt = string(liveStatus(d.AcceptedCount, d.OpenSpots)), now
			b.Update(r.ref(p.BeaconID), []firestore.Update{
				{Path: "acceptedCount", Value: d.AcceptedCount},
				{Path: "status", Value: d.Status},
				{Path: "updatedAt", Value: now},
			})
			b.Set(r.membershipRef(p.TargetUID, p.BeaconID), map[string]any{"role": RoleParticipant, "state": PStateAccepted, "pendingUntil": firestore.Delete}, firestore.MergeAll)
		} else {
			pd.State = PStateDeclined
			b.Set(r.membershipRef(p.TargetUID, p.BeaconID), map[string]any{"state": PStateDeclined, "pendingUntil": firestore.Delete}, firestore.MergeAll)
		}
		b.Update(r.participantRef(p.BeaconID, p.TargetUID), []firestore.Update{
			{Path: "state", Value: pd.State},
			{Path: "respondedAt", Value: now},
		})
		r.putIdemResult(b, p.Now, p.UID, p.IdemKey, rpcRespondToJoinRequest, p.RequestHash, idemResult(p.BeaconID, p.TargetUID))
		if err := b.Err(); err != nil {
			return err
		}
		res = ParticipantResult{Outcome: Written, Beacon: d.beacon(p.BeaconID), Participant: pd.participant(p.BeaconID)}
		return nil
	})
	store.NoteTxnAttempts(ctx, "beacons_txn_contention", attempts)
	return res, err
}
