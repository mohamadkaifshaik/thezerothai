// Package hotcount takes the writes of a very popular counter off its document. Firestore sustains about one write a second
// on one document, so an account, community or list that gains followers faster than that makes the follows themselves
// contend and fail, not just the count.
//
// A counter below the threshold is written as before: a plain Increment on the parent. At or past it, a write goes to one of
// Shards documents of one top-level collection instead:
//
//	hotCounters/{family}_{parentId}_{shard}  {family, id, n}   n is the change not yet on the parent
//
// and Fold, on a cron tick, moves every such document onto its parent: one transaction reads the document, deletes it and
// Increments the parent by its n. The parent's field stays the source of truth and other writers may still Increment it, so
// the sum of the field and the pending documents is exact at every moment, a stale hot or cold decision is harmless, and a
// repeated or overlapping fold moves nothing twice. A pending document IS the note that there is work: there is no marker to
// lose, and an idle fold is one empty query. A parent that is gone takes its pending documents with it.
//
// What a caller must know: the shown count of a hot parent lags by up to one tick, and a write to a shard carries no
// precondition on the parent. A caller that relied on the plain Update failing for a missing parent reads the parent in its
// transaction instead.
package hotcount

import (
	"context"
	"errors"
	"fmt"
	"math/rand/v2"
	"strconv"

	"cloud.google.com/go/firestore"
	"golang.org/x/sync/errgroup"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// Collection holds the pending changes (lifecycle table: ids and counts, removed by the fold within a tick or two).
	Collection = "hotCounters"
	// Shards is the number of documents one hot counter is spread over: about 10 changes a second.
	Shards = 10
	// foldPage is how many pending documents one query of Fold reads; foldWorkers how many parents fold at the same time.
	foldPage    = 200
	foldWorkers = 5
)

// Family is one counter: Field of the documents of Collection. Name is stored in every pending document, so it never
// changes once used.
type Family struct {
	Name       string
	Collection string
	Field      string
}

// Counter writes one family's hot changes. A nil Counter is always cold.
type Counter struct {
	client    *firestore.Client
	family    Family
	threshold int64
}

// New returns the counter of f that is hot at threshold or more; 0 or less is never hot.
func New(client *firestore.Client, f Family, threshold int64) *Counter {
	return &Counter{client: client, family: f, threshold: threshold}
}

// Hot reports whether a change of a counter that was last seen at known goes to the shards.
func (c *Counter) Hot(known int64) bool { return c != nil && c.threshold > 0 && known >= c.threshold }

// Stage appends one write to b that adds delta to a random pending document of id. Call it only when Hot said so.
func (c *Counter) Stage(b store.Batch, id string, delta int64) {
	b.Set(ref(c.client, c.family, id, rand.IntN(Shards)), map[string]any{ //nolint:gosec // G404: spreads load, not a secret
		"family": c.family.Name, "id": id, "n": firestore.Increment(delta),
	}, firestore.MergeAll)
}

// StageDrop appends the blind deletes of every pending document of id (Shards writes, no read), for the code that deletes the
// parent itself. The fold would remove them too, a tick later.
func StageDrop(b store.Batch, client *firestore.Client, f Family, id string) {
	for i := range Shards {
		b.Delete(ref(client, f, id, i))
	}
}

type pendingDoc struct {
	Family string `firestore:"family"`
	ID     string `firestore:"id"`
	N      int64  `firestore:"n"`
}

func ref(client *firestore.Client, f Family, id string, shard int) *firestore.DocumentRef {
	return client.Collection(Collection).Doc(f.Name + "_" + id + "_" + strconv.Itoa(shard))
}

// Pending sums the changes of f's counter of id that are not on the parent yet, and names the documents that hold them, for
// a repair that sets the count: in the transaction that writes the counted value, it deletes them (they are counted already).
// tx may be nil for a plain read. Shards reads.
func Pending(ctx context.Context, client *firestore.Client, tx *firestore.Transaction, f Family, id string) (int64, []*firestore.DocumentRef, error) {
	refs := make([]*firestore.DocumentRef, Shards)
	for i := range refs {
		refs[i] = ref(client, f, id, i)
	}
	var snaps []*firestore.DocumentSnapshot
	var err error
	if tx != nil {
		snaps, err = tx.GetAll(refs)
	} else {
		snaps, err = client.GetAll(ctx, refs)
	}
	if err != nil {
		return 0, nil, fmt.Errorf("hotcount: read pending: %w", err)
	}
	var sum int64
	var held []*firestore.DocumentRef
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		var d pendingDoc
		if err := s.DataTo(&d); err != nil {
			return 0, nil, fmt.Errorf("hotcount: decode pending: %w", err)
		}
		sum += d.N
		held = append(held, s.Ref)
	}
	return sum, held, nil
}

