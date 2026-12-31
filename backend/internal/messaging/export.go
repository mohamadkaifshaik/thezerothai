package messaging

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"sort"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// ExportSource is the storage side of the `messages` export section (FirestoreRepo in production).
type ExportSource interface {
	ExportConversations(ctx context.Context, uid string) ([]ExportConv, error)
	ExportMessages(ctx context.Context, uid, convID string, after *ExportMsg) ([]ExportMsg, error)
	// GetEntry reads the caller's own entry of one conversation (folder from ExportConv.Folder): found false when missing.
	// Only a conversation whose peer is blocked needs it (the frozen peer snapshot).
	GetEntry(ctx context.Context, uid, convID, folder string) (entry EntryDoc, found bool, err error)
}

var _ ExportSource = (*FirestoreRepo)(nil)

// HandleSource looks up the current handles of the peers (identity.Directory satisfies it through Profiles).
type HandleSource interface {
	GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error)
}

// peerLookupChunk bounds one directory call (at most 50 ids).
const peerLookupChunk = 50

// exportConversation is one element of the section's `conversations` list. It names the peer by handle at export time
// and never by uid, and it carries no conversation or message id (both derive from the uids).
type exportConversation struct {
	PeerHandle  string       `json:"peerHandle"`
	PeerDeleted bool         `json:"peerDeleted,omitempty"`
	State       string       `json:"state"`
	CreatedAt   time.Time    `json:"createdAt"`
	ClearedAt   *time.Time   `json:"clearedAt,omitempty"`
	Messages    []exportItem `json:"messages"`
}

// exportItem is one message: the user's own with its text (F5), a received one as its time and the word "received" only.
// An end-to-end encrypted message, sent or received, is its direction, time, state and encrypted = true: no text and no
// post id (the server holds only ciphertext it cannot read). An own message whose text the plaintext purge deleted is its
// direction, time, state and textRemoved = true; a received one stays time and "received" only.
type exportItem struct {
	Direction string    `json:"direction"` // "sent" | "received"
	At        time.Time `json:"at"`
	State     string    `json:"state,omitempty"`
	Text      *string   `json:"text,omitempty"`
	// SharedPostID is the post a sent message shares (the id only, as stored); never on a received message.
	SharedPostID string `json:"sharedPostId,omitempty"`
	Encrypted    bool   `json:"encrypted,omitempty"`
	// TextRemoved marks an own sent plaintext message whose text the server deleted at the plaintext cut-over
	// (`opsctl messages purge-plaintext`): direction, time, state and textRemoved = true, no text and no post id.
	TextRemoved bool `json:"textRemoved,omitempty"`
}

// exportNote is the section's top-level "note": user-visible copy in the export file, written only when the export holds
// at least one encrypted message.
const exportNote = "Encrypted messages can only be read on your devices, so their content is not included in this export."

type exporter struct {
	src     ExportSource
	handles HandleSource
	social  Social
}

// NewExporter builds the `messages` export section on an ExportSource, a handle lookup and the caller's social
// context (a peer who blocked the caller is named by the handle frozen on the caller's entry, never the live one).
func NewExporter(src ExportSource, handles HandleSource, social Social) Exporter {
	return &exporter{src: src, handles: handles, social: social}
}

// ExportUser implements Exporter: {"conversations":[...]} streamed to w, then ,"groups":[...] when the user is in a group
// chat (groups_export.go), conversations newest first (by creation), each
// with its messages newest first, followed by ,"note":"..." only when at least one exported message is encrypted (an
// export without one is byte-identical to the section before encrypted messages existed). Own messages carry their full
// text; received ones only a time and "received" (F5, the peer's words are the peer's data); an encrypted message only its
// direction, time, state and encrypted = true, and the note says why; no peer uid appears. It reads every conversation
// and every message of both sides (the section orders the two; the message fields it needs only, never ciphertext), at
// most 50 peers per directory call. Memory: the conversation list and one page of 500 messages. An encrypted
// conversation's commit records and the user's welcomes are not exported: they are opaque MLS protocol records the user
// cannot read.
func (x *exporter) ExportUser(ctx context.Context, uid string, w io.Writer) error {
	convs, err := x.src.ExportConversations(ctx, uid)
	if err != nil {
		return err
	}
	sort.SliceStable(convs, func(i, j int) bool {
		if !convs[i].CreatedAt.Equal(convs[j].CreatedAt) {
			return convs[i].CreatedAt.After(convs[j].CreatedAt)
		}
		return convs[i].ID > convs[j].ID
	})
	handles, err := x.peerHandles(ctx, uid, convs)
	if err != nil {
		return err
	}
	if _, err := io.WriteString(w, `{"conversations":[`); err != nil {
		return fmt.Errorf("messaging: write messages export: %w", err)
	}
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false) // a file the user reads: & < > stay as typed
	anyEncrypted := false
	for i, c := range convs {
		if i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return fmt.Errorf("messaging: write messages export: %w", err)
			}
		}
		encrypted, _, err := x.writeConversation(ctx, uid, enc, c, handles[c.PeerUID])
		if err != nil {
			return err
		}
		anyEncrypted = anyEncrypted || encrypted
	}
	return x.writeEnd(ctx, uid, w, enc, anyEncrypted)
}

