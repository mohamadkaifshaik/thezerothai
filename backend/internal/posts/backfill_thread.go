// backfill_thread.go is the one-off `opsctl backfill-thread-fields` repo helper: it populates
// `isAuthorThread`, `threadIndex`, `threadLength`, `rootAuthorId` and `topReplyId` on posts created
// before the thread-v2 schema so Q-AT, Q-RT, Q-RN and Q-SR see legacy posts too.
//
// Because post IDs are time-ordered Snowflakes, scanning `posts` in `__name__` ASC order visits
// parents before their replies. A rerun finds every document already carrying `isAuthorThread` and
// `topReplyId` and writes nothing.
package posts

import (
	"context"
	"fmt"
	"strings"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	fieldIsAuthorThread = "isAuthorThread"
	fieldThreadIndex    = "threadIndex"
	fieldThreadLength   = "threadLength"
	fieldRootAuthorID   = "rootAuthorId"
	fieldTopReplyID     = "topReplyId"
)

// ThreadFieldsBackfiller is the seam opsctl drives for `opsctl backfill-thread-fields`.
type ThreadFieldsBackfiller interface {
	BackfillThreadFields(ctx context.Context, cp BackfillCheckpoint, opts BackfillOptions) (BackfillCheckpoint, BackfillState, error)
}

var _ ThreadFieldsBackfiller = (*FirestoreRepo)(nil)

type threadFieldValues struct {
	isAuthorThread bool
	threadIndex    int32
	rootAuthorID   string
	topReplyID     string
}

// BackfillThreadFields implements ThreadFieldsBackfiller. One call reads one page (<= opsPage posts)
// in __name__ ASC order and commits at most one batch of updates for documents missing the thread fields.
func (r *FirestoreRepo) BackfillThreadFields(ctx context.Context, cp BackfillCheckpoint, opts BackfillOptions) (BackfillCheckpoint, BackfillState, error) {
	if cp.After != "" && strings.Contains(cp.After, "/") {
		return cp, BackfillDone, ErrInvalidID
	}
	pageSize := opts.PageSize
	if pageSize <= 0 || pageSize > opsPage {
		pageSize = opsPage
	}
	maxWrites := opts.MaxWrites
	if maxWrites <= 0 || maxWrites > BackfillMaxWrites {
		maxWrites = BackfillMaxWrites
	}

	q := r.client.Collection(postsCollection).OrderBy(firestore.DocumentID, firestore.Asc).Limit(pageSize)
	if cp.After != "" {
		q = q.StartAfter(r.ref(cp.After))
	}
	snaps, err := q.Documents(ctx).GetAll()
	if err != nil {
		return cp, BackfillDone, fmt.Errorf("posts: backfill thread fields: scan: %w", err)
	}
	if len(snaps) == 0 {
		return cp, BackfillDone, nil
	}

	// Cache posts seen on this page so replies on the same page resolve their parent with 0 extra reads.
	known := make(map[string]*Post, len(snaps))
	missingParentIDs := map[string]struct{}{}
	needWrite := make([]bool, len(snaps))
	decoded := make([]*Post, len(snaps))
	for i, s := range snaps {
		var d postDoc
		if err := s.DataTo(&d); err != nil {
			return cp, BackfillDone, fmt.Errorf("posts: backfill thread fields: decode %s: %w", s.Ref.ID, err)
		}
		p := d.toPost(s.Ref.ID)
		decoded[i] = p
		known[p.ID] = p

		raw := s.Data()
		_, hasAuthorThread := raw[fieldIsAuthorThread]
		_, hasTopReply := raw[fieldTopReply]
		if !hasAuthorThread || !hasTopReply {
			needWrite[i] = true
			if p.IsReply && p.ReplyToID != "" {
				missingParentIDs[p.ReplyToID] = struct{}{}
			}
		}
	}

	// Batch-fetch any parents that lived on earlier pages.
	toFetch := make([]string, 0, len(missingParentIDs))
	for pid := range missingParentIDs {
		if _, ok := known[pid]; !ok {
			toFetch = append(toFetch, pid)
		}
	}
	for start := 0; start < len(toFetch); start += MaxGetMany {
		end := min(start+MaxGetMany, len(toFetch))
		fetched, err := r.GetAll(ctx, toFetch[start:end])
		if err != nil {
			return cp, BackfillDone, fmt.Errorf("posts: backfill thread fields: parents: %w", err)
		}
		for id, p := range fetched {
			known[id] = p
		}
	}

	type pendingUpdate struct {
		id      string
		updates []firestore.Update
	}
	var batchUpdates []pendingUpdate
	rootPromotions := map[string]int32{} // rootID -> max threadLength observed on this page
	capped := false

	for i, p := range decoded {
		if !needWrite[i] {
			cp.Scanned++
			cp.After = p.ID
			continue
		}
		if !opts.DryRun && cp.Updated+len(batchUpdates) >= maxWrites {
			capped = true
			break
		}
		vals := deriveBackfillThreadFields(p, known)
		p.IsAuthorThread = vals.isAuthorThread
		p.ThreadIndex = vals.threadIndex
		p.RootAuthorID = vals.rootAuthorID
		p.TopReplyID = vals.topReplyID

		updates := []firestore.Update{
			{Path: fieldIsAuthorThread, Value: vals.isAuthorThread},
			{Path: fieldThreadIndex, Value: vals.threadIndex},
			{Path: fieldTopReplyID, Value: vals.topReplyID},
		}
		if vals.rootAuthorID != "" {
			updates = append(updates, firestore.Update{Path: fieldRootAuthorID, Value: vals.rootAuthorID})
		}
		batchUpdates = append(batchUpdates, pendingUpdate{id: p.ID, updates: updates})
		if vals.isAuthorThread && p.ConversationID != "" && p.ConversationID != p.ID {
			if cur := rootPromotions[p.ConversationID]; vals.threadIndex+1 > cur {
				rootPromotions[p.ConversationID] = vals.threadIndex + 1
			}
		}
		cp.Missing++
		cp.Scanned++
		cp.After = p.ID
	}

	if !opts.DryRun && len(batchUpdates) > 0 {
		b := store.NewFirestoreBatch(r.client)
		written := make(map[string]struct{}, len(batchUpdates))
		for _, u := range batchUpdates {
			updates := u.updates
			if length, ok := rootPromotions[u.id]; ok {
				updates = append(updates,
					firestore.Update{Path: fieldIsAuthorThread, Value: true},
					firestore.Update{Path: fieldThreadIndex, Value: int32(0)},
					firestore.Update{Path: fieldThreadLength, Value: length},
				)
				delete(rootPromotions, u.id)
			}
			b.Update(r.ref(u.id), updates)
			written[u.id] = struct{}{}
		}
		for rootID, length := range rootPromotions {
			if _, already := written[rootID]; already {
				continue
			}
			b.Update(r.ref(rootID), []firestore.Update{
				{Path: fieldIsAuthorThread, Value: true},
				{Path: fieldThreadIndex, Value: int32(0)},
				{Path: fieldThreadLength, Value: length},
			})
		}
		if err := b.Commit(ctx); err != nil {
			return cp, BackfillDone, fmt.Errorf("posts: backfill thread fields: commit: %w", err)
		}
		cp.Updated += len(batchUpdates)
	}

	if capped {
		return cp, BackfillCapped, nil
	}
	if len(snaps) < pageSize {
		return cp, BackfillDone, nil
	}
	return cp, BackfillMore, nil
}

