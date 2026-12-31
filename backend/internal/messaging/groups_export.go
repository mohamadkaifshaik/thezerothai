package messaging

// groups_export.go is the group part of the `messages` export section: every group the user is a member of, by name and
// join time, with the messages the user sent there (their own words only; other members' messages are theirs).

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"slices"
	"sort"
	"time"

	"cloud.google.com/go/firestore"
)

// GroupExportSource is the storage side of the group export. It is optional on an ExportSource (FirestoreRepo
// implements it): without it, or without any group, the section is byte-identical to the one before groups existed.
type GroupExportSource interface {
	ExportGroups(ctx context.Context, uid string) ([]ExportGroup, error)
	// ExportGroupMessages is a page of the user's own messages in one group, ordered by descending creation time and id.
	ExportGroupMessages(ctx context.Context, uid, gid string, after *GroupMsgRow) ([]GroupMsgRow, error)
}

var _ GroupExportSource = (*FirestoreRepo)(nil)

// ExportGroup is one group of the export.
type ExportGroup struct {
	ID       string
	Name     string
	JoinedAt time.Time
	// Muted: the person muted the group (their own setting).
	Muted bool
}

type exportGroup struct {
	Name     string    `json:"name"`
	JoinedAt time.Time `json:"joinedAt"`
	Muted    bool      `json:"muted,omitempty"`
}

type exportGroupItem struct {
	At       time.Time  `json:"at"`
	Text     *string    `json:"text,omitempty"`
	EditedAt *time.Time `json:"editedAt,omitempty"`
	Unsent   bool       `json:"unsent,omitempty"`
	// Encrypted: the server never had the words, so there is no text (exportNote says so once for the file).
	Encrypted bool `json:"encrypted,omitempty"`
}

// writeGroups writes `,"groups":[...]` (groups newest join first, each one's messages newest first) when the source
// can export groups and the user is in at least one; nothing otherwise. encrypted: one of the messages was.
func (x *exporter) writeGroups(ctx context.Context, uid string, w io.Writer, enc *json.Encoder) (encrypted bool, err error) {
	src, ok := x.src.(GroupExportSource)
	if !ok {
		return false, nil
	}
	groups, err := src.ExportGroups(ctx, uid)
	if err != nil || len(groups) == 0 {
		return false, err
	}
	sort.SliceStable(groups, func(i, j int) bool { return groups[i].JoinedAt.After(groups[j].JoinedAt) })
	if _, err := io.WriteString(w, `,"groups":[`); err != nil {
		return false, fmt.Errorf("messaging: write messages export: %w", err)
	}
	for i, g := range groups {
		if i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return false, fmt.Errorf("messaging: write messages export: %w", err)
			}
		}
		header, err := json.Marshal(exportGroup{Name: g.Name, JoinedAt: g.JoinedAt, Muted: g.Muted})
		if err != nil {
			return false, err
		}
		if _, err = w.Write(header[:len(header)-1]); err != nil {
			return false, err
		}
		if _, err = io.WriteString(w, `,"messages":[`); err != nil {
			return false, err
		}
		first := true
		var after *GroupMsgRow
		for {
			page, err := src.ExportGroupMessages(ctx, uid, g.ID, after)
			if err != nil {
				return false, err
			}
			for _, m := range page {
				if m.Event != groupEvText {
					continue
				}
				row := exportGroupItem{At: m.CreatedAt, Unsent: m.Unsent || m.Removed, Encrypted: m.MlsGen > 0}
				encrypted = encrypted || row.Encrypted
				if !row.Unsent && !row.Encrypted {
					t := m.Text
					row.Text = &t
				}
				if !m.EditedAt.IsZero() {
					e := m.EditedAt
					row.EditedAt = &e
				}
				if !first {
					if _, err := io.WriteString(w, ","); err != nil {
						return false, err
					}
				}
				first = false
				if err := enc.Encode(row); err != nil {
					return false, fmt.Errorf("messaging: stream group message: %w", err)
				}
			}
			if len(page) < lifecyclePage {
				break
			}
			last := page[len(page)-1]
			after = &last
		}
		if _, err := io.WriteString(w, "]}"); err != nil {
			return false, fmt.Errorf("messaging: write messages export: %w", err)
		}
	}
	if _, err := io.WriteString(w, "]"); err != nil {
		return false, fmt.Errorf("messaging: write messages export: %w", err)
	}
	return encrypted, nil
}

// ExportGroups implements GroupExportSource: groups WHERE members array-contains uid (the automatic index).
func (r *FirestoreRepo) ExportGroups(ctx context.Context, uid string) ([]ExportGroup, error) {
	base := r.client.Collection(groupsCollection).Where("members", "array-contains", uid).OrderBy(firestore.DocumentID, firestore.Asc).Limit(lifecyclePage)
	q := base
	var out []ExportGroup
	for {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return nil, redactErr(fmt.Errorf("messaging: export groups: %w", err), uid)
		}

		for _, d := range docs {
			g, _, err := decodeGroup(d, nil)
			if err != nil {
				return nil, err
			}
			out = append(out, ExportGroup{ID: d.Ref.ID, Name: g.Name, JoinedAt: g.JoinedAt[uid], Muted: slices.Contains(g.Muted, uid)})
		}
		if len(docs) < lifecyclePage {
			break
		}
		q = base.StartAfter(docs[len(docs)-1].Ref.ID)
	}
	return out, nil
}

// ExportGroupMessages implements GroupExportSource: messages WHERE senderId == uid ORDER BY createdAt DESC, __name__ DESC, lifecyclePage a page.
func (r *FirestoreRepo) ExportGroupMessages(ctx context.Context, uid, gid string, after *GroupMsgRow) ([]GroupMsgRow, error) {
	// Project at the storage boundary. The export worker never needs MLS
	// payloads, commitments, keys, target ids or sender identifiers.
	q := r.groupRef(gid).Collection(groupMsgCollection).
		Where("senderId", "==", uid).
		OrderBy("createdAt", firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc).
		Select("event", "createdAt", "editedAt", "unsent", "removed", "text", "mlsGen")
	if after != nil {
		q = q.StartAfter(after.CreatedAt, after.ID)
	}
	docs, err := q.Limit(lifecyclePage).Documents(ctx).GetAll()
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: export group messages: %w", err), uid, gid)
	}
	out := make([]GroupMsgRow, 0, len(docs))
	for _, d := range docs {
		m, _, err := decodeGroupMsg(d, nil)
		if err != nil {
			return nil, err
		}
		out = append(out, GroupMsgRow{ID: d.Ref.ID, GroupMsgDoc: m})
	}
	return out, nil
}
