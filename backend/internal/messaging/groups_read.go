package messaging

// groups_read.go is the read side of plaintext group chats: GetGroup, ListGroups, ListGroupMessages and the wire shapes.

import (
	"context"
	"errors"
	"slices"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Request-line kinds of the group reads.
const (
	kindGetGroup          = "get_group"
	kindListGroups        = "list_groups"
	kindListGroupMessages = "list_group_messages"
	opGroupRead           = "group_read"
)

// groupSinceOverlap is how far a since token reaches back before the newest change it saw, so a write stamped a little
// earlier by another instance (clock skew) is still returned; the client deduplicates by id.
const groupSinceOverlap = 2 * time.Second

// sinceFloorID is the since cursor's document id: "0" sorts before every 32-hex id, so every change at the cursor's time
// is returned.
const sinceFloorID = "0"

func groupsPageBinding(uid string) string { return "messaging|groups|page|" + uid }
func groupMsgsPageBinding(uid, gid string) string {
	return "messaging|groupmsgs|page|" + uid + "|" + gid
}
func groupMsgsSinceBinding(uid, gid string) string {
	return "messaging|groupmsgs|since|" + uid + "|" + gid
}

// groupReadGate is the start of every group read: both flags not globally off, the kind, and the repo and cursor key.
func (s *service) groupReadGate(ctx context.Context, uid, kind string) error {
	if err := s.groupGuard(ctx, uid, notGloballyOff); err != nil {
		return err
	}
	logger.SetRequestField(ctx, fieldKind, kind)
	if s.d.Groups == nil || len(s.d.CursorKey) == 0 {
		return errors.New("messaging: group chats are not configured")
	}
	return nil
}

// memberGroup reads a group the caller is a member of (and an admin of, when admin is true): the one NOT_FOUND for an
// unknown group or a non-member, PERMISSION_DENIED for a member who is not an admin.
func (s *service) memberGroup(ctx context.Context, uid, gid string, admin bool) (GroupDoc, error) {
	g, found, err := s.d.Groups.GetGroup(ctx, gid)
	switch {
	case err != nil:
		return GroupDoc{}, s.failure(ctx, opGroupRead, uid, gid, err)
	case !found || !g.isMember(uid):
		return GroupDoc{}, notFound()
	case admin && !g.isAdmin(uid):
		return GroupDoc{}, s.groupErr(ctx, uid, gid, errNotGroupAdmin)
	}
	return g, nil
}

// GetGroup implements the RPC: one group with its members.
func (s *service) GetGroup(ctx context.Context, uid string, req *messagingv1.GetGroupRequest) (*messagingv1.GetGroupResponse, error) {
	if err := s.groupReadGate(ctx, uid, kindGetGroup); err != nil {
		return nil, err
	}
	gid := req.GetGroupId()
	if err := validGroupID(gid); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
	g, err := s.memberGroup(ctx, uid, gid, false)
	if err != nil {
		return nil, err
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	return &messagingv1.GetGroupResponse{Group: out}, nil
}

// ListGroups implements the RPC: the caller's groups, newest activity first, without members.
func (s *service) ListGroups(ctx context.Context, uid string, req *messagingv1.ListGroupsRequest) (*messagingv1.ListGroupsResponse, error) {
	if err := s.groupReadGate(ctx, uid, kindListGroups); err != nil {
		return nil, err
	}
	if req.GetArchivedOnly() {
		return s.listArchivedGroups(ctx, uid)
	}
	size := clampPage(req.GetPageSize(), groupPageDefault, groupPageMax)
	now := s.d.Now()
	var after *cursor.Cursor
	if tok := req.GetPageToken(); tok != "" {
		c, err := cursor.DecodeAtTTL(s.d.CursorKey, groupsPageBinding(uid), tok, now, s.tokenTTL())
		if err != nil {
			return nil, invalidPageToken()
		}
		after = &c
	}
	rows, err := s.d.Groups.ListGroups(ctx, uid, after, size)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, "", err)
	}
	resp := &messagingv1.ListGroupsResponse{}
	if resp.Groups, err = s.groupProtos(ctx, uid, rows); err != nil {
		return nil, err
	}
	if after == nil && s.organizes(uid) {
		if err := s.addOrganizedGroups(ctx, uid, rows, resp); err != nil {
			return nil, s.failure(ctx, opGroupRead, uid, "", err)
		}
	}
	if len(rows) == size {
		last := rows[len(rows)-1]
		resp.NextPageToken = cursor.EncodeAt(s.d.CursorKey, groupsPageBinding(uid), cursor.Cursor{CreatedAt: last.UpdatedAt, DocID: last.ID}, now)
	}
	logger.SetRequestField(ctx, fieldResults, len(rows))
	return resp, nil
}

