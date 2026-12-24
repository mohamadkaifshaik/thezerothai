package lists

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/namekey"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// listsCollection is the one collection this module owns. Only lists.FirestoreRepo touches it. It has a
	// row (apiserver/lifecycle_collections_guard_test.go), the `lists` eraser step and the `lists` export section.
	listsCollection = "lists"

	// The idempotency doc id is hashed with these rpc names.
	rpcCreateList = "CreateList"
	rpcUpdateList = "UpdateList"
	rpcDeleteList = "DeleteList"
)

// listDoc is lists/{listId}. memberIds is always written as an array (never null) and stays indexed: the
// eraser's `memberIds array-contains uid` query needs the automatic array index, so firestore.indexes.json has no override.
type listDoc struct {
	OwnerID string `firestore:"ownerId"`
	Name    string `firestore:"name"`
	// NameLower is namekey.Fold(Name), the SearchLists prefix key (F20): written by Create and by every rename in Update.
	// A list created before the field has none until `opsctl search backfill-name-keys` (no query matches it until then).
	NameLower   string   `firestore:"nameLower,omitempty"`
	Description string   `firestore:"description"`
	IsPrivate   bool     `firestore:"isPrivate"`
	Topic       Topic    `firestore:"topic,omitempty"`
	MemberIDs   []string `firestore:"memberIds"`
	Hidden      bool     `firestore:"hidden,omitempty"`
	// FollowerCount is moved only by the follow transactions (Increment) and the recount: writes here never set it.
	FollowerCount int64     `firestore:"followerCount"`
	CreatedAt     time.Time `firestore:"createdAt"`
	UpdatedAt     time.Time `firestore:"updatedAt"`
}

func (d listDoc) list(id string) List {
	return List{
		ID: id, OwnerID: d.OwnerID, Name: d.Name, NameLower: d.NameLower, Description: d.Description, IsPrivate: d.IsPrivate, Topic: d.Topic,
		MemberIDs: slices.Clone(d.MemberIDs), Hidden: d.Hidden, FollowerCount: int(d.FollowerCount), CreatedAt: d.CreatedAt, UpdatedAt: d.UpdatedAt,
	}
}

func (l List) header() Header {
	return Header{ID: l.ID, Name: l.Name, Description: l.Description, IsPrivate: l.IsPrivate, Topic: l.Topic, MemberCount: len(l.MemberIDs), FollowerCount: l.FollowerCount}
}

// FirestoreRepo is the Firestore implementation of Repo, and the page source of the eraser and the exporter.
type FirestoreRepo struct {
	client *firestore.Client
	quotas *quota.Store
	idem   *idempotency.Store
	now    func() time.Time
	// txProfiles reads the target's users document inside the AddMember transaction (/ L-4). SetTxProfiles wires it.
	txProfiles identity.TxProfiles
	hot        *hotcount.Counter // see SetHotFollowers
}

// FollowersFamily is lists/{id}.followerCount for pkg/platform/hotcount.
var FollowersFamily = hotcount.Family{Name: "listFollowers", Collection: listsCollection, Field: "followerCount"}

// SetHotFollowers takes the follows and unfollows of a very popular list off its document (HOT_SOCIAL_COUNTER_THRESHOLD);
// nil is off.
func (r *FirestoreRepo) SetHotFollowers(c *hotcount.Counter) { r.hot = c }

// addFollower appends one followerCount change of a list read in the same transaction at known followers.
func (r *FirestoreRepo) addFollower(b store.Batch, id string, delta, known int) {
	if r.hot.Hot(int64(known)) {
		r.hot.Stage(b, id, int64(delta))
		return
	}
	b.Update(r.ref(id), []firestore.Update{{Path: "followerCount", Value: firestore.Increment(delta)}})
}

var _ Repo = (*FirestoreRepo)(nil)

// NewFirestoreRepo builds the repository on the process's one Firestore client. quotas and idem are the shared stores; a
// repo built without them (the lifecycle tests) can still erase and export.
func NewFirestoreRepo(client *firestore.Client, quotas *quota.Store, idem *idempotency.Store) *FirestoreRepo {
	return &FirestoreRepo{client: client, quotas: quotas, idem: idem, now: time.Now}
}

