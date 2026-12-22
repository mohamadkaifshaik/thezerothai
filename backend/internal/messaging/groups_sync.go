package messaging

// groups_sync.go is the encryption sync of groups: CommitGroup, ListGroupCommits, ListGroupWelcomes, AckGroupWelcomes.

import (
	"context"
	"errors"
	"slices"

	"google.golang.org/protobuf/types/known/timestamppb"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	kindCommitGroup       = "commit_group"
	kindListGroupCommits  = "list_group_commits"  //nolint:gosec // G101: an RPC kind label, not a credential
	kindListGroupWelcomes = "list_group_welcomes" //nolint:gosec // G101: an RPC kind label, not a credential
	kindAckGroupWelcomes  = "ack_group_welcomes"  //nolint:gosec // G101: an RPC kind label, not a credential
	groupCommitsPage      = 50
	groupWelcomesPage     = 50
)

// CommitGroup implements the RPC: both flags on for the caller, a verified email, the key, the group id and the change
// before any read; the membership pre-read and the welcome devices; then one transaction (UpdateGroupMLS): a member, the
// removal authority (commitRemovalsAllowed), the pair rule (applyGroupCommit), the pending removals it clears. A replay answers the current pair and writes nothing.
func (s *service) CommitGroup(ctx context.Context, uid string, req *messagingv1.CommitGroupRequest) (*messagingv1.CommitGroupResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindCommitGroup, "changing a group's encryption", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	mls, err := s.groupCommitOf(ctx, uid, gid, req.GetChange(), req.GetMlsGeneration(), req.GetMlsEpoch(), false, false, req.GetRemovedDeviceIds())
	if err != nil {
		return nil, err
	}
	pre, err := s.memberGroup(ctx, uid, gid, false)
	if err != nil {
		return nil, err
	}
	if pre.Enc != groupEncMLS {
		return nil, s.groupErr(ctx, uid, gid, errGroupNotEncrypted)
	}
	if err := s.resolveGroupWelcome(ctx, uid, mls, pre.Members); err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
	}
	now := s.d.Now()
	g, replay, err := s.d.Groups.UpdateGroupMLS(ctx, gid, newGroupMlsWrite(uid, gid, mls, now), func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !commitRemovalsAllowed(g, uid, mls.Removed) {
			return nil, false, errNotGroupAdmin
		}
		if err := applyGroupCommit(g, uid, mls, nil); err != nil {
			return nil, false, err
		}
		g.UpdatedAt = now
		return nil, true, nil
	})
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, mls, err)
	}
	logger.SetRequestField(ctx, fieldReplay, replay)
	if !replay {
		s.groupSynced(ctx, uid, gid, g, now)
	}
	return &messagingv1.CommitGroupResponse{MlsGeneration: wirePair(g.MlsGen), MlsEpoch: wirePair(g.MlsEpoch)}, nil
}

// ListGroupCommits implements the RPC: members only, commits built on a pair after the given one, oldest first (by
// generation, then epoch, so the commits of a reset follow the last ones of the generation before it).
func (s *service) ListGroupCommits(ctx context.Context, uid string, req *messagingv1.ListGroupCommitsRequest) (*messagingv1.ListGroupCommitsResponse, error) {
	if err := s.groupReadGate(ctx, uid, kindListGroupCommits); err != nil {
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
	if req.GetAfterGeneration() > wirePair(max(g.MlsGen, groupFirstGen)) || req.GetAfterEpoch() > uint64(1<<62) {
		return nil, apierr.Validation("after_epoch", "after_generation and after_epoch are not a pair of this group")
	}
	var after *commitPair // nil: before the group existed, so from the creation commit (built on epoch 0)
	if req.GetAfterGeneration() > 0 {
		after = &commitPair{Gen: int64(req.GetAfterGeneration()), Epoch: int64(req.GetAfterEpoch())} //nolint:gosec // G115: both bounded above
	}
	rows, err := s.d.Groups.ListGroupCommits(ctx, gid, after, groupCommitsPage+1)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, gid, err)
	}
	resp := &messagingv1.ListGroupCommitsResponse{HasMore: len(rows) > groupCommitsPage}
	if resp.HasMore {
		rows = rows[:groupCommitsPage]
	}
	for _, c := range rows {
		out := &messagingv1.GroupCommit{MlsGeneration: wirePair(c.Gen), MlsEpoch: uint64(max(c.Epoch, 0)), Commit: c.Data, CreatedAt: timestamppb.New(c.CreatedAt)}
		if c.SenderID != DeletedUID {
			out.SenderId, out.SenderDeviceId = c.SenderID, c.SenderDevice
		}
		resp.Commits = append(resp.Commits, out)
	}
	logger.SetRequestField(ctx, fieldResults, len(resp.GetCommits()))
	return resp, nil
}

