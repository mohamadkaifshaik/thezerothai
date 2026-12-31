package messaging

// groups_repo.go stores plaintext group chats (groups_model.go). The rules live in the service (groups_service.go) as
// change functions that run inside one transaction each; the repo only reads, calls the function and writes what it
// changed, so the in-memory fake of the unit tests applies exactly the same rules.

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/api/iterator"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// GroupChange is a group write: it gets the group as read (found false: no such document, g zero) and changes it in place.
// It returns the system lines to write with it and whether the group document must be written. It may run more than
// once (transaction retries), each time on a fresh read, so it must not keep state between runs.
type GroupChange func(g *GroupDoc, found bool) (events []GroupMsgRow, changed bool, err error)

// GroupMsgChange is a group message write: it gets the group and the message as read and changes them in place,
// returning which of the two must be written. Same retry rule as GroupChange.
type GroupMsgChange func(g *GroupDoc, gFound bool, m *GroupMsgDoc, mFound bool) (msgChanged, groupChanged bool, err error)

// GroupMsgQuery is one ListGroupMessages read. Exactly one of After (a page: createdAt DESC after the cursor) and Since
// (changes: updatedAt ASC after the cursor) may be set; neither is the first page. MinCreated drops messages created
// before it (the caller's join time) from a page.
type GroupMsgQuery struct {
	After, Since *cursor.Cursor
	MinCreated   time.Time
	Limit        int
}

// GroupRepo is the storage of group chats. FirestoreRepo implements it.
type GroupRepo interface {
	GetGroup(ctx context.Context, gid string) (GroupDoc, bool, error)
	// ListGroups is the caller's groups, updatedAt DESC then id DESC, after the cursor (nil: from the newest).
	ListGroups(ctx context.Context, uid string, after *cursor.Cursor, limit int) ([]GroupRow, error)
	// ListOrganizedGroups is the groups uid pinned (groupsPinned) or archived (groupsArchived), at most limit, in the
	// ListGroups order.
	ListOrganizedGroups(ctx context.Context, uid, field string, limit int) ([]GroupRow, error)
	// CountArchivedGroups is the number of groups uid archived, at most maxArchivedCount.
	CountArchivedGroups(ctx context.Context, uid string) (int64, error)
	// UpdateGroup runs fn in a transaction: reads the group (1), writes it when changed and every returned system line.
	// A new photo adds the read and the attach of its media document (groups_photo.go).
	UpdateGroup(ctx context.Context, gid string, fn GroupChange) (GroupDoc, error)
	// UpdateGroupMLS is UpdateGroup with a commit to an encrypted group: it also reads the commit record at w's pair (a
	// record with the same hash is a replay: nothing runs or is written, replay true) and, when fn changed the group,
	// creates the record, stores the welcome once and one welcome pointer per target device.
	UpdateGroupMLS(ctx context.Context, gid string, w *groupMlsWrite, fn GroupChange) (g GroupDoc, replay bool, err error)
	// ListGroupCommits is the commits built on a pair after the given one (nil: all), oldest first, at most limit.
	ListGroupCommits(ctx context.Context, gid string, after *commitPair, limit int) ([]GroupCommitRow, error)
	// GetGroupCommit is the commit built on (gen, epoch).
	GetGroupCommit(ctx context.Context, gid string, gen, epoch int64) (GroupCommitDoc, bool, error)
	// ListGroupWelcomes is a device's pending welcome pointers with their welcome bytes, at most limit.
	ListGroupWelcomes(ctx context.Context, uid, deviceID string, limit int) ([]GroupWelcomeRow, error)
	// AckGroupWelcomes deletes the caller's pointers by id (only those of deviceID).
	AckGroupWelcomes(ctx context.Context, uid, deviceID string, ids []string) error
	// UpdateGroupMessage runs fn in a transaction: reads the group and the message (2), writes what fn changed.
	UpdateGroupMessage(ctx context.Context, gid, msgID string, fn GroupMsgChange) (GroupDoc, GroupMsgDoc, error)
	// GetGroupMessage reads one message (a report's lookup; never cached).
	GetGroupMessage(ctx context.Context, gid, msgID string) (GroupMsgDoc, bool, error)
	ListGroupMessages(ctx context.Context, gid string, q GroupMsgQuery) ([]GroupMsgRow, error)
	// GroupMarks is uid's read marks by group id, and SetGroupMark replaces one (groups_read_marks.go).
	GroupMarks(ctx context.Context, uid string) (map[string]GroupMark, error)
	SetGroupMark(ctx context.Context, uid, gid string, m GroupMark) error
	// ForgetGroupMark drops one, when the person is no longer in the group.
	ForgetGroupMark(ctx context.Context, uid, gid string) error
	// DeleteGroupTreePage deletes a page of a group's messages, then (a call that finds none) the group document.
	DeleteGroupTreePage(ctx context.Context, gid string) (int, error)
}

