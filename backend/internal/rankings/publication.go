package rankings

import (
	"context"
	"errors"
	"fmt"
	"sort"

	"cloud.google.com/go/firestore"
)

// Two physical slots bound retained versions. Every document carries its run ID:
// a partially filled slot, or a board absent from this run, is never a fallback.
type editionKey struct{}
type edition struct {
	generation string
	slot       int
	stage      *publication
	// legacyKeys: this edition was published before the City tier was renamed, so its city boards are stored under
	// the old keys (city_names.go).
	legacyKeys bool
}
type publication struct {
	prev       map[string]*BoardSnapshot
	generation string
	slot       int
	docs       map[string]BoardSnapshot
}

func (e edition) id(key string) string {
	if e.generation == "" {
		return key
	}
	return fmt.Sprintf("r%d_%s", e.slot, key)
}
func (e edition) boardID(key string) string {
	if e.legacyKeys {
		key = legacyBoardKey(key)
	}
	return e.id(key)
}
func pinned(ctx context.Context) edition { e, _ := ctx.Value(editionKey{}).(edition); return e }
func withEdition(ctx context.Context, m *RollupMeta, stage *publication) context.Context {
	e := edition{stage: stage}
	if m != nil {
		e.generation, e.slot, e.legacyKeys = m.Generation, m.Slot, !m.CityKeys
	}
	return context.WithValue(ctx, editionKey{}, e)
}

func (r *FirestoreRepo) current(ctx context.Context) (edition, error) {
	if e, ok := ctx.Value(editionKey{}).(edition); ok {
		return e, nil
	}
	m, err := r.GetRollupMeta(ctx)
	if err != nil || m == nil {
		return edition{}, err
	}
	return edition{generation: m.Generation, slot: m.Slot, legacyKeys: !m.CityKeys}, nil
}

// Every write including the final pointer swap is fenced by the lease document.
// A worker that resumes after losing the lease cannot overwrite the new run.
func (r *FirestoreRepo) fenced(ctx context.Context, p *publication, write func(*firestore.Transaction) error) error {
	return r.client.RunTransaction(ctx, func(_ context.Context, tx *firestore.Transaction) error {
		snap, err := tx.Get(r.client.Collection(colMeta).Doc(rollupLeaseName))
		if err != nil {
			return err
		}
		var lease leaseDoc
		if err := snap.DataTo(&lease); err != nil {
			return err
		}
		if lease.Holder != p.generation {
			return errors.New("rankings: lost publication lease")
		}
		return write(tx)
	})
}

func (r *FirestoreRepo) stageRanks(ctx context.Context, p *publication, grouped map[string]userRanksDoc, uids []string) error {
	keys := make([]string, 0, len(p.docs))
	for key := range p.docs {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	target := edition{generation: p.generation, slot: p.slot}
	// Transactions use small pages to stay below Firestore's commit byte limit.
	const page = 75
	for i := 0; i < len(keys)+len(uids); i += page {
		err := r.fenced(ctx, p, func(tx *firestore.Transaction) error {
			for j := i; j < min(i+page, len(keys)+len(uids)); j++ {
				if j < len(keys) {
					k := keys[j]
					doc := p.docs[k]
					doc.Generation = p.generation
					if err := tx.Set(r.client.Collection(colSnapshots).Doc(target.id(k)), doc); err != nil {
						return err
					}
				} else {
					uid := uids[j-len(keys)]
					doc := grouped[uid]
					doc.Generation = p.generation
					if err := tx.Set(r.client.Collection(colUserRanks).Doc(target.id(uid)), doc); err != nil {
						return err
					}
				}
			}
			return nil
		})
		if err != nil {
			return err
		}
	}
	// Subsequent pages contain only personal ranks. Boards are staged once.
	clear(p.docs)
	return nil
}

// previousBoards batches reads of published boards. Empty and never-published
// geo/category combinations have no previous ranks and require no point read.
func (r *FirestoreRepo) previousBoards(ctx context.Context, meta *RollupMeta) (map[string]*BoardSnapshot, error) {
	prev := make(map[string]*BoardSnapshot, len(meta.Boards))
	ed := edition{generation: meta.Generation, slot: meta.Slot, legacyKeys: !meta.CityKeys}
	for i := 0; i < len(meta.Boards); i += 100 {
		keys := meta.Boards[i:min(i+100, len(meta.Boards))]
		refs := make([]*firestore.DocumentRef, 0, len(keys))
		for _, key := range keys {
			refs = append(refs, r.client.Collection(colSnapshots).Doc(ed.boardID(key)))
		}
		docs, err := r.client.GetAll(ctx, refs)
		if err != nil {
			return nil, err
		}
		for j, doc := range docs {
			if !doc.Exists() {
				continue
			}
			b, err := decodeBoard(doc)
			if err != nil {
				return nil, err
			}
			if b.Generation != ed.generation || b.BoardKey != keys[j] {
				return nil, errors.New("rankings: inconsistent published board")
			}
			prev[keys[j]] = &b
		}
	}
	return prev, nil
}
