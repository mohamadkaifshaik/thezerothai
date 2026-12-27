package waitlist

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/api/iterator"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// FirestoreStore implements Store and Admin on the waitlist collection.
type FirestoreStore struct {
	client *firestore.Client
}

// NewFirestoreStore wraps a Firestore client.
func NewFirestoreStore(client *firestore.Client) *FirestoreStore {
	return &FirestoreStore{client: client}
}

func (f *FirestoreStore) doc(email string) *firestore.DocumentRef {
	return f.client.Collection(Collection).Doc(DocID(email))
}

// Join runs the merge rule in a transaction so two concurrent signups for one email end as one document.
func (f *FirestoreStore) Join(ctx context.Context, s Signup, now time.Time) (Outcome, error) {
	var out Outcome
	err := f.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		ref := f.doc(s.Email)
		snap, err := tx.Get(ref)
		var existing *Entry
		switch {
		case status.Code(err) == codes.NotFound:
		case err != nil:
			return err
		default:
			var e Entry
			if err := snap.DataTo(&e); err != nil {
				return fmt.Errorf("decode waitlist entry: %w", err)
			}
			existing = &e
		}
		next, o := applyJoin(existing, s, now)
		out = o
		if existing != nil && next == *existing {
			return nil // nothing changed: no write
		}
		return tx.Set(ref, next)
	})
	return out, err
}

func (f *FirestoreStore) all(ctx context.Context) ([]Entry, error) {
	it := f.client.Collection(Collection).Documents(ctx)
	defer it.Stop()
	var out []Entry
	for {
		snap, err := it.Next()
		if errors.Is(err, iterator.Done) {
			break
		}
		if err != nil {
			return nil, err
		}
		var e Entry
		if err := snap.DataTo(&e); err != nil {
			return nil, fmt.Errorf("decode waitlist entry %s: %w", snap.Ref.ID, err)
		}
		out = append(out, e)
	}
	return out, nil
}

// Pending reads the whole collection (a pre-launch list stays small: one read per subscriber per export).
func (f *FirestoreStore) Pending(ctx context.Context, store Platform) ([]Entry, error) {
	all, err := f.all(ctx)
	if err != nil {
		return nil, err
	}
	return pending(all, store), nil
}

// MarkNotified updates each email's entry in its own transaction; unknown emails are skipped.
func (f *FirestoreStore) MarkNotified(ctx context.Context, store Platform, emails []string, now time.Time) (int, error) {
	changed := 0
	for _, email := range emails {
		norm, err := NormalizeEmail(email)
		if err != nil {
			continue
		}
		wrote := false
		err = f.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
			wrote = false // an attempt that was retried wrote nothing
			ref := f.doc(norm)
			snap, err := tx.Get(ref)
			if status.Code(err) == codes.NotFound {
				return nil
			}
			if err != nil {
				return err
			}
			var e Entry
			if err := snap.DataTo(&e); err != nil {
				return err
			}
			next, ok := applyNotified(e, store, now)
			if !ok {
				return nil
			}
			wrote = true
			return tx.Set(ref, next)
		})
		if err != nil {
			return changed, fmt.Errorf("mark %s: %w", DocID(norm), err)
		}
		if wrote {
			changed++
		}
	}
	return changed, nil
}

// Summary holds platform totals and pending counts computed in a single collection scan.
type Summary struct {
	Counts         map[Platform]int
	PendingAndroid int
	PendingIOS     int
}

// Summary tallies platform totals and pending counts in a single scan.
func (f *FirestoreStore) Summary(ctx context.Context) (Summary, error) {
	all, err := f.all(ctx)
	if err != nil {
		return Summary{}, err
	}
	return summarize(all), nil
}

func summarize(all []Entry) Summary {
	return Summary{
		Counts:         counts(all),
		PendingAndroid: len(pending(all, Android)),
		PendingIOS:     len(pending(all, IOS)),
	}
}

// Counts tallies entries per platform.
func (f *FirestoreStore) Counts(ctx context.Context) (map[Platform]int, error) {
	all, err := f.all(ctx)
	if err != nil {
		return nil, err
	}
	return counts(all), nil
}

// Remove deletes one email's entry.
func (f *FirestoreStore) Remove(ctx context.Context, email string) (bool, error) {
	norm, err := NormalizeEmail(email)
	if err != nil {
		return false, err
	}
	ref := f.doc(norm)
	if _, err := ref.Get(ctx); status.Code(err) == codes.NotFound {
		return false, nil
	} else if err != nil {
		return false, err
	}
	_, err = ref.Delete(ctx)
	return err == nil, err
}

func pending(all []Entry, store Platform) []Entry {
	var out []Entry
	for _, e := range all {
		if e.Platform.Covers(store) && !e.NotifiedFor(store) {
			out = append(out, e)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.Before(out[j].CreatedAt) })
	return out
}

func counts(all []Entry) map[Platform]int {
	c := map[Platform]int{Android: 0, IOS: 0, Both: 0}
	for _, e := range all {
		c[e.Platform]++
	}
	return c
}