// writeEnd closes the conversations list and writes the groups and, when an exported message is encrypted, the note.
func (x *exporter) writeEnd(ctx context.Context, uid string, w io.Writer, enc *json.Encoder, anyEncrypted bool) error {
	if _, err := io.WriteString(w, "]"); err != nil {
		return fmt.Errorf("messaging: write messages export: %w", err)
	}
	encryptedGroups, err := x.writeGroups(ctx, uid, w, enc)
	if err != nil {
		return err
	}
	tail := "}\n"
	if anyEncrypted || encryptedGroups {
		note, err := json.Marshal(exportNote)
		if err != nil {
			return fmt.Errorf("messaging: encode messages export note: %w", err)
		}
		tail = `,"note":` + string(note) + "}\n"
	}
	if _, err := io.WriteString(w, tail); err != nil {
		return fmt.Errorf("messaging: write messages export: %w", err)
	}
	return nil
}

// ExportCursor resumes ExportUserPage: the creation time and id of the last conversation written and whether an encrypted
// message was written so far (the note at the end depends on it). The zero value starts the section. It is saved between
// export deliveries, so its JSON shape is a persisted contract.
type ExportCursor struct {
	AfterAt      time.Time `json:"afterAt"`
	AfterID      string    `json:"afterId"`
	AnyEncrypted bool      `json:"anyEncrypted,omitempty"`
}

// Bounds of one ExportUserPage call: it stops after the conversation that brings it to pageMaxMessages messages, or after
// pageMaxConversations conversations. One conversation is never split, so a single very large one is still one call.
const (
	pageMaxMessages      = 2000
	pageMaxConversations = 50
)

// ExportUserPage implements PagedExporter: one call writes the next conversations after cur (newest first, the same order
// as ExportUser), looking up the handles of their peers only; the first call also writes the opening and the last one the
// end (groups and note). Written one after another the pieces are exactly what ExportUser writes, so an account export too
// large for one delivery can stop between calls (audit P1-4). Each call re-reads the conversation list: a conversation
// created after the export started is left out, one deleted since is skipped.
func (x *exporter) ExportUserPage(ctx context.Context, uid string, cur ExportCursor, w io.Writer) (ExportCursor, bool, error) {
	convs, err := x.src.ExportConversations(ctx, uid)
	if err != nil {
		return ExportCursor{}, false, err
	}
	sort.SliceStable(convs, func(i, j int) bool {
		if !convs[i].CreatedAt.Equal(convs[j].CreatedAt) {
			return convs[i].CreatedAt.After(convs[j].CreatedAt)
		}
		return convs[i].ID > convs[j].ID
	})
	started := cur.AfterID != ""
	from := 0
	if started {
		// The first conversation that sorts after the cursor.
		from = sort.Search(len(convs), func(i int) bool {
			c := convs[i]
			return c.CreatedAt.Before(cur.AfterAt) || (c.CreatedAt.Equal(cur.AfterAt) && c.ID < cur.AfterID)
		})
	} else if _, err := io.WriteString(w, `{"conversations":[`); err != nil {
		return ExportCursor{}, false, fmt.Errorf("messaging: write messages export: %w", err)
	}
	// The batch: conversations until the message or conversation bound. Message counts are known only once written,
	// so the handles are looked up for pageMaxConversations ahead and the loop stops early on messages.
	batch := convs[from:min(from+pageMaxConversations, len(convs))]
	handles, err := x.peerHandles(ctx, uid, batch)
	if err != nil {
		return ExportCursor{}, false, err
	}
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false) // a file the user reads: & < > stay as typed
	next := cur
	msgs := 0
	for i, c := range batch {
		if started || i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return ExportCursor{}, false, fmt.Errorf("messaging: write messages export: %w", err)
			}
		}
		encrypted, n, err := x.writeConversation(ctx, uid, enc, c, handles[c.PeerUID])
		if err != nil {
			return ExportCursor{}, false, err
		}
		next = ExportCursor{AfterAt: c.CreatedAt, AfterID: c.ID, AnyEncrypted: next.AnyEncrypted || encrypted}
		msgs += n
		if from+i+1 < len(convs) && (i+1 == len(batch) || msgs >= pageMaxMessages) {
			return next, false, nil
		}
	}
	return ExportCursor{}, true, x.writeEnd(ctx, uid, w, enc, next.AnyEncrypted)
}