var _ GroupRepo = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) groupRef(gid string) *firestore.DocumentRef {
	return r.client.Collection(groupsCollection).Doc(gid)
}

func (r *FirestoreRepo) groupMsgRef(gid, msgID string) *firestore.DocumentRef {
	return r.groupRef(gid).Collection(groupMsgCollection).Doc(msgID)
}

func (r *FirestoreRepo) groupTxConfig() store.TxnRetry {
	return store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff}
}

// GetGroup implements GroupRepo.
func (r *FirestoreRepo) GetGroup(ctx context.Context, gid string) (GroupDoc, bool, error) {
	snap, err := r.groupRef(gid).Get(ctx)
	return decodeGroup(snap, err)
}

func decodeGroup(snap *firestore.DocumentSnapshot, err error) (GroupDoc, bool, error) {
	if status.Code(err) == codes.NotFound {
		return GroupDoc{}, false, nil
	}
	if err != nil {
		return GroupDoc{}, false, fmt.Errorf("messaging: read group: %w", err)
	}
	var g GroupDoc
	if err := snap.DataTo(&g); err != nil {
		return GroupDoc{}, false, fmt.Errorf("messaging: decode group: %w", err)
	}
	return g, true, nil
}

func decodeGroupMsg(snap *firestore.DocumentSnapshot, err error) (GroupMsgDoc, bool, error) {
	if status.Code(err) == codes.NotFound {
		return GroupMsgDoc{}, false, nil
	}
	if err != nil {
		return GroupMsgDoc{}, false, fmt.Errorf("messaging: read group message: %w", err)
	}
	var m GroupMsgDoc
	if err := snap.DataTo(&m); err != nil {
		return GroupMsgDoc{}, false, fmt.Errorf("messaging: decode group message: %w", err)
	}
	return m, true, nil
}

// ListGroups implements GroupRepo: groups WHERE members array-contains uid ORDER BY updatedAt DESC, __name__ DESC (the
// composite index on groups members CONTAINS + updatedAt DESC).
func (r *FirestoreRepo) ListGroups(ctx context.Context, uid string, after *cursor.Cursor, limit int) ([]GroupRow, error) {
	q := r.client.Collection(groupsCollection).Where("members", "array-contains", uid).
		OrderBy("updatedAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	if after != nil {
		q = q.StartAfter(after.CreatedAt, after.DocID)
	}
	it := q.Limit(limit).Documents(ctx)
	defer it.Stop()
	var out []GroupRow
	for {
		snap, err := it.Next()
		if errors.Is(err, iterator.Done) {
			return out, nil
		}
		g, _, err := decodeGroup(snap, err)
		if err != nil {
			return nil, err
		}
		out = append(out, GroupRow{ID: snap.Ref.ID, GroupDoc: g})
	}
}

// UpdateGroup implements GroupRepo.
func (r *FirestoreRepo) UpdateGroup(ctx context.Context, gid string, fn GroupChange) (GroupDoc, error) {
	g, _, err := r.UpdateGroupMLS(ctx, gid, nil, fn)
	return g, err
}