// groupOwnDevice is the device_id rule of the group welcome calls: the format, then ownDevice (a registered device of
// the caller).
func (s *service) groupOwnDevice(ctx context.Context, uid, deviceID string) error {
	if !keys.ValidDeviceID(deviceID) {
		return deviceIDInvalid()
	}
	if s.d.Devices == nil {
		return errors.New("messaging: group welcomes have no device directory configured")
	}
	return s.ownDevice(ctx, opGroupRead, uid, deviceID)
}

// ListGroupWelcomes implements the RPC: one of the caller's devices, its pending group welcomes oldest first.
func (s *service) ListGroupWelcomes(ctx context.Context, uid string, req *messagingv1.ListGroupWelcomesRequest) (*messagingv1.ListGroupWelcomesResponse, error) {
	if err := s.groupReadGate(ctx, uid, kindListGroupWelcomes); err != nil {
		return nil, err
	}
	if err := s.groupOwnDevice(ctx, uid, req.GetDeviceId()); err != nil {
		return nil, err
	}
	rows, err := s.d.Groups.ListGroupWelcomes(ctx, uid, req.GetDeviceId(), groupWelcomesPage)
	if err != nil {
		return nil, s.failure(ctx, opGroupRead, uid, "", err)
	}
	slices.SortStableFunc(rows, func(a, b GroupWelcomeRow) int { return a.CreatedAt.Compare(b.CreatedAt) })
	resp := &messagingv1.ListGroupWelcomesResponse{}
	for _, w := range rows {
		resp.Welcomes = append(resp.Welcomes, &messagingv1.GroupWelcome{
			Id: w.ID, GroupId: w.GroupID, MlsGeneration: wirePair(w.Gen), MlsEpoch: uint64(max(w.Epoch, 0)), Welcome: w.Data, CreatedAt: timestamppb.New(w.CreatedAt),
		})
	}
	logger.SetRequestField(ctx, fieldResults, len(resp.GetWelcomes()))
	return resp, nil
}

// AckGroupWelcomes implements the RPC: deletes the listed pointers of one of the caller's devices.
func (s *service) AckGroupWelcomes(ctx context.Context, uid string, req *messagingv1.AckGroupWelcomesRequest) (*messagingv1.AckGroupWelcomesResponse, error) {
	if err := s.groupGuard(ctx, uid, notGloballyOff); err != nil {
		return nil, err
	}
	logger.SetRequestField(ctx, fieldKind, kindAckGroupWelcomes)
	if !idempotency.KeyFormatValid(req.GetIdempotencyKey()) {
		return nil, invalidKey()
	}
	ids := req.GetIds()
	if len(ids) < 1 || len(ids) > groupWelcomesPage {
		return nil, apierr.Validation("ids", "send 1-50 welcome ids")
	}
	for _, id := range ids {
		if !ValidID(id) {
			return nil, apierr.Validation("ids", "welcome ids are 32 lower-case hex characters")
		}
	}
	if s.d.Groups == nil {
		return nil, errors.New("messaging: group chats are not configured")
	}
	if err := s.groupOwnDevice(ctx, uid, req.GetDeviceId()); err != nil {
		return nil, err
	}
	if err := s.d.Groups.AckGroupWelcomes(ctx, uid, req.GetDeviceId(), ids); err != nil {
		return nil, s.failure(ctx, opGroupWrite, uid, "", err)
	}
	return &messagingv1.AckGroupWelcomesResponse{}, nil
}

// GroupPermission is the key directory's second door (keys.GroupPermission through the composition root): co-members
// of an encrypted group may look up each other's devices and claim each other's key packages to add a new device to the
// group, without the one-to-one send rules (a group member you could not start a chat with is still in the group).
type GroupPermission interface {
	SharesEncryptedGroup(ctx context.Context, callerUID, targetUID, groupID string) (bool, error)
}

var _ GroupPermission = (*service)(nil)

// SharesEncryptedGroup reports whether callerUID and targetUID are both current members of the MLS group groupID. One
// uncached group read; writes nothing. An invalid id or uid, an equal pair, no group, a plaintext group, or either user
// not a member => false, nil. A failed read is an error (uids and group id hashed), never false.
func (s *service) SharesEncryptedGroup(ctx context.Context, callerUID, targetUID, groupID string) (bool, error) {
	if callerUID == targetUID || !ids.ValidUID(callerUID) || !ids.ValidUID(targetUID) || validGroupID(groupID) != nil {
		return false, nil
	}
	if s.d.Groups == nil {
		return false, nil
	}
	g, ok, err := s.d.Groups.GetGroup(ctx, groupID)
	if err != nil {
		return false, readFailure("shares encrypted group", "group", err, callerUID, targetUID, groupID)
	}
	return ok && g.Enc == groupEncMLS && g.isMember(callerUID) && g.isMember(targetUID), nil
}