// writeConversation encodes one conversation and reports whether it holds an encrypted message. Its messages are collected
// one page at a time and written as a single object, so a conversation's memory is its own messages (at most the user's
// volume in one conversation).
func (x *exporter) writeConversation(ctx context.Context, uid string, enc *json.Encoder, c ExportConv, handle string) (encrypted bool, n int, err error) {
	item := exportConversation{PeerHandle: handle, PeerDeleted: c.PeerGone, State: c.State, CreatedAt: c.CreatedAt, Messages: []exportItem{}}
	if !c.ClearedAt.IsZero() {
		cleared := c.ClearedAt
		item.ClearedAt = &cleared
	}
	var after *ExportMsg
	for {
		page, err := x.src.ExportMessages(ctx, uid, c.ID, after)
		if err != nil {
			return false, 0, err
		}
		for _, m := range page {
			row := exportItem{Direction: "received", At: m.CreatedAt}
			switch {
			case m.Encrypted:
				if m.FromSelf {
					row.Direction = "sent"
				}
				row.State, row.Encrypted = m.State, true
				encrypted = true
			case m.FromSelf && m.TextRemoved:
				row = exportItem{Direction: "sent", At: m.CreatedAt, State: m.State, TextRemoved: true}
			case m.FromSelf:
				text := m.Text
				row = exportItem{Direction: "sent", At: m.CreatedAt, State: m.State, Text: &text, SharedPostID: m.SharedPostID}
			}
			item.Messages = append(item.Messages, row)
		}
		if len(page) < lifecyclePage {
			break
		}
		last := page[len(page)-1]
		after = &last
	}
	if err := enc.Encode(item); err != nil {
		return false, 0, fmt.Errorf("messaging: write messages export: %w", err)
	}
	return encrypted, len(item.Messages), nil
}

// peerHandles maps each peer uid to the handle the export shows. A peer who is blocked either way (the caller's Blocked, the
// caller's BlockedBy, or every peer when BlockedByOverflow) is never looked up in the directory (security review M-2: a
// renamed handle of someone who blocked the caller must not leak): the handle is the one frozen on the caller's own entry, read
// once for that conversation, or none when the entry is gone or names another peer (frozenPeer, the same rule as the thread
// header). Every other live peer is looked up in directory calls of at most 50; a deleted or suspended peer is absent (empty).
// The caller's graph is read (Social, cached 60 s) only when there is a peer to decide about; a graph error fails the section
// (fail closed, the job retries).
func (x *exporter) peerHandles(ctx context.Context, uid string, convs []ExportConv) (map[string]string, error) {
	seen := map[string]bool{}
	var peers []ExportConv
	for _, c := range convs {
		if c.PeerUID != "" && !c.PeerGone && !seen[c.PeerUID] {
			seen[c.PeerUID] = true
			peers = append(peers, c)
		}
	}
	out := make(map[string]string, len(peers))
	if len(peers) == 0 {
		return out, nil
	}
	snap, err := x.social.Snapshot(ctx, uid)
	if err != nil {
		return nil, fmt.Errorf("messaging: export social context: %w", err)
	}
	var uids []string
	for _, c := range peers {
		if !snap.Blocked[c.PeerUID] && !peerBlockedCaller(snap, c.PeerUID) {
			uids = append(uids, c.PeerUID)
			continue
		}
		entry, found, err := x.src.GetEntry(ctx, uid, c.ID, c.Folder)
		if err != nil {
			return nil, fmt.Errorf("messaging: export frozen peer: %w", err)
		}
		var own *EntryDoc
		if found {
			own = &entry
		}
		if frozen, ok := frozenPeer(c.PeerUID, own); ok {
			out[c.PeerUID] = frozen.Handle
		}
	}
	for start := 0; start < len(uids); start += peerLookupChunk {
		got, err := x.handles.GetProfiles(ctx, uids[start:min(start+peerLookupChunk, len(uids))])
		if err != nil {
			return nil, fmt.Errorf("messaging: export peer handles: %w", err)
		}
		for u, p := range got {
			out[u] = p.Handle
		}
	}
	return out, nil
}
