package messaging

// groups_service.go is the write side of plaintext group chats (the "Group chats" section of the proto). Every rule is a
// change function (GroupChange, GroupMsgChange) run inside the repo's transaction on a fresh read.

import (
	"context"
	"errors"
	"maps"
	"slices"
	"strconv"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/internal/posts/text"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Request-line kinds and the transactional op of the group RPCs.
const (
	kindCreateGroup   = "create_group"
	kindRenameGroup   = "rename_group"
	kindAddMembers    = "add_group_members"
	kindRemoveMember  = "remove_group_member"
	kindSetAdmin      = "set_group_admin"
	kindSendGroup     = "send_group_message"
	kindEditGroupMsg  = "edit_group_message"
	kindUnsendGroup   = "unsend_group_message"
	kindMarkGroupRead = "mark_group_read"
	opGroupWrite      = "group_write"
	fieldGroupHash    = "group_hash"
	limitGroupMembers = "group_members"
	limitGroupDevices = "group_devices"
	limitGroupAdmins  = "group_admins"
)

// Group refusals inside a change function, mapped by groupErr.
var (
	errNotGroupAdmin  = errors.New("messaging: only group admins can do this")
	errGroupFull      = errors.New("messaging: group is full")
	errLastGroupAdmin = errors.New("messaging: the last admin cannot step down")
)

// groupGuard is the flag gate of every group RPC: "messaging" then "groups", both of the same class, before any read.
func (s *service) groupGuard(ctx context.Context, uid string, class flagClass) error {
	if err := s.guard(ctx, uid, class); err != nil {
		return err
	}
	return s.guardClassFlag(ctx, uid, class, GroupsFlagName)
}

// groupWriteGate is the start of every group write: the flags, the request kind, a verified email, the key format and,
// when gid is not nil, the group id format.
func (s *service) groupWriteGate(ctx context.Context, uid string, class flagClass, kind, action, key string, gid *string) error {
	if err := s.groupGuard(ctx, uid, class); err != nil {
		return err
	}
	logger.SetRequestField(ctx, fieldKind, kind)
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, action); err != nil {
		return err
	}
	if !idempotency.KeyFormatValid(key) {
		return invalidKey()
	}
	if gid != nil {
		if err := validGroupID(*gid); err != nil {
			return err
		}
		logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(*gid))
	}
	if s.d.Groups == nil {
		return errors.New("messaging: group chats are not configured")
	}
	return nil
}

func validGroupID(gid string) error {
	if !ValidID(gid) {
		return apierr.Validation("group_id", "group_id must be 32 lower-case hex characters")
	}
	return nil
}

// groupName is a group name after NormalizeLabel: one line, 1-64 code points.
func groupName(raw string) (string, error) {
	name, err := text.NormalizeLabel(raw)
	if err != nil || len([]rune(name)) > maxGroupNameRunes {
		return "", apierr.Validation("name", "name must be 1-64 characters on one line")
	}
	return name, nil
}

// groupLimit is the most members of a group uid makes or grows.
func (s *service) groupLimit(uid string) int {
	if s.enabledFor(uid, LargeGroupsFlagName) {
		return MaxLargeGroupMembers
	}
	return MaxGroupMembers
}

// profilesOf is GetProfiles for any number of ids.
func (s *service) profilesOf(ctx context.Context, uids []string) (map[string]identity.Profile, error) {
	out := make(map[string]identity.Profile, len(uids))
	for batch := range slices.Chunk(uids, maxProfileBatch) {
		got, err := s.d.Profiles.GetProfiles(ctx, batch)
		if err != nil {
			return nil, err
		}
		maps.Copy(out, got)
	}
	return out, nil
}

// groupMemberIDs validates a member_ids list: valid uids, deduplicated, never the caller, 1 to limit-1 of them.
func groupMemberIDs(uid string, raw []string, limit int) ([]string, error) {
	var out []string
	for _, m := range raw {
		if !ids.ValidUID(m) {
			return nil, apierr.Validation("member_ids", "member_ids holds an invalid user id")
		}
		if m != uid && !slices.Contains(out, m) {
			out = append(out, m)
		}
	}
	if len(out) == 0 || len(out) > limit-1 {
		return nil, apierr.Validation("member_ids", "member_ids must name 1-"+strconv.Itoa(limit-1)+" other people")
	}
	return out, nil
}

