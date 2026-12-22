package messaging

// chat_settings.go is UpdateChatSettings: what one person keeps for themselves about a chat, pinned, archived and muted.
//
// Pinned and archived live where the caller's list is read from (their dmInbox entry; the group document, by member). A
// mute lives where a send reads it anyway (the conversation; the group document), so no send pays for it; a
// conversation's is repeated on the caller's entry, which is what their list shows.

import (
	"context"
	"errors"
	"fmt"
	"maps"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/types/known/timestamppb"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// InboxOrganizeFlagName is the wire name of FEATURE_INBOX_ORGANIZE.
const InboxOrganizeFlagName = "inbox_organize"

const (
	kindChatSettings = "update_chat_settings"
	// MaxPinnedChats bounds a caller's pinned chats, conversations and groups together.
	MaxPinnedChats   = 5
	limitPinnedChats = "pinned_chats"
	// maxArchivedCount bounds archived_count, and maxArchivedGroups the groups of an archived_only answer.
	maxArchivedCount  = 100
	maxArchivedGroups = 100
)

// mutedAlways is how a conversation's mute without an end is stored: a time that never comes.
var mutedAlways = time.Date(9999, 1, 1, 0, 0, 0, 0, time.UTC)

// errPinnedLimit is a pin past MaxPinnedChats.
var errPinnedLimit = errors.New("messaging: too many pinned chats")

// ChatSettingsChange is what UpdateChatSettings changes; a nil field is kept.
type ChatSettingsChange struct {
	Pinned, Archived *bool
	// MuteUntil: the zero time ends the mute, mutedAlways has no end.
	MuteUntil *time.Time
	// PinsLeft: the caller has fewer than MaxPinnedChats pinned chats (read before a pin only).
	PinsLeft bool
}

// chatSettingsOf is the change a request asks for at now. Pinning takes a chat out of the archive and archiving unpins it;
// asking for both is VALIDATION "archived".
func chatSettingsOf(req *messagingv1.UpdateChatSettingsRequest, now time.Time) (ChatSettingsChange, error) {
	c := ChatSettingsChange{Pinned: req.Pinned, Archived: req.Archived}
	no := false
	switch {
	case req.GetPinned() && req.GetArchived():
		return c, apierr.Validation("archived", "an archived chat cannot be pinned")
	case req.GetPinned():
		c.Archived = &no
	case req.GetArchived():
		c.Pinned = &no
	}
	until := func(d time.Duration) *time.Time { t := wireTime(now.Add(d)); return &t }
	switch req.GetMute() {
	case messagingv1.ChatMute_CHAT_MUTE_UNSPECIFIED:
	case messagingv1.ChatMute_CHAT_MUTE_OFF:
		c.MuteUntil = &time.Time{}
	case messagingv1.ChatMute_CHAT_MUTE_8_HOURS:
		c.MuteUntil = until(8 * time.Hour)
	case messagingv1.ChatMute_CHAT_MUTE_1_WEEK:
		c.MuteUntil = until(7 * 24 * time.Hour)
	case messagingv1.ChatMute_CHAT_MUTE_ALWAYS:
		c.MuteUntil = &mutedAlways
	default:
		return c, apierr.Validation("mute", "mute must be off, 8 hours, 1 week or always")
	}
	if c.Pinned == nil && c.Archived == nil && c.MuteUntil == nil {
		return c, apierr.Validation("pinned", "set at least one of pinned, archived and mute")
	}
	return c, nil
}

// organizes reports whether FEATURE_INBOX_ORGANIZE is on for uid.
func (s *service) organizes(uid string) bool {
	return s.flags != nil && s.flags.Enabled(uid, InboxOrganizeFlagName)
}

// UpdateChatSettings implements the RPC.
func (s *service) UpdateChatSettings(ctx context.Context, uid string, req *messagingv1.UpdateChatSettingsRequest) (*messagingv1.UpdateChatSettingsResponse, error) {
	gid, convID := req.GetGroupId(), req.GetConversationId()
	guard := s.guard
	if gid != "" {
		guard = s.groupGuard
	}
	if err := guard(ctx, uid, notGloballyOff); err != nil {
		return nil, err
	}
	if err := s.guardClassFlag(ctx, uid, perCaller, InboxOrganizeFlagName); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindChatSettings)
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "organizing your chats"); err != nil {
		return nil, err
	}
	if !idempotency.KeyFormatValid(req.GetIdempotencyKey()) {
		return nil, invalidKey()
	}
	if (gid == "") == (convID == "") || (gid == "" && !ValidID(convID)) {
		return nil, apierr.Validation("conversation_id", "name one conversation or one group")
	}
	if gid != "" {
		if err := validGroupID(gid); err != nil {
			return nil, err
		}
		logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
	} else {
		logger.SetRequestField(ctx, fieldConvHash, logger.HashConversation(convID))
	}
	now := s.d.Now()
	change, err := chatSettingsOf(req, now)
	if err != nil {
		return nil, err
	}
	if s.d.Repo == nil || (gid != "" && s.d.Groups == nil) {
		return nil, errors.New("messaging: chat settings are not configured")
	}
	if change.Pinned != nil && *change.Pinned {
		if change.PinsLeft, err = s.pinsLeft(ctx, uid); err != nil {
			return nil, s.failure(ctx, kindChatSettings, uid, convID+gid, err)
		}
	}
	var out *messagingv1.ChatSettings
	if gid != "" {
		out, err = s.groupChatSettings(ctx, uid, gid, change, now)
	} else {
		var e EntryDoc
		e, err = s.d.Repo.UpdateChatSettings(ctx, uid, convID, change, now)
		out = entrySettings(e, now)
	}
	switch {
	case errors.Is(err, errPinnedLimit):
		logger.SetRequestField(ctx, "limit_name", limitPinnedChats)
		return nil, apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, fmt.Sprintf("you can pin up to %d chats", MaxPinnedChats)).
			WithMeta("limit", limitPinnedChats)
	case err != nil:
		return nil, s.failure(ctx, kindChatSettings, uid, convID+gid, err)
	}
	return &messagingv1.UpdateChatSettingsResponse{Settings: out}, nil
}