// SetTxProfiles wires the fresh, uncached status read AddMember makes of a target who is not already a member (graph
// precedent). apiserver and the integration tests call it; without it a real add fails closed.
func (r *FirestoreRepo) SetTxProfiles(p identity.TxProfiles) { r.txProfiles = p }

func (r *FirestoreRepo) col() *firestore.CollectionRef { return r.client.Collection(listsCollection) }

func (r *FirestoreRepo) ref(id string) *firestore.DocumentRef { return r.col().Doc(id) }

func (r *FirestoreRepo) ready() error {
	if r == nil || r.client == nil || r.quotas == nil || r.idem == nil {
		return errors.New("lists: repo is not fully wired")
	}
	return nil
}

// run is one list transaction with bounded re-runs. A same-key request that committed first leaves AlreadyExists on this
// one's idempotency Create; the transaction is run once more, finds the record and replays it.
func (r *FirestoreRepo) run(ctx context.Context, fn store.TxnFunc) (int, error) {
	return store.RunIdempotentTransaction(ctx, r.client, fn)
}

// headerResult is the Result map of an idempotency record: the list id only (security review L-3). A record outlives the
// list by up to about 48 h (24 h TTL plus deletion lag), so it must not keep the name, description or private flag of a list
// the owner deleted or an account erasure removed. A replay re-reads the list (replayHeader).
func headerResult(h Header) map[string]string { return map[string]string{"id": h.ID} }

// replayHeader answers a replay of Create, Update, AddMember or RemoveMember from the list as it is now: 1 fresh read in tx
// (the list, owner-checked). A list deleted since, or a record without an id, is ErrNotFound. Records written earlier
// carry the full header; only their id is used.
func (r *FirestoreRepo) replayHeader(ctx context.Context, tx *firestore.Transaction, uid string, rec idempotency.Record) (Header, error) {
	id := rec.Result["id"]
	if id == "" {
		return Header{}, ErrNotFound
	}
	d, err := r.getOwned(ctx, tx, uid, id)
	if err != nil {
		return Header{}, err
	}
	return d.list(id).header(), nil
}

// putIdem appends the TTL'd idempotency document of rpc, holding the answer, to b (same atomic unit as the effect).
func (r *FirestoreRepo) putIdem(b store.Batch, uid, key, rpc, hash string, result map[string]string) {
	r.idem.Put(b, key, idempotency.Record{
		UID: uid, RPC: rpc, RequestHash: hash, Result: result, ExpireAt: r.now().UTC().Add(idempotency.TTL),
	})
}

// lookup reads the idempotency document in tx. found with a nil error is a replay; found with ErrKeyReused is a
// record that belongs to another request body; not found means the caller proceeds.
func (r *FirestoreRepo) lookup(ctx context.Context, tx *firestore.Transaction, key, hash string) (rec idempotency.Record, found bool, err error) {
	rec, err = r.idem.Get(ctx, tx, key)
	switch {
	case err == nil:
		if rec.RequestHash != hash {
			return rec, true, ErrKeyReused
		}
		return rec, true, nil
	case errors.Is(err, idempotency.ErrNotFound):
		return rec, false, nil
	default:
		return rec, false, fmt.Errorf("lists: idempotency lookup: %w", err)
	}
}

// countOwned counts uid's lists inside tx, stopping at max (the cap check is exact: n >= max means full). An aggregation
// is invisible to the store wrappers.
func (r *FirestoreRepo) countOwned(ctx context.Context, tx *firestore.Transaction, uid string, limit int) (int64, error) {
	return txCount(ctx, tx, r.col().Where("ownerId", "==", uid).Limit(limit), "count owned")
}