// checkAddable is the "who can be added" rule, before the transaction: the adder could message each person today
// (CanMessage), and each person lets people add them and has group chats on. The first refusal is CANNOT_MESSAGE.
func (s *service) checkAddable(ctx context.Context, uid string, members []string) error {
	var profiles map[string]identity.Profile
	if s.d.Profiles != nil {
		// One batched read each fills the caches CanMessage asks person by person: the profiles, then, for the people who
		// take messages only from accounts they follow, whether they follow the caller. A failure of the second shows in
		// CanMessage; without the profiles nobody is added (a person may have turned adding off).
		var err error
		if profiles, err = s.profilesOf(ctx, members); err != nil {
			return permissionFailure("profiles", err, append([]string{uid}, members...)...)
		}
		var following []string
		for _, m := range members {
			if p, ok := profiles[m]; ok && s.recipientFollowingOnly(m, p) {
				following = append(following, m)
			}
		}
		if len(following) > 1 && s.d.Suggestions.Follows != nil {
			_, _ = s.d.Suggestions.Follows.FollowersAmong(ctx, uid, following)
		}
	}
	for _, m := range members {
		switch err := s.CanMessage(ctx, uid, m); {
		case errors.Is(err, ErrCannotMessage), errors.Is(err, ErrSelf):
			return s.refuse(ctx, "group_add")
		case err != nil:
			return err
		}
		if profiles[m].GroupAddsOff {
			return s.refuse(ctx, "group_add_off")
		}
		if !s.enabledFor(m, GroupsFlagName) {
			return s.refuse(ctx, "group_add_flag")
		}
	}
	return nil
}

// groupLine is a system line by actor.
func groupLine(actor, gid, key, kind string, i int, targets []string, eventText string, now time.Time) GroupMsgRow {
	return GroupMsgRow{ID: groupEventID(actor, gid, key, kind, i), GroupMsgDoc: GroupMsgDoc{
		SenderID: actor, Event: kind, Targets: targets, EventText: eventText, CreatedAt: now, UpdatedAt: now,
	}}
}

// touch sets the group's preview to the last of lines and its updatedAt to now.
func (g *GroupDoc) touch(lines []GroupMsgRow, now time.Time) {
	if len(lines) > 0 {
		last := lines[len(lines)-1]
		g.Last = lastOf(last.ID, last.GroupMsgDoc)
	}
	g.UpdatedAt = now
}