// groupFaces is how many other members a list row shows in the group's picture.
const groupFaces = 2

// facesOf is the first groupFaces members of g besides uid.
func facesOf(g GroupDoc, uid string) []string {
	var out []string
	for _, m := range g.Members {
		if m != uid && len(out) < groupFaces {
			out = append(out, m)
		}
	}
	return out
}

// groupSnapshot is a member as a client shows them.
func groupSnapshot(uid string, p identity.Profile) *commonv1.AuthorSnapshot {
	pd := peerDocOf(p)
	return &commonv1.AuthorSnapshot{UserId: uid, Handle: pd.Handle, DisplayName: pd.DisplayName, AvatarUrl: pd.AvatarThumbURL, Verified: pd.Verified}
}

// addFaces fills the faces of out, the list rows of rows: one batched read of cached profiles for the page. The pictures are
// not worth the list, so a failed read leaves them out.
func (s *service) addFaces(ctx context.Context, uid string, rows []GroupRow, out []*messagingv1.Group) {
	var all []string
	for _, r := range rows {
		for _, m := range facesOf(r.GroupDoc, uid) {
			if !slices.Contains(all, m) {
				all = append(all, m)
			}
		}
	}
	if len(all) == 0 || s.d.Profiles == nil {
		return
	}
	profiles, err := s.profilesOf(ctx, all)
	if err != nil {
		logger.SetRequestField(ctx, "group_faces", "failed")
		return
	}
	for i, r := range rows {
		for _, m := range facesOf(r.GroupDoc, uid) {
			if p, ok := profiles[m]; ok {
				out[i].Faces = append(out[i].Faces, groupSnapshot(m, p))
			}
		}
	}
}

// groupProtos is rows as the list shows them: faces, not members.
func (s *service) groupProtos(ctx context.Context, uid string, rows []GroupRow) ([]*messagingv1.Group, error) {
	marks, err := s.groupMarks(ctx, uid, rows...)
	if err != nil {
		return nil, err
	}
	var out []*messagingv1.Group
	for _, r := range rows {
		g, err := s.groupProtoMarked(ctx, uid, r.ID, r.GroupDoc, marks[r.ID], false)
		if err != nil {
			return nil, err
		}
		out = append(out, g)
	}
	s.addFaces(ctx, uid, rows, out)
	return out, nil
}

// listArchivedGroups is ListGroups with archived_only.
func (s *service) listArchivedGroups(ctx context.Context, uid string) (*messagingv1.ListGroupsResponse, error) {
	if err := s.guardClassFlag(ctx, uid, perCaller, InboxOrganizeFlagName); err != nil {
		return nil, err
	}
	rows, err := s.d.Groups.ListOrganizedGroups(ctx, uid, groupsArchived, maxArchivedGroups)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, "", err)
	}
	groups, err := s.groupProtos(ctx, uid, rows)
	return &messagingv1.ListGroupsResponse{Groups: groups}, err
}

