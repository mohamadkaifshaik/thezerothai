package messaging

// groups_eraser.go is the group part of the `messaging` account-deletion step (eraser.go, phaseGroups): for each group
// the user is a member of, their messages lose sender and text, system lines naming them name DeletedUID instead, and
// then they leave the group; a group they are alone in is deleted with its messages. Last come the groups they had already
// left or were removed from, where only their own traces go.

import (
	"context"
	"errors"
	"fmt"
	"slices"

	"cloud.google.com/go/firestore"
	"google.golang.org/api/iterator"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// GroupPurger is the storage side of phaseGroups. It is optional on a Purger (FirestoreRepo implements it): a Purger
// without it ends the step after the welcomes, as before groups existed.
type GroupPurger interface {
	// NextGroup is any group the user is still a member of (members array-contains uid, one document).
	NextGroup(ctx context.Context, uid string) (gid string, found bool, err error)
	// GroupAlone reads the group: alone when the user is its only member, missing when it is gone or the user left.
	GroupAlone(ctx context.Context, uid, gid string) (alone, missing bool, err error)
	// TombstoneGroupPage rewrites up to lifecyclePage of the user's messages and of the system lines naming them; 0 when
	// none is left.
	TombstoneGroupPage(ctx context.Context, uid, gid string) (int, error)
	// NextLeftGroup is a group the user is no longer in (groupReadsDoc.Left). ForgetLeftGroup, once their messages there are
	// tombstoned, replaces their id on the group itself and drops the mark.
	NextLeftGroup(ctx context.Context, uid string) (gid string, found bool, err error)
	ForgetLeftGroup(ctx context.Context, uid, gid string) error
	// LeaveGroupErased removes the user from the group (alone: they are its only member, nothing written).
	LeaveGroupErased(ctx context.Context, uid, gid string) (alone bool, err error)
	// DeleteGroupTreePage is GroupRepo's: a page of messages, then the group document.
	DeleteGroupTreePage(ctx context.Context, gid string) (int, error)
	// DeleteGroupWelcomesPage deletes up to lifecyclePage of users/{uid}/groupWelcomes; full when more may follow.
	DeleteGroupWelcomesPage(ctx context.Context, uid string) (deleted int, full bool, err error)
	// DeleteArchivesPage is the same for users/{uid}/messageArchives.
	DeleteArchivesPage(ctx context.Context, uid string) (deleted int, full bool, err error)
}

var _ GroupPurger = (*FirestoreRepo)(nil)

// phaseGroups runs after phaseWelcomes; its checkpoint is Checkpoint.Group (the group in progress).
const phaseGroups = "groups"

// groupStep is one bounded unit of phaseGroups. A crash repeats at most one idempotent unit: the group stays findable by
// members array-contains uid until LeaveGroupErased commits, and a group the user is alone in is deleted message page by
// message page before its document, so it is never left behind unreachable.
func (e *eraser) groupStep(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	gp, ok := e.repo.(GroupPurger)
	if !ok {
		return cp, true, nil
	}
	if cp.Group == "" {
		gid, found, err := gp.NextGroup(ctx, uid)
		if err != nil {
			return cp, false, err
		}
		if !found {
			if more, err := e.leftGroupStep(ctx, gp, uid, &cp); err != nil || more {
				return cp, false, err
			}
			// No group left: the user's own group Welcome pointers go last (their devices are gone with the account).
			n, full, err := gp.DeleteGroupWelcomesPage(ctx, uid)
			if err != nil {
				return cp, false, err
			}
			// With them the message archives, files first: a backup would outlive the account by months. One a call.
			if ar, ok := e.repo.(ArchiveRepo); ok && e.files != nil {
				rows, err := ar.ListArchives(ctx, uid)
				if err != nil {
					return cp, false, err
				}
				if len(rows) > 0 {
					if err := deleteArchiveFiles(ctx, e.files, uid, rows[0]); err != nil {
						return cp, false, err
					}
					return cp, false, ar.DeleteArchive(ctx, uid, rows[0].ID)
				}
			}
			archives, more, err := gp.DeleteArchivesPage(ctx, uid)
			if err != nil {
				return cp, false, err
			}
			n, full = n+archives, full || more
			cp.WelcomesDeleted += n
			return cp, !full, nil
		}
		cp.Group = gid
	}
	alone, missing, err := gp.GroupAlone(ctx, uid, cp.Group)
	switch {
	case err != nil:
		return cp, false, err
	case missing:
		cp.Group = ""
		return cp, false, nil
	case alone:
		n, err := gp.DeleteGroupTreePage(ctx, cp.Group)
		if err != nil {
			return cp, false, err
		}
		if n == 0 {
			cp.Group, cp.Groups = "", cp.Groups+1
		}
		return cp, false, nil
	}
	n, err := gp.TombstoneGroupPage(ctx, uid, cp.Group)
	if err != nil {
		return cp, false, err
	}
	if n > 0 {
		cp.GroupMessages += n
		return cp, false, nil
	}
	if alone, err = gp.LeaveGroupErased(ctx, uid, cp.Group); err != nil {
		return cp, false, err
	}
	if !alone {
		cp.Group, cp.Groups = "", cp.Groups+1
	}
	return cp, false, nil
}

// leftGroupStep tombstones one page of what uid wrote in a group they are no longer in; more is false once no such group is
// left. The group is the others': only uid goes.
func (e *eraser) leftGroupStep(ctx context.Context, gp GroupPurger, uid string, cp *Checkpoint) (more bool, err error) {
	gid, found, err := gp.NextLeftGroup(ctx, uid)
	if err != nil || !found {
		return false, err
	}
	n, err := gp.TombstoneGroupPage(ctx, uid, gid)
	cp.GroupMessages += n
	if err != nil || n > 0 {
		return true, err
	}
	return true, gp.ForgetLeftGroup(ctx, uid, gid)
}

// NextLeftGroup implements GroupPurger.
func (r *FirestoreRepo) NextLeftGroup(ctx context.Context, uid string) (string, bool, error) {
	snap, err := r.groupReadsRef(uid).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return "", false, nil
	}
	if err != nil {
		return "", false, redactErr(fmt.Errorf("messaging: next left group: %w", err), uid)
	}
	var d groupReadsDoc
	if err := snap.DataTo(&d); err != nil {
		return "", false, redactErr(fmt.Errorf("messaging: decode group marks: %w", err), uid)
	}
	if len(d.Left) == 0 {
		return "", false, nil
	}
	return d.Left[0], true, nil
}

