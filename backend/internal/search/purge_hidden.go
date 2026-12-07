// purge_hidden.go is the right-to-delete and right-to-access path of users/{uid}/exploreHidden (the private "Not
// interested" signal). Deleting users/{uid} does not delete its subcollections, so the `explore_hidden` account-deletion
// step (HiddenEraser, registered BeforeIdentity, appended after `keys`) removes the documents, and the `explore_hidden`
// export section lists post id and time per row. Each record also names the hidden post's author (authorId, another
// user's uid), so the same step then deletes every other user's record whose authorId is the deleted uid (a
// collection-group query on the COLLECTION_GROUP index of exploreHidden.authorId): no record names a deleted account
// afterwards. Neither is flag-gated: documents outlive the flag (the 90-day TTL on expireAt is only the backstop, too
// late to count as erasure). It mirrors engagement's purge_bookmarks.go.
package search

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	// hiddenPurgePage is the most documents one erase call deletes in one batch (Firestore allows 500 writes).
	hiddenPurgePage = 400
	// hiddenExportPage is the page of the export query.
	hiddenExportPage = 500
)

// HiddenLifecycleStore is the account-lifecycle side of the hidden store: the erase page and the export page. It is a
// separate interface so HiddenStore (and its fakes) stay unchanged.
type HiddenLifecycleStore interface {
	// PurgeHiddenPage deletes up to hiddenPurgePage (400) of uid's records in one atomic batch and reports how many.
	// Deleted documents leave the next page, so repeating the call is self-resuming and idempotent.
	PurgeHiddenPage(ctx context.Context, uid string) (deleted int, err error)
	// ExportHiddenPage returns uid's records strictly after `after` (nil = from the newest), newest first, at most limit.
	ExportHiddenPage(ctx context.Context, uid string, after *posts.Position, limit int) ([]ExportedHidden, error)
	// PurgeAuthorHiddenPage deletes up to hiddenPurgePage (400) records, in any user's exploreHidden, whose authorId is
	// author, in one atomic batch, and reports how many. Self-resuming and idempotent like PurgeHiddenPage.
	PurgeAuthorHiddenPage(ctx context.Context, author string) (deleted int, err error)
}

var _ HiddenLifecycleStore = (*firestoreHidden)(nil)

// NewHiddenLifecycleStore returns the Firestore HiddenLifecycleStore over the same collection as NewFirestoreHiddenStore.
func NewHiddenLifecycleStore(c *firestore.Client) HiddenLifecycleStore {
	return &firestoreHidden{fs: c}
}

// ExportedHidden is one row of the `explore_hidden` export section. It never carries the post's content or its author (another user's uid).
type ExportedHidden struct {
	PostID    string    `json:"postId"`
	CreatedAt time.Time `json:"createdAt"`
}

// PurgeHiddenPage implements HiddenLifecycleStore.
func (s *firestoreHidden) PurgeHiddenPage(ctx context.Context, uid string) (int, error) {
	docs, err := s.col(uid).Select().Limit(hiddenPurgePage).Documents(ctx).GetAll()
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("search: purge hidden %s: query: %w", logger.HashUID(uid), err), uid)
	}
	if len(docs) == 0 {
		return 0, nil
	}
	ids := make([]string, len(docs))
	b := store.NewFirestoreBatch(s.fs)
	for i, d := range docs {
		ids[i] = d.Ref.ID
		b.Delete(d.Ref)
	}
	if err := b.Commit(ctx); err != nil {
		// The commit error names the deleted documents' paths: redact the uid and the hidden post ids.
		return 0, logger.RedactErrPosts(fmt.Errorf("search: purge hidden %s: %w", logger.HashUID(uid), err), ids, uid)
	}
	return len(docs), nil
}

// PurgeAuthorHiddenPage implements HiddenLifecycleStore: exploreHidden (collection group) WHERE authorId == author.
func (s *firestoreHidden) PurgeAuthorHiddenPage(ctx context.Context, author string) (int, error) {
	docs, err := s.fs.CollectionGroup(hiddenCollection).Where("authorId", "==", author).Select().Limit(hiddenPurgePage).
		Documents(ctx).GetAll()
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("search: purge hidden by author %s: query: %w", logger.HashUID(author), err), author)
	}
	if len(docs) == 0 {
		return 0, nil
	}
	ids := make([]string, len(docs))
	uids := make([]string, 0, len(docs)+1)
	uids = append(uids, author)
	b := store.NewFirestoreBatch(s.fs)
	for i, d := range docs {
		ids[i] = d.Ref.ID
		if owner := d.Ref.Parent.Parent; owner != nil {
			uids = append(uids, owner.ID)
		}
		b.Delete(d.Ref)
	}
	if err := b.Commit(ctx); err != nil {
		// The commit error names users/{owner}/exploreHidden/{postId} paths: redact the author, every owner and the post ids.
		return 0, logger.RedactErrPosts(fmt.Errorf("search: purge hidden by author %s: %w", logger.HashUID(author), err), ids, uids...)
	}
	return len(docs), nil
}