// CreateGroup implements the RPC: both flags on for the caller, a verified email, the key, the name and member_ids
// before any read; then the add rule for every member; then one transaction that creates the group (or finds the one
// this key created: a replay answers it as stored).
func (s *service) CreateGroup(ctx context.Context, uid string, req *messagingv1.CreateGroupRequest) (*messagingv1.CreateGroupResponse, error) {
	if err := s.groupWriteGate(ctx, uid, perCaller, kindCreateGroup, "creating groups", req.GetIdempotencyKey(), nil); err != nil {
		return nil, err
	}
	name, err := groupName(req.GetName())
	if err != nil {
		return nil, err
	}
	members, err := groupMemberIDs(uid, req.GetMemberIds(), s.groupLimit(uid))
	if err != nil {
		return nil, err
	}
	if err := s.checkGroupPlan(ctx, uid, req.GetBeaconId()); err != nil {
		return nil, err
	}
	key := req.GetIdempotencyKey()
	gid := GroupID(uid, key)
	var mls *groupMLS
	if init := req.GetMlsInit(); init != nil {
		if err := s.guardFlag(ctx, uid, keys.FlagName); err != nil {
			return nil, err
		}
		if mls, err = s.groupCommitOf(ctx, uid, gid, init, uint64(groupFirstGen), 0, true, true, nil); err != nil {
			return nil, err
		}
	}
	if err := s.checkAddable(ctx, uid, members); err != nil {
		return nil, err
	}
	if mls == nil && s.groupEncryptionRequired(uid, members) {
		return nil, s.groupErr(ctx, uid, gid, errRequiredPolicy)
	}
	logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
	now := s.d.Now()
	var w *groupMlsWrite
	if mls != nil {
		for _, m := range members {
			if !s.enabledFor(m, keys.FlagName) {
				return nil, s.refuse(ctx, "group_add_e2ee")
			}
		}
		if err := s.resolveGroupWelcome(ctx, uid, mls, append([]string{uid}, members...)); err != nil {
			return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
		}
		w = newGroupMlsWrite(uid, gid, mls, now)
	}
	g, _, err := s.d.Groups.UpdateGroupMLS(ctx, gid, w, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if found {
			if !g.isMember(uid) {
				return nil, false, ErrNotFound
			}
			return nil, false, nil
		}
		all := append([]string{uid}, members...)
		*g = GroupDoc{Name: name, Members: all, Admins: []string{uid}, JoinedAt: map[string]time.Time{}, Unread: map[string]int64{},
			CreatedBy: uid, CreatedAt: now, BeaconID: req.GetBeaconId()}
		for _, m := range all {
			g.JoinedAt[m] = now
			g.Unread[m] = 0
		}
		if mls != nil {
			g.Enc, g.MlsGen, g.MlsEpoch = groupEncMLS, groupFirstGen, 0
			g.MlsGroupID = mls.GroupID
			if err := applyGroupCommit(g, uid, mls, members); err != nil {
				return nil, false, err
			}
		}
		lines := []GroupMsgRow{groupLine(uid, gid, key, groupEvCreated, 0, nil, name, now)}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	return &messagingv1.CreateGroupResponse{Group: out}, nil
}

// RenameGroup implements the RPC: any member (admins only while InfoAdminsOnly); the same name writes nothing.
func (s *service) RenameGroup(ctx context.Context, uid string, req *messagingv1.RenameGroupRequest) (*messagingv1.RenameGroupResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindRenameGroup, "renaming groups", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	name, err := groupName(req.GetName())
	if err != nil {
		return nil, err
	}
	now := s.d.Now()
	g, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !g.canEditInfo(uid) {
			return nil, false, errNotGroupAdmin
		}
		if g.Name == name {
			return nil, false, nil
		}
		g.Name = name
		lines := []GroupMsgRow{groupLine(uid, gid, req.GetIdempotencyKey(), groupEvRenamed, 0, nil, name, now)}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	s.groupSynced(ctx, uid, gid, g, now)
	return &messagingv1.RenameGroupResponse{Group: out}, nil
}

// AddGroupMembers implements the RPC: admins only; people already in the group are skipped; the group never passes
// groupLimit.
func (s *service) AddGroupMembers(ctx context.Context, uid string, req *messagingv1.AddGroupMembersRequest) (*messagingv1.AddGroupMembersResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindAddMembers, "adding people to groups", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	members, err := groupMemberIDs(uid, req.GetMemberIds(), s.groupLimit(uid))
	if err != nil {
		return nil, err
	}
	// Membership and the admin role are checked first (one read), so a non-member learns nothing from the add rule.
	pre, err := s.memberGroup(ctx, uid, gid, true)
	if err != nil {
		return nil, err
	}
	mls, err := s.groupChangeMLS(ctx, uid, gid, pre, req.GetMls(), req.GetMlsGeneration(), req.GetMlsEpoch(), true)
	if err != nil {
		return nil, err
	}
	if err := s.checkAddable(ctx, uid, members); err != nil {
		return nil, err
	}
	if mls == nil && s.groupEncryptionRequired(uid, append(slices.Clone(pre.Members), members...)) {
		return nil, s.groupErr(ctx, uid, gid, errRequiredPolicy)
	}
	now := s.d.Now()
	var w *groupMlsWrite
	if mls != nil {
		for _, m := range members {
			if !s.enabledFor(m, keys.FlagName) {
				return nil, s.refuse(ctx, "group_add_e2ee")
			}
		}
		if err := s.resolveGroupWelcome(ctx, uid, mls, append(slices.Clone(pre.Members), members...)); err != nil {
			return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
		}
		w = newGroupMlsWrite(uid, gid, mls, now)
	}
	g, _, err := s.d.Groups.UpdateGroupMLS(ctx, gid, w, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !g.isAdmin(uid) {
			return nil, false, errNotGroupAdmin
		}
		var added []string
		for _, m := range members {
			if !g.isMember(m) {
				added = append(added, m)
			}
		}
		if len(added) == 0 {
			return nil, false, nil
		}
		if len(g.Members)+len(added) > s.groupLimit(uid) {
			return nil, false, errGroupFull
		}
		if g.JoinedAt == nil {
			g.JoinedAt = map[string]time.Time{}
		}
		if g.Unread == nil {
			g.Unread = map[string]int64{}
		}
		g.Members = append(slices.Clone(g.Members), added...)
		for _, m := range added {
			g.JoinedAt[m] = now
			g.Unread[m] = 0
		}
		if err := groupCommitOrPlain(g, uid, mls, added); err != nil {
			return nil, false, err
		}
		lines := []GroupMsgRow{groupLine(uid, gid, req.GetIdempotencyKey(), groupEvAdded, 0, added, "", now)}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	s.groupSynced(ctx, uid, gid, g, now)
	return &messagingv1.AddGroupMembersResponse{Group: out}, nil
}

// RemoveGroupMember implements the RPC: an admin removes a member, anyone removes themselves (leaves). A person not in
// the group is a success that writes nothing. A group left empty is deleted with its messages.
func (s *service) RemoveGroupMember(ctx context.Context, uid string, req *messagingv1.RemoveGroupMemberRequest) (*messagingv1.RemoveGroupMemberResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, notGloballyOff, kindRemoveMember, "changing groups", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	target := req.GetUserId()
	if !ids.ValidUID(target) {
		return nil, apierr.Validation("user_id", "user_id is not a valid user id")
	}
	leaving := target == uid
	pre, err := s.memberGroup(ctx, uid, gid, false)
	if err != nil {
		return nil, err
	}
	var mls *groupMLS
	switch {
	case leaving && req.GetMls() != nil:
		return nil, apierr.Validation("mls", "leaving takes no commit: the others remove your devices")
	case !leaving:
		if mls, err = s.groupChangeMLS(ctx, uid, gid, pre, req.GetMls(), req.GetMlsGeneration(), req.GetMlsEpoch(), false); err != nil {
			return nil, err
		}
	}
	now := s.d.Now()
	var w *groupMlsWrite
	if mls != nil {
		others := slices.DeleteFunc(slices.Clone(pre.Members), func(m string) bool { return m == target })
		if err := s.resolveGroupWelcome(ctx, uid, mls, others); err != nil {
			return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
		}
		w = newGroupMlsWrite(uid, gid, mls, now)
	}
	g, _, err := s.d.Groups.UpdateGroupMLS(ctx, gid, w, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !leaving && !g.isAdmin(uid) {
			return nil, false, errNotGroupAdmin
		}
		if !g.isMember(target) {
			return nil, false, nil
		}
		gone := g.Devices[target]
		delete(g.Devices, target)
		delete(g.Rejoin, target)
		promoted := g.removeMember(target)
		if g.Enc == groupEncMLS {
			if leaving {
				g.PendingDevices = appendNew(g.PendingDevices, gone...)
			} else if err := groupCommitOrPlain(g, uid, mls, nil); err != nil {
				return nil, false, err
			}
		}
		key := req.GetIdempotencyKey()
		var lines []GroupMsgRow
		if leaving {
			lines = append(lines, groupLine(uid, gid, key, groupEvLeft, 0, nil, "", now))
		} else {
			lines = append(lines, groupLine(uid, gid, key, groupEvRemoved, 0, []string{target}, "", now))
		}
		if promoted != "" {
			lines = append(lines, groupLine(uid, gid, key, groupEvAdminGranted, 1, []string{promoted}, "", now))
		}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
	}
	s.forgetGroupMark(ctx, target, gid)
	if len(g.Members) == 0 {
		s.deleteEmptyGroup(ctx, gid)
	}
	s.groupSynced(ctx, uid, gid, g, now)
	if leaving {
		return &messagingv1.RemoveGroupMemberResponse{}, nil
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	return &messagingv1.RemoveGroupMemberResponse{Group: out}, nil
}

// SetGroupAdmin implements the RPC: admins only; the last admin cannot step down.
func (s *service) SetGroupAdmin(ctx context.Context, uid string, req *messagingv1.SetGroupAdminRequest) (*messagingv1.SetGroupAdminResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, notGloballyOff, kindSetAdmin, "changing groups", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	target, admin := req.GetUserId(), req.GetAdmin()
	if !ids.ValidUID(target) {
		return nil, apierr.Validation("user_id", "user_id is not a valid user id")
	}
	now := s.d.Now()
	g, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !g.isAdmin(uid) {
			return nil, false, errNotGroupAdmin
		}
		if !g.isMember(target) || g.isAdmin(target) == admin {
			return nil, false, nil
		}
		kind := groupEvAdminGranted
		if admin {
			g.Admins = append(slices.Clone(g.Admins), target)
		} else {
			if len(g.Admins) == 1 {
				return nil, false, errLastGroupAdmin
			}
			g.Admins = slices.DeleteFunc(slices.Clone(g.Admins), func(a string) bool { return a == target })
			kind = groupEvAdminRevoked
		}
		lines := []GroupMsgRow{groupLine(uid, gid, req.GetIdempotencyKey(), kind, 0, []string{target}, "", now)}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	s.groupSynced(ctx, uid, gid, g, now)
	return &messagingv1.SetGroupAdminResponse{Group: out}, nil
}

// SendGroupMessage implements the RPC: both flags on for the caller, a verified email, the key, the group id and the
// text before any read; then one transaction: a member only; the stored message for a replay; else the message, the
// group's preview and every other member's unread count. Each other member gets the generic message push.
func (s *service) SendGroupMessage(ctx context.Context, uid string, req *messagingv1.SendGroupMessageRequest) (*messagingv1.SendGroupMessageResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindSendGroup, "sending messages", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	enc, err := validateGroupCiphertext(req)
	if err != nil {
		return nil, err
	}
	var norm string
	if enc == nil {
		if norm, err = text.Normalize(req.GetText()); err != nil {
			return nil, err
		}
	}
	msgID := GroupMessageID(uid, gid, req.GetIdempotencyKey())
	now := s.d.Now()
	created := false
	g, m, err := s.d.Groups.UpdateGroupMessage(ctx, gid, msgID, func(g *GroupDoc, gFound bool, m *GroupMsgDoc, mFound bool) (bool, bool, error) {
		created = false
		if !gFound || !g.isMember(uid) {
			return false, false, ErrNotFound
		}
		if mFound {
			return false, false, nil
		}
		if err := groupSendRule(*g, enc); err != nil {
			return false, false, err
		}
		if enc == nil && s.groupEncryptionRequired(uid, g.Members) {
			return false, false, errRequiredPolicy
		}
		*m = GroupMsgDoc{SenderID: uid, Text: norm, Event: groupEvText, CreatedAt: now, UpdatedAt: now}
		if enc != nil {
			m.Ciphertext, m.Commitment, m.MlsGen, m.MlsEpoch, m.Control = enc.Ciphertext, enc.Commitment, enc.Gen, enc.Epoch, enc.ControlMessage
			m.CtExpireAt = now.Add(CiphertextRetention)
			if enc.ControlMessage {
				created = true
				return true, false, nil
			}
		}
		g.Last = lastOf(msgID, *m)
		g.UpdatedAt = now
		g.unarchive(uid, now)
		if g.Unread == nil {
			g.Unread = map[string]int64{}
		}
		for _, member := range g.Members {
			if member != uid {
				g.Unread[member]++
			}
		}
		created = true
		return true, true, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	logger.SetRequestField(ctx, fieldReplay, !created)
	if created && !m.Control {
		s.groupPush(ctx, uid, gid, g, now)
	}
	return &messagingv1.SendGroupMessageResponse{Message: groupMessageOf(gid, uid, GroupMsgRow{ID: msgID, GroupMsgDoc: m})}, nil
}

// EditGroupMessage implements the RPC: a text message the caller sent, within EditWindow; the same text writes nothing.
func (s *service) EditGroupMessage(ctx context.Context, uid string, req *messagingv1.EditGroupMessageRequest) (*messagingv1.EditGroupMessageResponse, error) {
	gid, msgID := req.GetGroupId(), req.GetMessageId()
	if err := s.groupWriteGate(ctx, uid, notGloballyOff, kindEditGroupMsg, "editing messages", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	if !ValidID(msgID) {
		return nil, apierr.Validation("message_id", "message_id must be 32 lower-case hex characters")
	}
	norm, err := text.Normalize(req.GetText())
	if err != nil {
		return nil, err
	}
	now := s.d.Now()
	_, m, err := s.d.Groups.UpdateGroupMessage(ctx, gid, msgID, func(g *GroupDoc, gFound bool, m *GroupMsgDoc, mFound bool) (bool, bool, error) {
		if err := ownGroupText(*g, gFound, *m, mFound, uid); err != nil {
			return false, false, err
		}
		if g.Enc == groupEncMLS {
			return false, false, errGroupEncrypted
		}
		if s.groupEncryptionRequired(uid, g.Members) {
			return false, false, errRequiredPolicy
		}
		if m.Unsent || now.Sub(m.CreatedAt) > EditWindow {
			return false, false, errEditWindow
		}
		if m.Text == norm {
			return false, false, nil
		}
		m.Text, m.EditedAt, m.UpdatedAt = norm, now, now
		groupChanged := g.Last.MsgID == msgID
		if groupChanged {
			g.Last = lastOf(msgID, *m)
		}
		return true, groupChanged, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	return &messagingv1.EditGroupMessageResponse{Message: groupMessageOf(gid, uid, GroupMsgRow{ID: msgID, GroupMsgDoc: m})}, nil
}

// UnsendGroupMessage implements the RPC: a text message the caller sent loses its text for everyone; again is a success
// that writes nothing.
func (s *service) UnsendGroupMessage(ctx context.Context, uid string, req *messagingv1.UnsendGroupMessageRequest) (*messagingv1.UnsendGroupMessageResponse, error) {
	gid, msgID := req.GetGroupId(), req.GetMessageId()
	if err := s.groupWriteGate(ctx, uid, notGloballyOff, kindUnsendGroup, "deleting messages", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	if !ValidID(msgID) {
		return nil, apierr.Validation("message_id", "message_id must be 32 lower-case hex characters")
	}
	now := s.d.Now()
	_, m, err := s.d.Groups.UpdateGroupMessage(ctx, gid, msgID, func(g *GroupDoc, gFound bool, m *GroupMsgDoc, mFound bool) (bool, bool, error) {
		if err := ownGroupText(*g, gFound, *m, mFound, uid); err != nil {
			return false, false, err
		}
		if m.Unsent {
			return false, false, nil
		}
		m.Text, m.Unsent, m.UpdatedAt, m.Ciphertext, m.Commitment = "", true, now, nil, nil
		groupChanged := g.Last.MsgID == msgID
		if groupChanged {
			g.Last = lastOf(msgID, *m)
		}
		return true, groupChanged, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	return &messagingv1.UnsendGroupMessageResponse{Message: groupMessageOf(gid, uid, GroupMsgRow{ID: msgID, GroupMsgDoc: m})}, nil
}

// ownGroupText is the one NOT_FOUND of the edit and unsend: no group, not a member, no message, a system line or a
// message someone else sent.
func ownGroupText(g GroupDoc, gFound bool, m GroupMsgDoc, mFound bool, uid string) error {
	if !gFound || !g.isMember(uid) || !mFound || m.Event != groupEvText || m.SenderID != uid {
		return ErrNotFound
	}
	return nil
}

// MarkGroupRead implements the RPC: clears the caller's unread count (nothing written when it is already 0).
func (s *service) MarkGroupRead(ctx context.Context, uid string, req *messagingv1.MarkGroupReadRequest) (*messagingv1.MarkGroupReadResponse, error) {
	if err := s.groupGuard(ctx, uid, notGloballyOff); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindMarkGroupRead)
	gid := req.GetGroupId()
	if err := validGroupID(gid); err != nil {
		return nil, err
	}
	if s.d.Groups == nil {
		return nil, errors.New("messaging: group chats are not configured")
	}
	logger.SetRequestField(ctx, fieldGroupHash, logger.HashConversation(gid))
	if s.d.GroupReadPositions {
		if err := s.markGroupRead(ctx, uid, gid); err != nil {
			return nil, s.groupErr(ctx, uid, gid, err)
		}
		return &messagingv1.MarkGroupReadResponse{}, nil
	}
	_, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if g.Unread[uid] == 0 {
			return nil, false, nil
		}
		g.Unread[uid] = 0
		return nil, true, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	return &messagingv1.MarkGroupReadResponse{}, nil
}

// groupErr maps a group error to the wire: PERMISSION_DENIED for a non-admin, LIMIT_REACHED for a full group (of people or
// of devices) or the last admin, LIMIT_REACHED "edit_window", then the shared tail (NOT_FOUND, busy, ...), the group id hashed out of the text.
func (s *service) groupErr(ctx context.Context, uid, gid string, err error) error {
	if errors.Is(err, errRequiredPolicy) {
		logger.SetRequestField(ctx, fieldOutcome, outcomeEncryptionRequired)
		logger.SetRequestField(ctx, fieldPolicy, policyRequired)
	}
	if mapped, ok := groupMlsErr(err); ok {
		return mapped
	}
	switch {
	case errors.Is(err, errNotGroupAdmin):
		return apierr.New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "only group admins can do this").
			WithMeta("reason", "not_group_admin")
	case errors.Is(err, errGroupFull):
		logger.SetRequestField(ctx, "limit_name", limitGroupMembers)
		return limitReached(limitGroupMembers)
	case errors.Is(err, errGroupDevicesFull):
		logger.SetRequestField(ctx, "limit_name", limitGroupDevices)
		return limitReached(limitGroupDevices)
	case errors.Is(err, errLastGroupAdmin):
		logger.SetRequestField(ctx, "limit_name", limitGroupAdmins)
		return limitReached(limitGroupAdmins)
	case errors.Is(err, ErrGroupPhotoNotReady):
		logger.SetRequestField(ctx, fieldOutcome, "rejected:media_not_ready")
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY, "the photo is not ready; upload it again")
	case errors.Is(err, errEditWindow):
		logger.SetRequestField(ctx, "limit_name", limitEditWindow)
		return limitReached(limitEditWindow)
	}
	return s.failure(ctx, opGroupWrite, uid, gid, err)
}

// deleteEmptyGroup deletes a group its last member left, with its messages: best effort, a page at a time, bounded
// (groupDeletePages); what is left is deleted by the next attempt or stays unreachable (no member can find it).
func (s *service) deleteEmptyGroup(ctx context.Context, gid string) {
	for range groupDeletePages {
		n, err := s.d.Groups.DeleteGroupTreePage(ctx, gid)
		if err != nil {
			s.d.Log.WarnContext(ctx, "messaging_group_delete_failed", fieldGroupHash, logger.HashConversation(gid), "error", redactErr(err, gid).Error())
			return
		}
		if n == 0 {
			return
		}
	}
}

// groupDeletePages bounds the synchronous delete of an empty group (500 documents a page).
const groupDeletePages = 10

// groupPush sends the generic message push to every other member who has not muted the group (best effort), as one
// event: a 32-member group was 31 serial Pub/Sub publishes on the send path, now one emit (audit P1). A member whose mute
// has an end gets the silent nudge instead, so their open app still shows the message.
func (s *service) groupPush(ctx context.Context, uid, gid string, g GroupDoc, at time.Time) {
	if s.d.Events == nil {
		return
	}
	var recipients, silent []string
	for _, m := range g.Members {
		switch {
		case m == uid || slices.Contains(g.Muted, m):
		case g.mutedFor(m, at, s.organizes(m)):
			silent = append(silent, m)
		default:
			recipients = append(recipients, m)
		}
	}
	if len(silent) > 0 {
		s.d.Events.ConversationSynced(ctx, SyncEvent{ActorUID: uid, RecipientUIDs: silent, ConversationID: gid, At: at, Group: true})
	}
	if len(recipients) == 0 {
		return
	}
	s.d.Events.MessageSent(ctx, MessageEvent{ActorUID: uid, RecipientUIDs: recipients, ConversationID: gid, At: at, Group: true})
}

// groupSynced sends the silent sync nudge of a changed group to every member (best effort).
func (s *service) groupSynced(ctx context.Context, uid, gid string, g GroupDoc, at time.Time) {
	if s.d.Events == nil {
		return
	}
	recipients := append([]string{uid}, slices.DeleteFunc(slices.Clone(g.Members), func(m string) bool { return m == uid })...)
	s.d.Events.ConversationSynced(ctx, SyncEvent{ActorUID: uid, RecipientUIDs: recipients, ConversationID: gid, At: at, Group: true})
}

// groupChangeMLS validates the MLS part of a membership change against the group as pre-read: required for an
// encrypted group (needWelcome for an add), refused for a plaintext one.
func (s *service) groupChangeMLS(ctx context.Context, uid, gid string, pre GroupDoc, c *messagingv1.GroupMlsChange, gen, epoch uint64, needWelcome bool) (*groupMLS, error) {
	if pre.Enc != groupEncMLS {
		if c != nil || gen != 0 || epoch != 0 {
			return nil, apierr.Validation("mls", "this group is not end-to-end encrypted")
		}
		return nil, nil
	}
	return s.groupCommitOf(ctx, uid, gid, c, gen, epoch, false, needWelcome, nil)
}

// groupCommitOrPlain applies the commit of a membership change: an encrypted group needs one (the pre-read said
// plaintext but the group is encrypted now cannot happen: encryption is set at creation only), a plaintext group none.
func groupCommitOrPlain(g *GroupDoc, uid string, mls *groupMLS, needEach []string) error {
	switch {
	case g.Enc == groupEncMLS && mls == nil:
		return errGroupEncrypted
	case g.Enc != groupEncMLS && mls != nil:
		return errGroupNotEncrypted
	case mls != nil:
		return applyGroupCommit(g, uid, mls, needEach)
	}
	return nil
}

// groupEncryptionRequired reports whether FEATURE_E2EE_REQUIRED refuses a plaintext group write by uid among members:
// effective for the caller or any member, the group form of encryptionRequired (a user in the required cohort never
// receives a readable message, so a plaintext group with one of them in it takes no new text). Flags in memory: no read.
// Callers apply it after the membership and add-rule refusals, so only someone allowed to add or message a user can
// learn that user's cohort, and the answer names nobody.
func (s *service) groupEncryptionRequired(uid string, members []string) bool {
	if s.encryptionRequired(uid, uid) {
		return true
	}
	for _, m := range members {
		if m != uid && s.encryptionRequired(m, m) {
			return true
		}
	}
	return false
}

// groupSendRule is the encryption rule of a send: ciphertext into an encrypted group at its pair with no pending
// removal, text into a plaintext one.
func groupSendRule(g GroupDoc, enc *encSend) error {
	switch {
	case g.Enc == groupEncMLS && enc == nil:
		return errGroupEncrypted
	case g.Enc != groupEncMLS && enc != nil:
		return errGroupNotEncrypted
	case enc == nil:
		return nil
	case len(g.PendingDevices) > 0:
		return errMembershipPending
	case enc.Gen != g.MlsGen || enc.Epoch != g.MlsEpoch:
		return &groupStale{Gen: g.MlsGen, Epoch: g.MlsEpoch}
	}
	return nil
}

// appendNew appends the values not already in list.
func appendNew(list []string, vals ...string) []string {
	out := slices.Clone(list)
	for _, v := range vals {
		if !slices.Contains(out, v) {
			out = append(out, v)
		}
	}
	return out
}
