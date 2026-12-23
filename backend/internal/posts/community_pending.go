package posts

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
)

// Post approval (communities Phase 6d): a root post or quote created while its community's setting holds the author waits with
// pendingCommunityId set instead of communityId (holdForApproval). Only its author can read it (Audience.privateMember). A moderator
// approves it (communityId set, pendingCommunityId deleted: the community feed lists it at its creation time) or declines it
// (pendingCommunityId deleted, communityDeclined set: withheld for good).

// pendingPageMax is the most rows one page of the queue reads.
const pendingPageMax = 50

// PendingRow is one post waiting in a community's queue (an alias of an unnamed struct, identical to communities.PendingRow, so the two
// seams match structurally). The queue shows the text because no moderator can open the post itself.
type PendingRow = struct {
	ID, AuthorID, Text string
	MediaCount         int
	CreatedAt          time.Time
	Quote              bool
}

// pendingDoc is the part of a post document the queue reads.
type pendingDoc struct {
	AuthorID           string     `firestore:"authorId"`
	Kind               string     `firestore:"kind"`
	Text               string     `firestore:"text"`
	Media              []mediaDoc `firestore:"media"`
	Moderation         string     `firestore:"moderation"`
	CreatedAt          time.Time  `firestore:"createdAt"`
	PendingCommunityID string     `firestore:"pendingCommunityId"`
}

// pendingQuery is `posts where pendingCommunityId == cid ORDER BY __name__ LIMIT n` after the post `after`: one equality and the document
// id order, served by the automatic single-field index (no composite index).
func (m *firestoreModerator) pendingQuery(cid, after string, limit int) firestore.Query {
	limit = limits.Clamp(limit, pendingPageMax, pendingPageMax)
	q := m.client.Collection(postsCollection).Where("pendingCommunityId", "==", cid).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(after)
	}
	return q.Limit(limit)
}

// ListPending implements CommunityModerator: one page of the posts waiting in cid after the id `after`, oldest first, outside any
// transaction. A row with `moderation` set (a platform takedown or a suspended author) is read but not returned; n counts every row read and
// last is the id of the last one, so the caller pages on the query, not on what it returned.
func (m *firestoreModerator) ListPending(ctx context.Context, cid, after string, limit int) ([]PendingRow, string, int, error) {
	if m == nil || m.client == nil {
		return nil, "", 0, errors.New("posts: moderator has no firestore client")
	}
	snaps, err := m.pendingQuery(cid, after, limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, "", 0, fmt.Errorf("posts: list pending: %w", err)
	}
	rows := make([]PendingRow, 0, len(snaps))
	last := ""
	for _, s := range snaps {
		last = s.Ref.ID
		var d pendingDoc
		if err := s.DataTo(&d); err != nil {
			return nil, "", 0, fmt.Errorf("posts: decode pending post: %w", err)
		}
		if d.Moderation != "" {
			continue
		}
		rows = append(rows, PendingRow{
			ID: s.Ref.ID, AuthorID: d.AuthorID, Text: d.Text, MediaCount: len(d.Media), CreatedAt: d.CreatedAt,
			Quote: d.Kind == string(KindQuote),
		})
	}
	return rows, last, len(snaps), nil
}

// DecidePending implements CommunityModerator: it reads the post FRESH inside tx and, when it waits in cid (pendingCommunityId == cid,
// no `moderation`), stages one field-level Update: approve sets communityId and deletes pendingCommunityId; decline deletes
// pendingCommunityId and sets communityDeclined. found=false (nothing written, no error) for a missing post or one not waiting in cid
// (already decided, never held, or taken down). The caller calls it last among its reads.
func (m *firestoreModerator) DecidePending(ctx context.Context, tx *firestore.Transaction, postID, cid string, approve bool) (bool, string, error) {
	if m == nil || m.client == nil {
		return false, "", errors.New("posts: moderator has no firestore client")
	}
	ref := m.client.Collection(postsCollection).Doc(postID)
	snap, err := tx.Get(ref)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return false, "", nil
		}
		return false, "", fmt.Errorf("posts: get pending post: %w", err)
	}
	var d pendingDoc
	if err := snap.DataTo(&d); err != nil {
		return false, "", fmt.Errorf("posts: decode pending post: %w", err)
	}
	if d.PendingCommunityID != cid || d.Moderation != "" {
		return false, "", nil
	}
	if err := tx.Update(ref, decideUpdates(cid, approve)); err != nil {
		return false, "", fmt.Errorf("posts: decide pending post: %w", err)
	}
	return true, d.AuthorID, nil
}

// decideUpdates are the field-level updates of one approval or decline.
func decideUpdates(cid string, approve bool) []firestore.Update {
	if approve {
		return []firestore.Update{{Path: "communityId", Value: cid}, {Path: "pendingCommunityId", Value: firestore.Delete}}
	}
	return []firestore.Update{{Path: "pendingCommunityId", Value: firestore.Delete}, {Path: "communityDeclined", Value: true}}
}