// addOrganizedGroups adds to a first page the pinned groups that are not on it and the archived count.
func (s *service) addOrganizedGroups(ctx context.Context, uid string, page []GroupRow, resp *messagingv1.ListGroupsResponse) error {
	pinned, err := s.d.Groups.ListOrganizedGroups(ctx, uid, groupsPinned, MaxPinnedChats)
	if err != nil {
		return err
	}
	pinned = slices.DeleteFunc(pinned, func(r GroupRow) bool {
		return slices.ContainsFunc(page, func(p GroupRow) bool { return p.ID == r.ID })
	})
	if resp.Pinned, err = s.groupProtos(ctx, uid, pinned); err != nil {
		return err
	}
	resp.ArchivedCount, err = s.d.Groups.CountArchivedGroups(ctx, uid)
	return err
}

// ListGroupMessages implements the RPC: a page newest first, or the changes after a since token oldest first; only
// messages created after the caller joined; people the caller blocked left out.
func (s *service) ListGroupMessages(ctx context.Context, uid string, req *messagingv1.ListGroupMessagesRequest) (*messagingv1.ListGroupMessagesResponse, error) {
	if err := s.groupReadGate(ctx, uid, kindListGroupMessages); err != nil {
		return nil, err
	}
	gid := req.GetGroupId()
	if err := validGroupID(gid); err != nil {
		return nil, err
	}
	if req.GetPageToken() != "" && req.GetSinceToken() != "" {
		return nil, apierr.Validation("since_token", "page_token and since_token cannot be combined")
	}
	logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
	now := s.d.Now()
	q := GroupMsgQuery{Limit: clampPage(req.GetPageSize(), groupMsgPageDefault, groupMsgPageMax)}
	if tok := req.GetPageToken(); tok != "" {
		c, err := cursor.DecodeAtTTL(s.d.CursorKey, groupMsgsPageBinding(uid, gid), tok, now, s.tokenTTL())
		if err != nil {
			return nil, invalidPageToken()
		}
		q.After = &c
	}
	if tok := req.GetSinceToken(); tok != "" {
		c, err := cursor.DecodeAtTTL(s.d.CursorKey, groupMsgsSinceBinding(uid, gid), tok, now, s.tokenTTL())
		if err != nil {
			return nil, apierr.Validation("since_token", "invalid or expired since_token")
		}
		q.Since, q.Limit = &c, groupSincePage
	}
	logger.SetRequestField(ctx, fieldPoll, q.Since != nil)
	g, err := s.memberGroup(ctx, uid, gid, false)
	if err != nil {
		return nil, err
	}
	q.MinCreated = g.JoinedAt[uid]
	rows, err := s.d.Groups.ListGroupMessages(ctx, gid, q)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, gid, err)
	}
	blocked, err := s.blockedSet(ctx, uid)
	if err != nil {
		return nil, err
	}
	resp := &messagingv1.ListGroupMessagesResponse{}
	// newest is the newest change seen: a since token holds it minus groupSinceOverlap.
	var newest time.Time
	if q.Since != nil {
		newest = q.Since.CreatedAt.Add(groupSinceOverlap)
	}
	for _, r := range rows {
		if r.UpdatedAt.After(newest) {
			newest = r.UpdatedAt
		}
		if r.CreatedAt.Before(q.MinCreated) || (r.Event == groupEvText && blocked[r.SenderID]) {
			continue
		}
		resp.Messages = append(resp.Messages, groupMessageOf(gid, uid, r))
	}
	if q.Since == nil && len(rows) == q.Limit {
		last := rows[len(rows)-1]
		resp.NextPageToken = cursor.EncodeAt(s.d.CursorKey, groupMsgsPageBinding(uid, gid), cursor.Cursor{CreatedAt: last.CreatedAt, DocID: last.ID}, now)
	}
	if newest.IsZero() {
		newest = now
	}
	since := cursor.Cursor{CreatedAt: newest.Add(-groupSinceOverlap), DocID: sinceFloorID}
	if q.Since != nil && len(rows) == q.Limit {
		// A full page of changes: more are waiting, so the next poll resumes exactly after the last row (updatedAt, id). The overlap
		// floor would send it back up to 2 s, and with a page's worth of changes inside 2 s (an erasure rewrites up to 500 rows with
		// one stamp) every poll would return the same page and never advance (audit M2). The next page that is not full sets the
		// overlap floor again, which still catches a write stamped a little early by another instance.
		last := rows[len(rows)-1]
		since = cursor.Cursor{CreatedAt: last.UpdatedAt, DocID: last.ID}
	}
	resp.SinceToken = cursor.EncodeAt(s.d.CursorKey, groupMsgsSinceBinding(uid, gid), since, now)
	if q.After == nil && q.Since == nil {
		if resp.Group, err = s.groupProto(ctx, uid, gid, g, true); err != nil {
			return nil, err
		}
	}
	logger.SetRequestField(ctx, fieldResults, len(resp.Messages))
	return resp, nil
}