// UpdateGroupMLS implements GroupRepo.
func (r *FirestoreRepo) UpdateGroupMLS(ctx context.Context, gid string, w *groupMlsWrite, fn GroupChange) (GroupDoc, bool, error) {
	var out GroupDoc
	replay := false
	_, err := store.RunTransactionRetry(ctx, r.client, r.groupTxConfig(), func(ctx context.Context, tx *firestore.Transaction) error {
		replay = false
		g, found, err := decodeGroup(tx.Get(r.groupRef(gid)))
		if err != nil {
			return err
		}
		var commitRef *firestore.DocumentRef
		if w != nil {
			commitRef = r.groupRef(gid).Collection(groupCommitsCollection).Doc(commitDocID(w.Gen, w.Epoch))
			snap, err := tx.Get(commitRef)
			switch {
			case err == nil:
				var c GroupCommitDoc
				if derr := snap.DataTo(&c); derr != nil {
					return fmt.Errorf("messaging: decode group commit: %w", derr)
				}
				if c.Hash == w.Commit.Hash {
					out, replay = g, true
					return nil
				}
			case status.Code(err) != codes.NotFound:
				return fmt.Errorf("messaging: read group commit: %w", err)
			}
		}
		photo, before := g.photo(), slices.Clone(g.Members)
		events, changed, err := fn(&g, found)
		if err != nil {
			return err
		}
		var movePhoto func(store.Batch) error
		if changed {
			if movePhoto, err = r.moveGroupPhoto(ctx, tx, gid, photo, &g); err != nil {
				return err
			}
		}
		out = g
		if !changed {
			return nil
		}
		if err := tx.Set(r.groupRef(gid), g); err != nil {
			return fmt.Errorf("messaging: write group: %w", err)
		}
		for _, m := range before {
			if g.isMember(m) {
				continue
			}
			if err := tx.Set(r.groupReadsRef(m), map[string]any{"left": firestore.ArrayUnion(gid)}, firestore.MergeAll); err != nil {
				return fmt.Errorf("messaging: note a group that was left: %w", err)
			}
		}
		if r.noteEmptyGroup != nil && len(before) > 0 && len(g.Members) == 0 {
			b := store.NewFirestoreTxBatch(tx)
			if err := r.noteEmptyGroup(b, gid, before[0]); err != nil {
				return fmt.Errorf("messaging: note an empty group: %w", err)
			}
			if err := b.Err(); err != nil {
				return fmt.Errorf("messaging: note an empty group: %w", err)
			}
		}
		if movePhoto != nil {
			b := store.NewFirestoreTxBatch(tx)
			if err := movePhoto(b); err != nil {
				return err
			}
			if err := b.Err(); err != nil {
				return fmt.Errorf("messaging: write group photo: %w", err)
			}
		}
		for _, e := range events {
			if err := tx.Set(r.groupMsgRef(gid, e.ID), e.GroupMsgDoc); err != nil {
				return fmt.Errorf("messaging: write group line: %w", err)
			}
		}
		if w == nil {
			return nil
		}
		if err := tx.Create(commitRef, w.Commit); err != nil {
			return fmt.Errorf("messaging: write group commit: %w", err)
		}
		if len(w.Targets) == 0 {
			return nil
		}
		dataID := commitDocID(w.Gen, w.Epoch)
		if err := tx.Set(r.groupRef(gid).Collection(groupWelcomeDataCollection).Doc(dataID), GroupWelcomeDataDoc{
			Data: w.Welcome, Gen: w.Gen, Epoch: w.Epoch, CreatedAt: w.Now, ExpireAt: w.Now.Add(WelcomeRetention),
		}); err != nil {
			return fmt.Errorf("messaging: write group welcome: %w", err)
		}
		for _, t := range w.Targets {
			ref := r.client.Collection(usersCollection).Doc(t.Owner).Collection(groupWelcomesCollection).Doc(groupWelcomeID(t.DeviceID, gid))
			if err := tx.Set(ref, GroupWelcomeDoc{DeviceID: t.DeviceID, GroupID: gid, Gen: w.Gen, Epoch: w.Epoch, CreatedAt: w.Now, ExpireAt: w.Now.Add(WelcomeRetention)}); err != nil {
				return fmt.Errorf("messaging: write group welcome pointer: %w", err)
			}
		}
		return nil
	})
	return out, replay, err
}

// UpdateGroupMessage implements GroupRepo.
func (r *FirestoreRepo) UpdateGroupMessage(ctx context.Context, gid, msgID string, fn GroupMsgChange) (GroupDoc, GroupMsgDoc, error) {
	var outG GroupDoc
	var outM GroupMsgDoc
	_, err := store.RunTransactionRetry(ctx, r.client, r.groupTxConfig(), func(ctx context.Context, tx *firestore.Transaction) error {
		g, gFound, err := decodeGroup(tx.Get(r.groupRef(gid)))
		if err != nil {
			return err
		}
		m, mFound, err := decodeGroupMsg(tx.Get(r.groupMsgRef(gid, msgID)))
		if err != nil {
			return err
		}
		msgChanged, groupChanged, err := fn(&g, gFound, &m, mFound)
		if err != nil {
			return err
		}
		outG, outM = g, m
		if msgChanged {
			if err := tx.Set(r.groupMsgRef(gid, msgID), m); err != nil {
				return fmt.Errorf("messaging: write group message: %w", err)
			}
		}
		if groupChanged {
			if err := tx.Set(r.groupRef(gid), g); err != nil {
				return fmt.Errorf("messaging: write group: %w", err)
			}
		}
		return nil
	})
	return outG, outM, err
}