// ExportHiddenPage implements HiddenLifecycleStore: createdAt DESC, __name__ DESC (the automatic single-field index),
// resumed with StartAfter by value. Reads: one per document, minimum 1.
func (s *firestoreHidden) ExportHiddenPage(ctx context.Context, uid string, after *posts.Position, limit int) ([]ExportedHidden, error) {
	col := s.col(uid)
	q := col.OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	afterID := ""
	if after != nil {
		afterID = after.ID
		q = q.StartAfter(after.CreatedAt, col.Doc(after.ID))
	}
	docs, err := q.Limit(min(max(limit, 1), hiddenExportPage)).Documents(ctx).GetAll()
	if err != nil {
		// The query error names the collection path and the StartAfter document (a post id): redact both.
		return nil, logger.RedactErrPosts(fmt.Errorf("search: export hidden %s: query: %w", logger.HashUID(uid), err), []string{afterID}, uid)
	}
	out := make([]ExportedHidden, 0, len(docs))
	for _, d := range docs {
		var rec struct {
			CreatedAt time.Time `firestore:"createdAt"`
		}
		if err := d.DataTo(&rec); err != nil {
			return nil, logger.RedactErrPosts(fmt.Errorf("search: export decode hidden %s: %w", d.Ref.ID, err), []string{d.Ref.ID}, uid)
		}
		out = append(out, ExportedHidden{PostID: d.Ref.ID, CreatedAt: rec.CreatedAt.UTC()})
	}
	return out, nil
}

// HiddenCheckpoint resumes HiddenEraser.PurgeUser across calls. Deleted documents drop out of the next page, so each
// phase is self-resuming; the checkpoint carries the phase (OwnDone: the user's own records are gone, now the records
// other users hold about the user's posts) and the running counts for logging. A checkpoint written before the second
// phase existed ({"Deleted": n}) decodes to phase one. It is the step's own type.
type HiddenCheckpoint struct {
	Deleted  int
	OwnDone  bool `json:",omitempty"`
	Authored int  `json:",omitempty"`
}

// HiddenEraser is the `explore_hidden` account-deletion step: it deletes every users/{uid}/exploreHidden document, then
// every other user's exploreHidden document whose authorId is uid, at most 400 per phase per call.
type HiddenEraser struct {
	repo HiddenLifecycleStore
}

// NewHiddenEraser builds the step on a HiddenLifecycleStore.
func NewHiddenEraser(repo HiddenLifecycleStore) *HiddenEraser { return &HiddenEraser{repo: repo} }

// PurgeUser deletes one page of the current phase. A short page of the user's own records moves on to the second phase
// in the same call; done is true when a page of the second phase was short, which includes the empty pages of an account
// that never hid anything and whose posts nobody hid, or whose documents a previous run already deleted (an idempotent
// re-run is a no-op). On an error the checkpoint passed in is returned unchanged.
//
// Known race (low risk, accepted): a MarkNotInterested by another user that reads the author's post before the
// deletion hides it and writes after the second phase's last (short) page can leave one record naming the deleted
// author. Nothing re-runs the step for it; the 90-day TTL on expireAt is the backstop that removes it.
func (e *HiddenEraser) PurgeUser(ctx context.Context, uid string, cp HiddenCheckpoint) (HiddenCheckpoint, bool, error) {
	if err := ctx.Err(); err != nil {
		return cp, false, err
	}
	next := cp
	if !next.OwnDone {
		n, err := e.repo.PurgeHiddenPage(ctx, uid)
		if err != nil {
			return cp, false, err
		}
		next.Deleted += n
		if n > 0 {
			slog.InfoContext(ctx, "search_purge_hidden", "uid_hash", logger.HashUID(uid), "docs", n, "deleted_total", next.Deleted)
		}
		if n >= hiddenPurgePage {
			return next, false, nil
		}
		next.OwnDone = true
	}
	m, err := e.repo.PurgeAuthorHiddenPage(ctx, uid)
	if err != nil {
		return cp, false, err
	}
	next.Authored += m
	if m > 0 {
		slog.InfoContext(ctx, "search_purge_hidden_by_author", "uid_hash", logger.HashUID(uid), "docs", m, "deleted_total", next.Authored)
	}
	return next, m < hiddenPurgePage, nil
}

// HiddenExporter writes the `explore_hidden` export section.
type HiddenExporter struct {
	src HiddenLifecycleStore
}

// NewHiddenExporter builds the section on a HiddenLifecycleStore.
func NewHiddenExporter(src HiddenLifecycleStore) *HiddenExporter { return &HiddenExporter{src: src} }

// Name is the section name.
func (*HiddenExporter) Name() string { return "explore_hidden" }

// WriteSection streams {"exploreHidden":[{"postId","createdAt"}]} to w, newest first, in pages of 500 (memory
// stays bounded). Reads: one per record, minimum 1.
func (x *HiddenExporter) WriteSection(ctx context.Context, uid string, w io.Writer) error {
	if _, err := io.WriteString(w, `{"exploreHidden":[`); err != nil {
		return fmt.Errorf("search: write explore_hidden export: %w", err)
	}
	enc := json.NewEncoder(w)
	first := true
	var after *posts.Position
	for {
		if err := ctx.Err(); err != nil {
			return err
		}
		page, err := x.src.ExportHiddenPage(ctx, uid, after, hiddenExportPage)
		if err != nil {
			return err
		}
		for _, h := range page {
			if !first {
				if _, err := io.WriteString(w, ","); err != nil {
					return fmt.Errorf("search: write explore_hidden export: %w", err)
				}
			}
			first = false
			if err := enc.Encode(h); err != nil {
				return fmt.Errorf("search: write explore_hidden export: %w", err)
			}
		}
		if len(page) < hiddenExportPage {
			break
		}
		last := page[len(page)-1]
		after = &posts.Position{CreatedAt: last.CreatedAt, ID: last.PostID}
	}
	if _, err := io.WriteString(w, "]}\n"); err != nil {
		return fmt.Errorf("search: write explore_hidden export: %w", err)
	}
	return nil
}