const fieldTopReply = fieldTopReplyID

func deriveBackfillThreadFields(p *Post, known map[string]*Post) threadFieldValues {
	if !p.IsReply {
		return threadFieldValues{
			isAuthorThread: p.IsAuthorThread,
			threadIndex:    0,
			rootAuthorID:   p.AuthorID,
			topReplyID:     "",
		}
	}
	conv := p.ConversationID
	if conv == "" {
		conv = p.ID
	}
	parent := known[p.ReplyToID]
	if parent == nil {
		// Orphaned reply (parent deleted): treat as a top-level external reply so it remains queryable.
		return threadFieldValues{
			isAuthorThread: false,
			threadIndex:    0,
			topReplyID:     "",
		}
	}
	rootAuthor := parent.RootAuthorID
	if rootAuthor == "" && parent.ID == conv {
		rootAuthor = parent.AuthorID
	}
	parentInAuthorThread := parent.ID == conv || parent.IsAuthorThread
	if parentInAuthorThread && rootAuthor != "" && p.AuthorID == rootAuthor {
		return threadFieldValues{
			isAuthorThread: true,
			threadIndex:    parent.ThreadIndex + 1,
			rootAuthorID:   rootAuthor,
			topReplyID:     "",
		}
	}
	topReplyID := ""
	if !parentInAuthorThread {
		if parent.TopReplyID != "" {
			topReplyID = parent.TopReplyID
		} else {
			topReplyID = parent.ID
		}
	}
	return threadFieldValues{
		isAuthorThread: false,
		threadIndex:    0,
		rootAuthorID:   rootAuthor,
		topReplyID:     topReplyID,
	}
}