// GetGroupMessage implements GroupRepo.
func (r *FirestoreRepo) GetGroupMessage(ctx context.Context, gid, msgID string) (GroupMsgDoc, bool, error) {
	return decodeGroupMsg(r.groupMsgRef(gid, msgID).Get(ctx))
}

// ListGroupMessages implements GroupRepo. A page: createdAt >= MinCreated ORDER BY createdAt DESC, __name__ DESC (the
// automatic single-field index). Changes: ORDER BY updatedAt ASC, __name__ ASC after the cursor, every row: the
// service applies MinCreated after its since cursor moved past the row (two range fields would need a composite index).
func (r *FirestoreRepo) ListGroupMessages(ctx context.Context, gid string, q GroupMsgQuery) ([]GroupMsgRow, error) {
	col := r.groupRef(gid).Collection(groupMsgCollection)
	var fq firestore.Query
	if q.Since != nil {
		fq = col.OrderBy("updatedAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc).
			StartAfter(q.Since.CreatedAt, q.Since.DocID)
	} else {
		fq = col.Where("createdAt", ">=", q.MinCreated).OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
		if q.After != nil {
			fq = fq.StartAfter(q.After.CreatedAt, q.After.DocID)
		}
	}
	it := fq.Limit(q.Limit).Documents(ctx)
	defer it.Stop()
	var out []GroupMsgRow
	for {
		snap, err := it.Next()
		if errors.Is(err, iterator.Done) {
			return out, nil
		}
		m, _, err := decodeGroupMsg(snap, err)
		if err != nil {
			return nil, err
		}
		out = append(out, GroupMsgRow{ID: snap.Ref.ID, GroupMsgDoc: m})
	}
}

// SetEmptyGroupCleanup installs the writer that stages the deletion of a group whose last member (uid) just left (apiserver,
// the outbox). It rides the change that emptied the group, so the group goes also when the request that deletes it ends first.
func (r *FirestoreRepo) SetEmptyGroupCleanup(stage func(b store.Batch, gid, uid string) error) {
	r.noteEmptyGroup = stage
}

// DeleteEmptyGroup deletes gid with its messages until nothing is left or ctx ends (an error: run it again). A group with
// members, or one that is gone, is left alone.
func (r *FirestoreRepo) DeleteEmptyGroup(ctx context.Context, gid string) error {
	g, found, err := r.GetGroup(ctx, gid)
	if err != nil {
		return redactErr(fmt.Errorf("messaging: read an empty group: %w", err), gid)
	}
	if !found || len(g.Members) > 0 {
		return nil
	}
	for {
		if n, err := r.DeleteGroupTreePage(ctx, gid); err != nil || n == 0 {
			return err
		}
	}
}

// DeleteGroupTreePage deletes up to lifecyclePage of a group's messages and returns how many; once none is left it
// deletes the group document and returns 0. The caller loops while it returns more than 0.
func (r *FirestoreRepo) DeleteGroupTreePage(ctx context.Context, gid string) (int, error) {
	var docs []*firestore.DocumentSnapshot
	for _, sub := range []string{groupMsgCollection, groupCommitsCollection, groupWelcomeDataCollection} {
		room := lifecyclePage - len(docs)
		if room <= 0 {
			break
		}
		page, err := r.groupRef(gid).Collection(sub).Select().Limit(room).Documents(ctx).GetAll()
		if err != nil {
			return 0, redactErr(fmt.Errorf("messaging: list group documents to delete: %w", err), gid)
		}
		docs = append(docs, page...)
	}
	b := store.NewFirestoreBatch(r.client)
	for _, d := range docs {
		b.Delete(d.Ref)
	}
	if len(docs) == 0 {
		if err := r.deleteGroupDoc(ctx, gid); err != nil {
			return 0, redactErr(fmt.Errorf("messaging: delete group: %w", err), gid)
		}
		return 0, nil
	}
	if err := b.Commit(ctx); err != nil {
		return 0, redactErr(fmt.Errorf("messaging: delete group messages: %w", err), gid)
	}
	return len(docs), nil
}

// GetGroupCommit implements GroupRepo.
func (r *FirestoreRepo) GetGroupCommit(ctx context.Context, gid string, gen, epoch int64) (GroupCommitDoc, bool, error) {
	var c GroupCommitDoc
	snap, err := r.groupRef(gid).Collection(groupCommitsCollection).Doc(commitDocID(gen, epoch)).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return c, false, nil
	}
	if err != nil {
		return c, false, redactErr(fmt.Errorf("messaging: read group commit: %w", err), gid)
	}
	if err := snap.DataTo(&c); err != nil {
		return c, false, fmt.Errorf("messaging: decode group commit: %w", err)
	}
	return c, true, nil
}