// txCount runs a count() aggregation of q inside tx; what names it in errors.
func txCount(ctx context.Context, tx *firestore.Transaction, q firestore.Query, what string) (int64, error) {
	res, err := q.NewAggregationQuery().WithCount("n").Transaction(tx).Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("lists: %s: %w", what, err)
	}
	var out struct {
		N int64 `firestore:"n"`
	}
	if err := res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("lists: %s decode: %w", what, err)
	}
	return out.N, nil
}

// Create implements Repo: one transaction. Reads, fresh and in this order: idempotency/{hash} (a
// replay returns here), quotas/{uid}, count() of the owner's lists. Writes: Create the list, Create the
// idempotency document, and quotas/{uid} rewritten unchanged. The cap is exact because every create by one user reads and
// writes quotas/{uid}: of two racing creates only one commits, and the retry of the other counts the winner's list. At
// the cap nothing is written.
func (r *FirestoreRepo) Create(ctx context.Context, p CreateParams) (CreateResult, error) {
	if err := r.ready(); err != nil {
		return CreateResult{}, err
	}
	var res CreateResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = CreateResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				h, herr := r.replayHeader(ctx, tx, p.UID, rec)
				if herr != nil {
					return herr
				}
				res = CreateResult{Outcome: Replayed, Header: h}
			}
			return err
		}
		qrec, err := r.quotas.Get(ctx, tx, p.UID)
		if err != nil {
			return fmt.Errorf("lists: create lock read: %w", err)
		}
		n, err := r.countOwned(ctx, tx, p.UID, p.MaxPerUser)
		if err != nil {
			return err
		}
		if n >= int64(p.MaxPerUser) {
			return ErrListLimit
		}
		b := store.NewFirestoreTxBatch(tx)
		quota.Touch(b, r.quotas.Ref(p.UID), qrec) // counts nothing; it makes racing creates conflict (above)
		now := r.now().UTC()
		doc := listDoc{
			OwnerID: p.UID, Name: p.Name, NameLower: namekey.Fold(p.Name), Description: p.Description, IsPrivate: p.IsPrivate, Topic: p.Topic,
			MemberIDs: []string{}, FollowerCount: 0, CreatedAt: now, UpdatedAt: now,
		}
		l := doc.list(p.ID)
		b.Create(r.ref(p.ID), doc)
		r.putIdem(b, p.UID, p.IdemKey, rpcCreateList, p.RequestHash, headerResult(l.header()))
		if err := b.Err(); err != nil {
			return err
		}
		res = CreateResult{Outcome: Written, Header: l.header(), List: &l}
		return nil
	})
	store.NoteTxnAttempts(ctx, "lists_txn_contention", attempts)
	return res, err
}

// getOwned reads lists/{id} inside tx and decodes it, or ErrNotFound when it is missing or not uid's. The two are
// indistinguishable to every caller.
func (r *FirestoreRepo) getOwned(ctx context.Context, tx *firestore.Transaction, uid, id string) (listDoc, error) {
	snap, err := tx.Get(r.ref(id))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return listDoc{}, ErrNotFound
		}
		return listDoc{}, fmt.Errorf("lists: get list: %w", err)
	}
	var d listDoc
	if err := snap.DataTo(&d); err != nil {
		return listDoc{}, fmt.Errorf("lists: decode list: %w", err)
	}
	if d.OwnerID != uid {
		return listDoc{}, ErrNotFound
	}
	return d, nil
}