// blockedSet is the set of people the caller blocked (their group messages are left out); none without Social.
func (s *service) blockedSet(ctx context.Context, uid string) (map[string]bool, error) {
	if s.d.Social == nil {
		return nil, nil
	}
	snap, err := s.d.Social.Snapshot(ctx, uid)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, "", err)
	}
	return snap.Blocked, nil
}

// clampPage is a page size: 0 or less is def, above max is max.
func clampPage(n int32, def, max int) int {
	switch {
	case n <= 0:
		return def
	case int(n) > max:
		return max
	}
	return int(n)
}

// groupProto is the wire Group for the caller. withMembers looks up every member's live profile (one batched,
// cache-first call); a member the directory does not list as active reads "Deleted account".
func (s *service) groupProto(ctx context.Context, uid, gid string, g GroupDoc, withMembers bool) (*messagingv1.Group, error) {
	marks, err := s.groupMarks(ctx, uid, GroupRow{ID: gid, GroupDoc: g})
	if err != nil {
		return nil, err
	}
	return s.groupProtoMarked(ctx, uid, gid, g, marks[gid], withMembers)
}

// groupProtoMarked is groupProto with the caller's read mark in hand (a list reads all marks at once).
func (s *service) groupProtoMarked(ctx context.Context, uid, gid string, g GroupDoc, mark GroupMark, withMembers bool) (*messagingv1.Group, error) {
	out := &messagingv1.Group{
		Id: gid, Name: g.Name, MemberCount: memberCount(g.Members), CallerIsAdmin: g.isAdmin(uid),
		LastSnippet: g.Last.Snippet, LastEvent: groupEventOf(g.Last.Event), UnreadCount: g.unreadAfter(uid, mark),
		CreatedAt: timestamppb.New(g.CreatedAt), UpdatedAt: timestamppb.New(g.UpdatedAt),
		Description: g.Description, InfoAdminsOnly: g.InfoAdminsOnly, CallerMuted: g.mutedFor(uid, s.d.Now(), s.organizes(uid)),
		BeaconId: g.BeaconID, AvatarUrl: g.AvatarURL, AvatarThumbUrl: g.AvatarThumbURL,
	}
	if s.organizes(uid) {
		out.Settings = groupSettings(g, uid, s.d.Now())
	}
	if g.Last.SenderID != DeletedUID {
		out.LastSenderId = g.Last.SenderID
	}
	out.Encryption = messagingv1.GroupEncryption_GROUP_ENCRYPTION_NONE
	if g.Enc == groupEncMLS {
		out.Encryption, out.MlsGeneration, out.MlsEpoch = messagingv1.GroupEncryption_GROUP_ENCRYPTION_MLS, wirePair(g.MlsGen), uint64(max(g.MlsEpoch, 0))
		out.PendingRemovalDeviceIds = slices.Clone(g.PendingDevices)
	}
	if !g.Last.At.IsZero() {
		out.LastMessageAt = timestamppb.New(g.Last.At)
	}
	if !withMembers || len(g.Members) == 0 {
		return out, nil
	}
	if s.d.Profiles == nil {
		return nil, errors.New("messaging: group members need the profile directory")
	}
	profiles, err := s.profilesOf(ctx, g.Members)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, gid, err)
	}
	members := make([]*messagingv1.GroupMember, 0, len(g.Members))
	for _, m := range g.Members {
		snap := &commonv1.AuthorSnapshot{UserId: m, DisplayName: DeletedAccountName}
		if p, ok := profiles[m]; ok {
			snap = groupSnapshot(m, p)
		}
		member := &messagingv1.GroupMember{User: snap, Admin: g.isAdmin(m)}
		if g.Enc == groupEncMLS {
			member.DeviceIds = slices.Clone(g.Devices[m])
			member.RejoinDeviceIds = slices.Clone(g.Rejoin[m])
		}
		if at, ok := g.JoinedAt[m]; ok {
			member.JoinedAt = timestamppb.New(at)
		}
		members = append(members, member)
	}
	// Admins first, then join order (Members is already in join order; the sort is stable).
	slices.SortStableFunc(members, func(a, b *messagingv1.GroupMember) int {
		switch {
		case a.GetAdmin() == b.GetAdmin():
			return 0
		case a.GetAdmin():
			return -1
		}
		return 1
	})
	out.Members = members
	return out, nil
}