// Result is what one Fold did (counts only).
type Result struct {
	Folded    int  // pending documents moved onto their parent
	Gone      int  // pending documents removed because the parent is gone
	Contended int  // left for the next run
	More      bool // stopped at the deadline with documents left
}

// Fold moves every pending document of families onto its parent, until none is left or ctx ends (which is not an error).
// Documents of one parent fold one after the other, so a parent takes one write at a time. A document of a family not named
// is an error, and stays.
func Fold(ctx context.Context, client *firestore.Client, families ...Family) (Result, error) {
	byName := make(map[string]Family, len(families))
	for _, f := range families {
		byName[f.Name] = f
	}
	var res Result
	var errs []error
	q := client.Collection(Collection).OrderBy(firestore.DocumentID, firestore.Asc).Limit(foldPage)
	for page := q; ; {
		if ctx.Err() != nil {
			res.More = true
			return res, errors.Join(errs...)
		}
		docs, err := page.Documents(ctx).GetAll()
		if err != nil {
			if ctx.Err() != nil {
				res.More = true
				return res, errors.Join(errs...)
			}
			return res, errors.Join(append(errs, fmt.Errorf("hotcount: pending query: %w", err))...)
		}
		pr, err := foldDocs(ctx, client, byName, docs)
		res.Folded, res.Gone, res.Contended, res.More = res.Folded+pr.Folded, res.Gone+pr.Gone, res.Contended+pr.Contended, res.More || pr.More
		if err != nil {
			errs = append(errs, err)
		}
		if len(docs) < foldPage {
			return res, errors.Join(errs...)
		}
		page = q.StartAfter(docs[len(docs)-1])
	}
}

type outcome int

const (
	folded outcome = iota
	gone
	contended
	vanished // another run took it
	unreached
)

func foldDocs(ctx context.Context, client *firestore.Client, families map[string]Family, docs []*firestore.DocumentSnapshot) (Result, error) {
	type parent struct{ family, id string }
	groups := map[parent][]int{}
	outcomes, errs := make([]outcome, len(docs)), make([]error, len(docs))
	for i, s := range docs {
		var d pendingDoc
		if err := s.DataTo(&d); err != nil || d.ID == "" {
			outcomes[i], errs[i] = unreached, errors.New("hotcount: malformed pending document")
			continue
		}
		if _, ok := families[d.Family]; !ok {
			outcomes[i], errs[i] = unreached, fmt.Errorf("hotcount: unknown family %q", d.Family)
			continue
		}
		k := parent{d.Family, d.ID}
		groups[k] = append(groups[k], i)
	}
	var g errgroup.Group
	g.SetLimit(foldWorkers)
	for k, idx := range groups {
		g.Go(func() error {
			f := families[k.family]
			for _, i := range idx {
				outcomes[i], errs[i] = foldOne(ctx, client, client.Collection(f.Collection).Doc(k.id), f.Field, docs[i].Ref)
			}
			return nil
		})
	}
	_ = g.Wait() // never an error: they are in errs
	var res Result
	var failed []error
	for i, o := range outcomes {
		switch {
		case errs[i] != nil:
			failed = append(failed, errs[i])
		case o == folded:
			res.Folded++
		case o == gone:
			res.Gone++
		case o == contended:
			res.Contended++
		case o == unreached:
			res.More = true
		}
	}
	return res, errors.Join(failed...)
}

// foldOne moves one pending document. The parent is read in the same transaction only when the plain Increment, which
// requires it to exist, has failed.
func foldOne(ctx context.Context, client *firestore.Client, parent *firestore.DocumentRef, field string, pending *firestore.DocumentRef) (outcome, error) {
	run := func(checkParent bool) (outcome, error) {
		out := folded
		_, err := store.RunTransaction(ctx, client, func(_ context.Context, tx *firestore.Transaction) error {
			out = folded
			s, err := tx.Get(pending)
			if status.Code(err) == codes.NotFound {
				out = vanished
				return nil
			}
			if err != nil {
				return err
			}
			var d pendingDoc
			if err := s.DataTo(&d); err != nil {
				return err
			}
			if checkParent {
				if _, err := tx.Get(parent); status.Code(err) == codes.NotFound {
					out = gone
				} else if err != nil {
					return err
				}
			}
			if out != gone && d.N != 0 {
				if err := tx.Update(parent, []firestore.Update{{Path: field, Value: firestore.Increment(d.N)}}); err != nil {
					return err
				}
			}
			return tx.Delete(pending)
		})
		return out, err
	}
	if ctx.Err() != nil {
		return unreached, nil
	}
	out, err := run(false)
	if err != nil && store.IsPreconditionFailed(err) {
		out, err = run(true)
	}
	switch {
	case err == nil:
		return out, nil
	case ctx.Err() != nil:
		return unreached, nil
	case store.IsContention(err):
		return contended, nil
	}
	return unreached, fmt.Errorf("hotcount: fold: status %s", status.Code(err)) // the text would name the document, so an id
}