// Update implements Repo: one transaction. Reads, fresh: idempotency (a replay returns), the list. The
// list changes through a field-level Update (it fails on a missing document, never a Set, so a write can not recreate a
// deleted list): the list and idempotency document are written, or only the idempotency document when no set field differs from what is stored. A missing, foreign or
// deleted list is ErrNotFound and writes nothing (an error is not recorded).
func (r *FirestoreRepo) Update(ctx context.Context, p UpdateParams) (UpdateResult, error) {
	if err := r.ready(); err != nil {
		return UpdateResult{}, err
	}
	var res UpdateResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = UpdateResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				h, herr := r.replayHeader(ctx, tx, p.UID, rec)
				if herr != nil {
					return herr
				}
				res = UpdateResult{Outcome: Replayed, Header: h}
			}
			return err
		}
		d, err := r.getOwned(ctx, tx, p.UID, p.ListID)
		if err != nil {
			return err
		}
		var updates []firestore.Update
		nameChanged := false
		if p.Name != nil && *p.Name != d.Name {
			updates = append(updates, firestore.Update{Path: "name", Value: *p.Name},
				firestore.Update{Path: namekey.Field, Value: namekey.Fold(*p.Name)}) // a rename rewrites the search key
			d.Name, d.NameLower, nameChanged = *p.Name, namekey.Fold(*p.Name), true
		}
		if p.Description != nil && *p.Description != d.Description {
			updates = append(updates, firestore.Update{Path: "description", Value: *p.Description})
			d.Description = *p.Description
		}
		if p.IsPrivate != nil && *p.IsPrivate != d.IsPrivate {
			updates = append(updates, firestore.Update{Path: "isPrivate", Value: *p.IsPrivate})
			d.IsPrivate = *p.IsPrivate
		}
		if p.Topic != nil && *p.Topic != d.Topic {
			updates = append(updates, firestore.Update{Path: "topic", Value: *p.Topic})
			d.Topic = *p.Topic
		}
		b := store.NewFirestoreTxBatch(tx)
		outcome := Unchanged
		if len(updates) > 0 {
			d.UpdatedAt = r.now().UTC()
			updates = append(updates, firestore.Update{Path: "updatedAt", Value: d.UpdatedAt})
			b.Update(r.ref(p.ListID), updates) // an Update never creates a document: a deleted list stays deleted
			outcome = Written
		}
		l := d.list(p.ListID)
		r.putIdem(b, p.UID, p.IdemKey, rpcUpdateList, p.RequestHash, headerResult(l.header()))
		if err := b.Err(); err != nil {
			return err
		}
		res = UpdateResult{Outcome: outcome, Header: l.header(), List: &l, NameChanged: nameChanged}
		return nil
	})
	store.NoteTxnAttempts(ctx, "lists_txn_contention", attempts)
	return res, err
}

// Delete implements Repo: one transaction. Reads, fresh: idempotency (a replay returns), the list. The
// owner's list is deleted with an Exists precondition and the idempotency document is written. A
// list that is missing or not the caller's is success with no effect: the idempotency document is still written, so a late
// retry replays (the DeletePost precedent).
func (r *FirestoreRepo) Delete(ctx context.Context, p DeleteParams) (DeleteResult, error) {
	if err := r.ready(); err != nil {
		return DeleteResult{}, err
	}
	var res DeleteResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = DeleteResult{}
		rec, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash)
		if found || err != nil {
			if err == nil {
				// The original call's answer: a retry after a lost response still completes the marker sweep below.
				res = DeleteResult{Outcome: Replayed, Deleted: rec.Result["deleted"] == "true"}
			}
			return err
		}
		_, gerr := r.getOwned(ctx, tx, p.UID, p.ListID)
		if gerr != nil && !errors.Is(gerr, ErrNotFound) {
			return gerr
		}
		b := store.NewFirestoreTxBatch(tx)
		deleted := gerr == nil
		if deleted {
			b.Delete(r.ref(p.ListID), firestore.Exists)
		}
		r.putIdem(b, p.UID, p.IdemKey, rpcDeleteList, p.RequestHash, map[string]string{"deleted": strconv.FormatBool(deleted)})
		if err := b.Err(); err != nil {
			return err
		}
		res = DeleteResult{Outcome: Unchanged, Deleted: deleted}
		if deleted {
			res.Outcome = Written
		}
		return nil
	})
	store.NoteTxnAttempts(ctx, "lists_txn_contention", attempts)
	if err != nil {
		return res, err
	}
	if res.Deleted {
		// The list is gone: its follow markers go with it (erasure). Runs after the commit; a failure is returned so the
		// retry (a replay with Deleted) repeats the sweep, which is idempotent.
		if _, serr := r.deleteFollowMarkers(ctx, p.ListID); serr != nil {
			return res, serr
		}
	}
	return res, nil
}