// groupMessageOf is the wire GroupMessage for the caller. An erased sender or target (DeletedUID) is left out.
func groupMessageOf(gid, uid string, r GroupMsgRow) *messagingv1.GroupMessage {
	m := &messagingv1.GroupMessage{
		Id: r.ID, GroupId: gid, FromSelf: r.SenderID == uid, Text: r.Text, Unsent: r.Unsent, Removed: r.Removed, Event: groupEventOf(r.Event),
		EventText: r.EventText, CreatedAt: timestamppb.New(r.CreatedAt), UpdatedAt: timestamppb.New(r.UpdatedAt),
	}
	if r.SenderID != DeletedUID {
		m.SenderId = r.SenderID
	}
	if !r.EditedAt.IsZero() {
		m.EditedAt = timestamppb.New(r.EditedAt)
	}
	for _, t := range r.Targets {
		if t != DeletedUID {
			m.TargetUserIds = append(m.TargetUserIds, t)
		}
	}
	if r.Unsent {
		m.Text = ""
	}
	if r.MlsGen > 0 {
		m.Encrypted, m.MlsGeneration, m.MlsEpoch, m.ControlMessage = true, wirePair(r.MlsGen), wirePair(r.MlsEpoch), r.Control
		m.CiphertextRemoved = r.CtRemoved
		if !r.Unsent {
			m.Ciphertext, m.ReportCommitment = r.Ciphertext, r.Commitment
		}
	}
	return m
}

// groupEventOf maps a stored kind to the wire enum; an unknown or empty one is UNSPECIFIED.
func groupEventOf(kind string) messagingv1.GroupEventKind {
	switch kind {
	case groupEvText:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_TEXT
	case groupEvCreated:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_CREATED
	case groupEvRenamed:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_RENAMED
	case groupEvAdded:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_MEMBERS_ADDED
	case groupEvRemoved:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_MEMBER_REMOVED
	case groupEvLeft:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_MEMBER_LEFT
	case groupEvAdminGranted:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_ADMIN_GRANTED
	case groupEvAdminRevoked:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_ADMIN_REVOKED
	case groupEvDescription:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_DESCRIPTION_CHANGED
	case groupEvInfoLocked:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_INFO_LOCKED
	case groupEvInfoUnlocked:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_INFO_UNLOCKED
	case groupEvReset:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_ENCRYPTION_RESET
	case groupEvPlan:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_PLAN_CHANGED
	case groupEvPhoto:
		return messagingv1.GroupEventKind_GROUP_EVENT_KIND_PHOTO_CHANGED
	}
	return messagingv1.GroupEventKind_GROUP_EVENT_KIND_UNSPECIFIED
}

// memberCount is len(members) as the wire int32 (a group never passes MaxLargeGroupMembers).
func memberCount(members []string) int32 {
	return int32(min(len(members), MaxLargeGroupMembers)) //nolint:gosec // G115: at most MaxLargeGroupMembers
}