// pinsLeft reports whether the caller may pin one more chat (2 count reads). It is read before the change: two devices
// pinning in the same moment can end one over the limit, which the lists show like any other pin.
func (s *service) pinsLeft(ctx context.Context, uid string) (bool, error) {
	n, err := s.d.Repo.CountPinned(ctx, uid)
	if err != nil || n >= MaxPinnedChats || s.d.Groups == nil {
		return n < MaxPinnedChats, err
	}
	pinned, err := s.d.Groups.ListOrganizedGroups(ctx, uid, groupsPinned, MaxPinnedChats)
	return int(n)+len(pinned) < MaxPinnedChats, err
}

// groupChatSettings is UpdateChatSettings of a group: one transaction on the group document, no system line, no nudge.
func (s *service) groupChatSettings(ctx context.Context, uid, gid string, c ChatSettingsChange, now time.Time) (*messagingv1.ChatSettings, error) {
	g, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		changed := false
		if c.Pinned != nil && *c.Pinned != slices.Contains(g.PinnedBy, uid) {
			if *c.Pinned && !c.PinsLeft {
				return nil, false, errPinnedLimit
			}
			g.PinnedBy, changed = setMember(g.PinnedBy, uid, *c.Pinned), true
		}
		if c.Archived != nil && *c.Archived != slices.Contains(g.ArchivedBy, uid) {
			g.ArchivedBy, changed = setMember(g.ArchivedBy, uid, *c.Archived), true
		}
		if c.MuteUntil != nil && g.setMute(uid, *c.MuteUntil) {
			changed = true
		}
		return nil, changed, nil
	})
	if err != nil {
		return nil, err
	}
	return groupSettings(g, uid, now), nil
}

// setMute mutes uid until a time (mutedAlways: Muted, which an app from before timed mutes also shows) or ends the mute
// (the zero time); false when nothing changed.
func (g *GroupDoc) setMute(uid string, until time.Time) bool {
	always, was := until.Equal(mutedAlways), slices.Contains(g.Muted, uid)
	timed := until
	if always {
		timed = time.Time{}
	}
	if always == was && g.MutedUntil[uid].Equal(timed) {
		return false
	}
	g.Muted = setMember(g.Muted, uid, always)
	g.MutedUntil = maps.Clone(g.MutedUntil)
	delete(g.MutedUntil, uid)
	if !timed.IsZero() {
		if g.MutedUntil == nil {
			g.MutedUntil = map[string]time.Time{}
		}
		g.MutedUntil[uid] = timed
	}
	return true
}