// ForgetLeftGroup implements GroupPurger. The group may be gone; uid may still be its creator or its last sender.
func (r *FirestoreRepo) ForgetLeftGroup(ctx context.Context, uid, gid string) error {
	if _, err := r.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || (g.CreatedBy != uid && g.Last.SenderID != uid) {
			return nil, false, nil
		}
		if g.CreatedBy == uid {
			g.CreatedBy = DeletedUID
		}
		if g.Last.SenderID == uid {
			g.Last.SenderID, g.Last.Snippet = DeletedUID, ""
		}
		return nil, true, nil
	}); err != nil {
		return redactErr(fmt.Errorf("messaging: erase from a left group: %w", err), uid, gid)
	}
	if _, err := r.groupReadsRef(uid).Update(ctx, []firestore.Update{{Path: "left", Value: firestore.ArrayRemove(gid)}}); err != nil {
		return redactErr(fmt.Errorf("messaging: forget a left group: %w", err), uid, gid)
	}
	return nil
}

// NextGroup implements GroupPurger.
func (r *FirestoreRepo) NextGroup(ctx context.Context, uid string) (string, bool, error) {
	docs, err := r.client.Collection(groupsCollection).Where("members", "array-contains", uid).Select().Limit(1).Documents(ctx).GetAll()
	if err != nil {
		return "", false, redactErr(fmt.Errorf("messaging: next group: %w", err), uid)
	}
	if len(docs) == 0 {
		return "", false, nil
	}
	return docs[0].Ref.ID, true, nil
}

// GroupAlone implements GroupPurger.
func (r *FirestoreRepo) GroupAlone(ctx context.Context, uid, gid string) (alone, missing bool, err error) {
	g, found, err := r.GetGroup(ctx, gid)
	if err != nil {
		return false, false, redactErr(err, uid, gid)
	}
	if !found || !g.isMember(uid) {
		return false, true, nil
	}
	return len(g.Members) == 1, false, nil
}

