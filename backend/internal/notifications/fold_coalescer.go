package notifications

import (
	"context"
	"sync"
	"time"
)

// DefaultLikeFoldWindow is how long the fan-out collects the likes of one collapsed row on one instance before it folds
// them in one transaction. Every like after the first in an hour lands on the same row (like_<post>_<hour>), so on a
// viral post one transaction per like would fight over a single document; one per window per instance keeps that
// document within what Firestore sustains. A like's row moves at most this much later.
const DefaultLikeFoldWindow = 500 * time.Millisecond

// foldBatchMax flushes a batch before its window ends once it holds this many actors (one transaction stays small).
const foldBatchMax = MaxActorIDs

// foldTimeout bounds one coalesced fold, which runs detached from any single delivery's request.
const foldTimeout = 10 * time.Second

// ActorsFolder is the optional multi-actor fold of a Repo (*FirestoreRepo implements it). A Repo without it gets the
// collected actors folded one AddActor at a time.
type ActorsFolder interface {
	AddActors(ctx context.Context, recipientUID, id string, as []Actor, at time.Time) error
}

var _ ActorsFolder = (*FirestoreRepo)(nil)

// foldCoalescer joins the like folds of one row that arrive within window into one fold. The first delivery for a
// row opens a batch; the deliveries that arrive before it closes add their actor and every one of them waits for the
// one fold and gets its error, so a failed fold still nacks each delivery and Pub/Sub redelivers them (a redelivered
// actor already in the row writes nothing). A delivery whose own request ends first returns its context's error and
// is redelivered the same way; the fold still runs for the others.
type foldCoalescer struct {
	repo    Repo
	window  time.Duration
	mu      sync.Mutex
	pending map[string]*foldBatch
}

type foldBatch struct {
	// base is the opening delivery's context without its cancellation: the fold serves every delivery in the batch,
	// so it must not end with the first one's request, but it keeps that context's values (trace, logging).
	base          context.Context
	recipient, id string
	actors        []Actor
	at            time.Time
	timer         *time.Timer
	closed        bool
	done          chan struct{}
	err           error
}

func newFoldCoalescer(repo Repo, window time.Duration) *foldCoalescer {
	return &foldCoalescer{repo: repo, window: window, pending: map[string]*foldBatch{}}
}

// add folds a into the row recipient/id, with the others that arrive within the window, and waits for that fold.
// A window of 0 folds at once (one AddActor, as before coalescing).
func (c *foldCoalescer) add(ctx context.Context, recipient, id string, a Actor, at time.Time) error {
	if c.window <= 0 {
		return c.repo.AddActor(ctx, recipient, id, a, at)
	}
	key := recipient + "/" + id
	c.mu.Lock()
	b, ok := c.pending[key]
	if !ok {
		b = &foldBatch{base: context.WithoutCancel(ctx), recipient: recipient, id: id, at: at, done: make(chan struct{})}
		c.pending[key] = b
		b.timer = time.AfterFunc(c.window, func() { c.flush(key, b) })
	}
	b.actors = append(b.actors, a)
	if at.After(b.at) {
		b.at = at
	}
	full := len(b.actors) >= foldBatchMax
	c.mu.Unlock()
	if full {
		b.timer.Stop()
		go c.flush(key, b)
	}
	select {
	case <-b.done:
		return b.err
	case <-ctx.Done():
		return ctx.Err()
	}
}

// flush closes b (once) and runs its fold.
func (c *foldCoalescer) flush(key string, b *foldBatch) {
	c.mu.Lock()
	if b.closed {
		c.mu.Unlock()
		return
	}
	b.closed = true
	if c.pending[key] == b {
		delete(c.pending, key)
	}
	actors, at := b.actors, b.at
	c.mu.Unlock()

	ctx, cancel := context.WithTimeout(b.base, foldTimeout)
	defer cancel()
	if f, ok := c.repo.(ActorsFolder); ok {
		b.err = f.AddActors(ctx, b.recipient, b.id, actors, at)
	} else {
		for _, a := range actors {
			if err := c.repo.AddActor(ctx, b.recipient, b.id, a, at); err != nil {
				b.err = err
				break
			}
		}
	}
	close(b.done)
}