// setMember is list with uid in it or not.
func setMember(list []string, uid string, in bool) []string {
	out := slices.DeleteFunc(slices.Clone(list), func(m string) bool { return m == uid })
	if in {
		out = append(out, uid)
	}
	return out
}

// mutedFor reports whether member holds their alerts back at now; timed is whether their timed mutes count (their
// inbox_organize).
func (g GroupDoc) mutedFor(member string, now time.Time, timed bool) bool {
	return slices.Contains(g.Muted, member) || (timed && g.MutedUntil[member].After(now))
}

// unarchive takes the group out of the archive for a new message by sender: for the sender, and for every member who did
// not mute it.
func (g *GroupDoc) unarchive(sender string, now time.Time) {
	g.ArchivedBy = slices.DeleteFunc(slices.Clone(g.ArchivedBy), func(m string) bool {
		return m == sender || !g.mutedFor(m, now, true)
	})
}

// groupSettings and entrySettings are a chat's settings for its caller, a mute that has ended being none.
func groupSettings(g GroupDoc, uid string, now time.Time) *messagingv1.ChatSettings {
	until := g.MutedUntil[uid]
	if slices.Contains(g.Muted, uid) {
		until = mutedAlways
	}
	return settingsOf(slices.Contains(g.PinnedBy, uid), slices.Contains(g.ArchivedBy, uid), until, now)
}

func entrySettings(e EntryDoc, now time.Time) *messagingv1.ChatSettings {
	return settingsOf(!e.PinnedAt.IsZero(), !e.ArchivedAt.IsZero(), e.MutedUntil, now)
}

func settingsOf(pinned, archived bool, until, now time.Time) *messagingv1.ChatSettings {
	out := &messagingv1.ChatSettings{Pinned: pinned, Archived: archived, Muted: until.After(now)}
	if out.Muted && !until.Equal(mutedAlways) {
		out.MutedUntil = timestamppb.New(until)
	}
	return out
}

// applyEntry is the change to a dmInbox entry at now, and the fields to write for it (none: nothing changed). Shared with
// the unit tests' fake.
func (c ChatSettingsChange) applyEntry(e *EntryDoc, now time.Time) ([]firestore.Update, error) {
	var ups []firestore.Update
	set := func(path string, at *time.Time, to time.Time) {
		*at = to
		var v any = to
		if to.IsZero() {
			v = firestore.Delete
		}
		ups = append(ups, firestore.Update{Path: path, Value: v})
	}
	stamp := func(on bool) time.Time {
		if on {
			return now
		}
		return time.Time{}
	}
	if c.Pinned != nil && *c.Pinned == e.PinnedAt.IsZero() {
		if *c.Pinned && !c.PinsLeft {
			return nil, errPinnedLimit
		}
		set("pinnedAt", &e.PinnedAt, stamp(*c.Pinned))
	}
	if c.Archived != nil && *c.Archived == e.ArchivedAt.IsZero() {
		set("archivedAt", &e.ArchivedAt, stamp(*c.Archived))
	}
	if c.MuteUntil != nil && !c.MuteUntil.Equal(e.MutedUntil) {
		set("mutedUntil", &e.MutedUntil, *c.MuteUntil)
	}
	if len(ups) > 0 {
		// The caller's other devices see the row in their next since refresh.
		set("changedAt", &e.ChangedAt, notBefore(now, e.ChangedAt))
	}
	return ups, nil
}

