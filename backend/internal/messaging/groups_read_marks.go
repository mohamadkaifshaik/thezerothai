package messaging

// groups_read_marks.go keeps what each person has read of their groups in their own document (GROUP_READ_POSITIONS):
//
//	users/{uid}/groupReads/state  {marks: {gid: {read, joinedAt}}}
//
// A send already writes the group document, where unread[uid] counts the messages for uid. Without this setting a read resets
// that number, so every member who opens a chat after every message writes the group document too, and in a busy group the
// reads make the sends wait. With it the number only goes up, and a read notes in the reader's own document how far it had
// come: what is unread is the difference. The sender's own messages are still never counted for them.
//
// A mark belongs to one membership (joinedAt): the count of someone who left and came back starts at 0 again. A mark above
// the count means the count was reset by an instance without the setting, so the count stands on its own.
//
// Turning the setting off again shows a group's whole count as unread until the person opens it once.

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	groupReadsCollection = "groupReads"
	groupReadsDocID      = "state"
)

// GroupMark is how far uid had read a group: Read is the group's unread[uid] at that moment.
type GroupMark struct {
	Read     int64     `firestore:"read"`
	JoinedAt time.Time `firestore:"joinedAt"`
}

type groupReadsDoc struct {
	// Left are the groups the user left or was removed from. Account deletion finds groups by their members, so this is how it
	// reaches the messages in the others (groups_eraser.go). Written with the change that removed the member.
	Left  []string             `firestore:"left,omitempty"`
	Marks map[string]GroupMark `firestore:"marks"`
}

// unreadAfter is uid's unread count in g given their mark (the zero GroupMark when there is none).
func (g GroupDoc) unreadAfter(uid string, m GroupMark) int64 {
	n := g.Unread[uid]
	if m.Read > n || !m.JoinedAt.Equal(g.JoinedAt[uid]) {
		return n
	}
	return n - m.Read
}

// groupMarks is uid's read marks when one of rows needs them: nothing is read with the setting off or with nothing counted.
func (s *service) groupMarks(ctx context.Context, uid string, rows ...GroupRow) (map[string]GroupMark, error) {
	if !s.d.GroupReadPositions {
		return nil, nil
	}
	for _, r := range rows {
		if r.Unread[uid] > 0 {
			marks, err := s.d.Groups.GroupMarks(ctx, uid)
			if err != nil {
				return nil, s.failure(ctx, opGroupRead, uid, "", err)
			}
			return marks, nil
		}
	}
	return nil, nil
}

// markGroupRead notes that uid has read everything counted so far. It never writes the group document. A message that
// arrives between the read and the write stays unread.
func (s *service) markGroupRead(ctx context.Context, uid, gid string) error {
	g, found, err := s.d.Groups.GetGroup(ctx, gid)
	if err != nil {
		return err
	}
	if !found || !g.isMember(uid) {
		return ErrNotFound
	}
	if g.Unread[uid] == 0 {
		return nil
	}
	marks, err := s.d.Groups.GroupMarks(ctx, uid)
	if err != nil {
		return err
	}
	if g.unreadAfter(uid, marks[gid]) == 0 {
		return nil
	}
	return s.d.Groups.SetGroupMark(ctx, uid, gid, GroupMark{Read: g.Unread[uid], JoinedAt: g.JoinedAt[uid]})
}

// forgetGroupMark drops the mark of someone who left or was removed, so the document holds only groups they are in. Best
// effort: a mark left behind is not read again (it names an earlier membership).
func (s *service) forgetGroupMark(ctx context.Context, uid, gid string) {
	if !s.d.GroupReadPositions {
		return
	}
	if err := s.d.Groups.ForgetGroupMark(ctx, uid, gid); err != nil {
		slog.WarnContext(ctx, "messaging_group_mark_kept", "uid_hash", logger.HashUID(uid), "err", redactErr(err, uid, gid))
	}
}

func (r *FirestoreRepo) groupReadsRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(groupReadsCollection).Doc(groupReadsDocID)
}

// GroupMarks implements GroupRepo: one read.
func (r *FirestoreRepo) GroupMarks(ctx context.Context, uid string) (map[string]GroupMark, error) {
	snap, err := r.groupReadsRef(uid).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return nil, nil
	}
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: read group marks: %w", err), uid)
	}
	var d groupReadsDoc
	if err := snap.DataTo(&d); err != nil {
		return nil, redactErr(fmt.Errorf("messaging: decode group marks: %w", err), uid)
	}
	return d.Marks, nil
}

// SetGroupMark implements GroupRepo: one blind write of the group's entry (the others stay).
func (r *FirestoreRepo) SetGroupMark(ctx context.Context, uid, gid string, m GroupMark) error {
	if _, err := r.groupReadsRef(uid).Set(ctx, groupReadsDoc{Marks: map[string]GroupMark{gid: m}}.asMap(), firestore.MergeAll); err != nil {
		return redactErr(fmt.Errorf("messaging: write group mark: %w", err), uid, gid)
	}
	return nil
}

// ForgetGroupMark implements GroupRepo: one blind Update that never creates the document; a missing one is success.
func (r *FirestoreRepo) ForgetGroupMark(ctx context.Context, uid, gid string) error {
	_, err := r.groupReadsRef(uid).Update(ctx, []firestore.Update{{FieldPath: firestore.FieldPath{"marks", gid}, Value: firestore.Delete}})
	if err != nil && status.Code(err) != codes.NotFound {
		return redactErr(fmt.Errorf("messaging: forget group mark: %w", err), uid, gid)
	}
	return nil
}

// asMap is the document as the plain maps MergeAll needs.
func (d groupReadsDoc) asMap() map[string]any {
	marks := make(map[string]any, len(d.Marks))
	for gid, m := range d.Marks {
		marks[gid] = map[string]any{"read": m.Read, "joinedAt": m.JoinedAt}
	}
	return map[string]any{"marks": marks}
}