// TombstoneGroupPage implements GroupPurger: messages WHERE senderId == uid (sender DeletedUID, text deleted), then, with
// the room left, WHERE targets array-contains uid (the uid replaced by DeletedUID). A rewritten document no longer
// matches, so no cursor is needed. Every rewritten row gets a new updatedAt, so members' devices that sync by since token
// receive the tombstone instead of keeping the erased text and sender until a cold reopen (audit M1), as 1:1 erasure and
// takedowns already do. The rows of one page share the stamp; the since cursor pages through them by id.
func (r *FirestoreRepo) TombstoneGroupPage(ctx context.Context, uid, gid string) (int, error) {
	now := r.now().UTC()
	col := r.groupRef(gid).Collection(groupMsgCollection)
	own, err := col.Where("senderId", "==", uid).Limit(lifecyclePage).Documents(ctx).GetAll()
	if err != nil {
		return 0, redactErr(fmt.Errorf("messaging: list own group messages: %w", err), uid, gid)
	}
	b := store.NewFirestoreBatch(r.client)
	for _, d := range own {
		m, _, err := decodeGroupMsg(d, nil)
		if err != nil {
			return 0, redactErr(err, uid, gid)
		}
		ups := []firestore.Update{{Path: "senderId", Value: DeletedUID}, {Path: "text", Value: ""}, {Path: "updatedAt", Value: now}}
		if m.MlsGen > 0 {
			ups = append(ups, ciphertextRemoval()...) // ctExpireAt too: nothing is left for the retention sweep
		}
		b.Update(d.Ref, ups)
	}
	n := len(own)
	if room := lifecyclePage - n; room > 0 {
		it := col.Where("targets", "array-contains", uid).Limit(room).Documents(ctx)
		defer it.Stop()
		for {
			snap, err := it.Next()
			if errors.Is(err, iterator.Done) {
				break
			}
			m, _, err := decodeGroupMsg(snap, err)
			if err != nil {
				return 0, redactErr(err, uid, gid)
			}
			targets := slices.Clone(m.Targets)
			for i, t := range targets {
				if t == uid {
					targets[i] = DeletedUID
				}
			}
			b.Update(snap.Ref, []firestore.Update{{Path: "targets", Value: targets}, {Path: "updatedAt", Value: now}})
			n++
		}
	}
	if n == 0 {
		return 0, nil
	}
	if err := b.Commit(ctx); err != nil {
		return 0, redactErr(fmt.Errorf("messaging: tombstone group messages: %w", err), uid, gid)
	}
	return n, nil
}

// LeaveGroupErased implements GroupPurger: one transaction that removes the user (members, admins, join time, unread),
// names DeletedUID instead of them as creator and last sender, and adds a "left" line by DeletedUID (and the promotion
// line when they were the last admin).
func (r *FirestoreRepo) LeaveGroupErased(ctx context.Context, uid, gid string) (bool, error) {
	alone := false
	now := r.now()
	_, err := r.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		alone = false
		if !found || !g.isMember(uid) {
			return nil, false, nil
		}
		if len(g.Members) == 1 {
			alone = true
			return nil, false, nil
		}
		gone := g.Devices[uid]
		delete(g.Devices, uid)
		delete(g.Rejoin, uid)
		// Their uploads go with the account, a photo of the group among them.
		if g.AvatarBy == uid {
			g.setPhoto("", "")
		}
		promoted := g.removeMember(uid)
		if g.Enc == groupEncMLS {
			// As a leave: the erased user's devices stay in the MLS tree until a member's commit removes them, and no
			// one can send until then.
			g.PendingDevices = appendNew(g.PendingDevices, gone...)
		}
		if g.CreatedBy == uid {
			g.CreatedBy = DeletedUID
		}
		if g.Last.SenderID == uid {
			g.Last.SenderID = DeletedUID
		}
		lines := []GroupMsgRow{groupLine(DeletedUID, gid, uid, groupEvLeft, 0, nil, "", now)}
		if promoted != "" {
			lines = append(lines, groupLine(DeletedUID, gid, uid, groupEvAdminGranted, 1, []string{promoted}, "", now))
		}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return false, redactErr(fmt.Errorf("messaging: leave group: %w", err), uid, gid)
	}
	return alone, nil
}

// DeleteGroupWelcomesPage implements GroupPurger (as DeleteWelcomesPage, for users/{uid}/groupWelcomes). It also deletes the
// one document of the user's group read marks (groups_read_marks.go), which names the groups they were in.
func (r *FirestoreRepo) DeleteGroupWelcomesPage(ctx context.Context, uid string) (int, bool, error) {
	if _, err := r.groupReadsRef(uid).Delete(ctx); err != nil {
		return 0, false, redactErr(fmt.Errorf("messaging: delete group marks: %w", err), uid)
	}
	return r.deletePageOf(ctx, r.client.Collection(usersCollection).Doc(uid).Collection(groupWelcomesCollection), uid, "group welcomes")
}

// DeleteArchivesPage implements GroupPurger.
func (r *FirestoreRepo) DeleteArchivesPage(ctx context.Context, uid string) (int, bool, error) {
	return r.deletePageOf(ctx, r.archivesOf(uid), uid, "message archives")
}