// UpdateChatSettings implements Repo: reads the conversation and the caller's dmInbox entry (2), writes the entry and, for
// a mute, the conversation (2). A chat that is only in the caller's requests is ErrNotFound.
func (r *FirestoreRepo) UpdateChatSettings(ctx context.Context, uid, convID string, c ChatSettingsChange, at time.Time) (EntryDoc, error) {
	var out EntryDoc
	attempts, err := store.RunTransactionRetry(ctx, r.client, store.TxnRetry{Timeout: txTimeout, MaxRuns: maxTxRuns, Backoff: txBackoff},
		func(ctx context.Context, tx *firestore.Transaction) error {
			out = EntryDoc{}
			conv, err := r.txConversation(ctx, tx, convID)
			if err != nil {
				return err
			}
			if conv == nil || !conv.hasParticipant(uid) {
				return ErrNotFound
			}
			ref := r.inboxRef(uid, convID)
			snap, err := tx.Get(ref)
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			if err != nil {
				return fmt.Errorf("messaging: read entry: %w", err)
			}
			if err := snap.DataTo(&out); err != nil {
				return fmt.Errorf("messaging: decode entry: %w", err)
			}
			before := out.MutedUntil
			ups, err := c.applyEntry(&out, wireTime(at))
			if err != nil || len(ups) == 0 {
				return err
			}
			b := store.NewFirestoreTxBatch(tx)
			b.Update(ref, ups)
			if !out.MutedUntil.Equal(before) {
				var v any = out.MutedUntil
				if out.MutedUntil.IsZero() {
					v = firestore.Delete
				}
				b.Update(r.convRef(convID), []firestore.Update{{FieldPath: firestore.FieldPath{"mutedUntil", uid}, Value: v}})
			}
			return b.Err()
		})
	store.NoteTxnAttempts(ctx, "messaging_txn_contention", attempts)
	return out, err
}

// inboxBy is the caller's dmInbox entries that have field set (pinnedAt, archivedAt), latest first: the automatic
// single-field index, which leaves out an entry without it.
func (r *FirestoreRepo) inboxBy(uid, field string) firestore.Query {
	return r.client.Collection(usersCollection).Doc(uid).Collection(dmInboxCollection).OrderBy(field, firestore.Desc)
}

// CountPinned and CountArchived implement Repo: at most MaxPinnedChats and maxArchivedCount.
func (r *FirestoreRepo) CountPinned(ctx context.Context, uid string) (int64, error) {
	return countOf(ctx, r.inboxBy(uid, "pinnedAt").Limit(MaxPinnedChats), "pinned conversations")
}

func (r *FirestoreRepo) CountArchived(ctx context.Context, uid string) (int64, error) {
	return countOf(ctx, r.inboxBy(uid, "archivedAt").Limit(maxArchivedCount), "archived conversations")
}

// countOf is a query's count (one read per 1,000 index entries).
func countOf(ctx context.Context, q firestore.Query, what string) (int64, error) {
	res, err := q.NewAggregationQuery().WithCount("count").Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("messaging: count %s: %w", what, err)
	}
	var out struct {
		Count int64 `firestore:"count"`
	}
	if err := res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("messaging: decode count of %s: %w", what, err)
	}
	return out.Count, nil
}

// ListPinned implements Repo.
func (r *FirestoreRepo) ListPinned(ctx context.Context, uid string) ([]EntryRow, error) {
	return entryRows(ctx, r.inboxBy(uid, "pinnedAt").Limit(MaxPinnedChats), "pinned")
}

// The fields ListOrganizedGroups lists by.
const (
	groupsPinned   = "pinnedBy"
	groupsArchived = "archivedBy"
)

// ListOrganizedGroups implements GroupRepo: groups WHERE field array-contains uid (the automatic index; no order, so no
// composite one), sorted here.
func (r *FirestoreRepo) ListOrganizedGroups(ctx context.Context, uid, field string, limit int) ([]GroupRow, error) {
	docs, err := r.client.Collection(groupsCollection).Where(field, "array-contains", uid).Limit(limit).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("messaging: list %s groups: %w", field, err)
	}
	out := make([]GroupRow, 0, len(docs))
	for _, d := range docs {
		g, _, err := decodeGroup(d, nil)
		if err != nil {
			return nil, err
		}
		out = append(out, GroupRow{ID: d.Ref.ID, GroupDoc: g})
	}
	sortGroupRows(out)
	return out, nil
}

// CountArchivedGroups implements GroupRepo.
func (r *FirestoreRepo) CountArchivedGroups(ctx context.Context, uid string) (int64, error) {
	return countOf(ctx, r.client.Collection(groupsCollection).Where(groupsArchived, "array-contains", uid).Limit(maxArchivedCount), "archived groups")
}

// sortGroupRows is the ListGroups order.
func sortGroupRows(rows []GroupRow) {
	slices.SortFunc(rows, func(a, b GroupRow) int { return b.UpdatedAt.Compare(a.UpdatedAt) })
}