// ListGroupCommits implements GroupRepo: groupCommits by document id (commitDocID sorts by generation, then epoch)
// after the pair's own id, as ListCommits does: no field filter, so no index is involved.
func (r *FirestoreRepo) ListGroupCommits(ctx context.Context, gid string, after *commitPair, limit int) ([]GroupCommitRow, error) {
	q := r.groupRef(gid).Collection(groupCommitsCollection).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != nil {
		q = q.StartAfter(commitDocID(after.Gen, after.Epoch))
	}
	docs, err := q.Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: list group commits: %w", err), gid)
	}
	out := make([]GroupCommitRow, 0, len(docs))
	for _, d := range docs {
		var c GroupCommitDoc
		if err := d.DataTo(&c); err != nil {
			return nil, fmt.Errorf("messaging: decode group commit: %w", err)
		}
		out = append(out, c)
	}
	return out, nil
}

// ListGroupWelcomes implements GroupRepo: users/{uid}/groupWelcomes WHERE deviceId == deviceID (the automatic index),
// then the welcome data of each in one batched read. A pointer whose data is gone (expired) is skipped.
func (r *FirestoreRepo) ListGroupWelcomes(ctx context.Context, uid, deviceID string, limit int) ([]GroupWelcomeRow, error) {
	docs, err := r.client.Collection(usersCollection).Doc(uid).Collection(groupWelcomesCollection).Where("deviceId", "==", deviceID).
		Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: list group welcomes: %w", err), uid)
	}
	rows := make([]GroupWelcomeRow, 0, len(docs))
	refs := make([]*firestore.DocumentRef, 0, len(docs))
	for _, d := range docs {
		var w GroupWelcomeDoc
		if err := d.DataTo(&w); err != nil {
			return nil, fmt.Errorf("messaging: decode group welcome: %w", err)
		}
		rows = append(rows, GroupWelcomeRow{ID: d.Ref.ID, GroupWelcomeDoc: w})
		refs = append(refs, r.groupRef(w.GroupID).Collection(groupWelcomeDataCollection).Doc(commitDocID(w.Gen, w.Epoch)))
	}
	if len(refs) == 0 {
		return nil, nil
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: read group welcome data: %w", err), uid)
	}
	out := rows[:0]
	for i, snap := range snaps {
		if !snap.Exists() {
			continue
		}
		var data GroupWelcomeDataDoc
		if err := snap.DataTo(&data); err != nil {
			return nil, fmt.Errorf("messaging: decode group welcome data: %w", err)
		}
		row := rows[i]
		row.Data = data.Data
		out = append(out, row)
	}
	return out, nil
}

// AckGroupWelcomes implements GroupRepo: deletes each pointer of the caller that belongs to deviceID (one read, one batch).
func (r *FirestoreRepo) AckGroupWelcomes(ctx context.Context, uid, deviceID string, ids []string) error {
	if len(ids) == 0 {
		return nil
	}
	col := r.client.Collection(usersCollection).Doc(uid).Collection(groupWelcomesCollection)
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		refs[i] = col.Doc(id)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return redactErr(fmt.Errorf("messaging: read group welcomes to ack: %w", err), uid)
	}
	b := store.NewFirestoreBatch(r.client)
	n := 0
	for _, snap := range snaps {
		if !snap.Exists() {
			continue
		}
		if dev, _ := snap.DataAt("deviceId"); dev == deviceID {
			b.Delete(snap.Ref)
			n++
		}
	}
	if n == 0 {
		return nil
	}
	if err := b.Commit(ctx); err != nil {
		return redactErr(fmt.Errorf("messaging: ack group welcomes: %w", err), uid)
	}
	return nil
}
