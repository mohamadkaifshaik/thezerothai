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
	// ExportGroupMessages is a page of the user's own messages in one group, by id after afterID.
	ExportGroupMessages(ctx context.Context, uid, gid, afterID string) ([]GroupMsgRow, error)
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
	Name     string            `json:"name"`
	JoinedAt time.Time         `json:"joinedAt"`
	Muted    bool              `json:"muted,omitempty"`
	Messages []exportGroupItem `json:"messages"`
}

type exportGroupItem struct {
	At       time.Time  `json:"at"`
	Text     *string    `json:"text,omitempty"`
	EditedAt *time.Time `json:"editedAt,omitempty"`
	Unsent   bool       `json:"unsent,omitempty"`
}

// writeGroups writes `,"groups":[...]` (groups newest join first, each one's messages newest first) when the source
// can export groups and the user is in at least one; nothing otherwise.
func (x *exporter) writeGroups(ctx context.Context, uid string, w io.Writer, enc *json.Encoder) error {
	src, ok := x.src.(GroupExportSource)
	if !ok {
		return nil
	}
	groups, err := src.ExportGroups(ctx, uid)
	if err != nil || len(groups) == 0 {
		return err
	}
	sort.SliceStable(groups, func(i, j int) bool { return groups[i].JoinedAt.After(groups[j].JoinedAt) })
	if _, err := io.WriteString(w, `,"groups":[`); err != nil {
		return fmt.Errorf("messaging: write messages export: %w", err)
	}
	for i, g := range groups {
		if i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return fmt.Errorf("messaging: write messages export: %w", err)
			}
		}
		item := exportGroup{Name: g.Name, JoinedAt: g.JoinedAt, Muted: g.Muted, Messages: []exportGroupItem{}}
		after := ""
		for {
			page, err := src.ExportGroupMessages(ctx, uid, g.ID, after)
			if err != nil {
				return err
			}
			for _, m := range page {
				if m.Event != groupEvText {
					continue
				}
				row := exportGroupItem{At: m.CreatedAt, Unsent: m.Unsent}
				if !m.Unsent {
					t := m.Text
					row.Text = &t
				}
				if !m.EditedAt.IsZero() {
					e := m.EditedAt
					row.EditedAt = &e
				}
				item.Messages = append(item.Messages, row)
			}
			if len(page) < lifecyclePage {
				break
			}
			after = page[len(page)-1].ID
		}
		sort.SliceStable(item.Messages, func(i, j int) bool { return item.Messages[i].At.After(item.Messages[j].At) })
		if err := enc.Encode(item); err != nil {
			return fmt.Errorf("messaging: write messages export: %w", err)
		}
	}
	if _, err := io.WriteString(w, "]"); err != nil {
		return fmt.Errorf("messaging: write messages export: %w", err)
	}
	return nil
}

// ExportGroups implements GroupExportSource: groups WHERE members array-contains uid (the automatic index).
func (r *FirestoreRepo) ExportGroups(ctx context.Context, uid string) ([]ExportGroup, error) {
	docs, err := r.client.Collection(groupsCollection).Where("members", "array-contains", uid).Documents(ctx).GetAll()
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: export groups: %w", err), uid)
	}
	out := make([]ExportGroup, 0, len(docs))
	for _, d := range docs {
		g, _, err := decodeGroup(d, nil)
		if err != nil {
			return nil, err
		}
		out = append(out, ExportGroup{ID: d.Ref.ID, Name: g.Name, JoinedAt: g.JoinedAt[uid], Muted: slices.Contains(g.Muted, uid)})
	}
	return out, nil
}

// ExportGroupMessages implements GroupExportSource: messages WHERE senderId == uid ORDER BY __name__, lifecyclePage a page.
func (r *FirestoreRepo) ExportGroupMessages(ctx context.Context, uid, gid, afterID string) ([]GroupMsgRow, error) {
	q := r.groupRef(gid).Collection(groupMsgCollection).Where("senderId", "==", uid).OrderBy(firestore.DocumentID, firestore.Asc)
	if afterID != "" {
		q = q.StartAfter(afterID)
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
