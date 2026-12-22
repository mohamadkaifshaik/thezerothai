package messaging

// groups_repair.go keeps an encrypted group usable after a commit no member can apply (audit R1): ResetGroupEncryption
// starts a new MLS generation, and the structured log lines of group encryption trouble (audit P0.6) say which group,
// pair, user and device a refused commit, a reported bad commit, a rejoin or a reset was about.

import (
	"context"
	"errors"
	"log/slog"
	"math"
	"slices"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// GroupsResetFlagName is the wire name of FEATURE_GROUPS_RESET (checked after "messaging" and "groups"): it gates
// ResetGroupEncryption alone. Everything else here works without it.
const GroupsResetFlagName = "groups_reset"

// GroupsOutboxFlagName is the wire name of FEATURE_GROUPS_OUTBOX: whether the app stores a message to an encrypted group
// before it sends it. No RPC checks it: a queued message arrives as any other SendGroupMessage does.
const GroupsOutboxFlagName = "groups_outbox"

const kindResetGroup = "reset_group_encryption"

// The log lines. Ids are keyed hashes as everywhere in this package's logs; `opsctl messages loghash GROUP_ID`
// and `opsctl community loghash --user UID --device ID` reproduce them.
const (
	logGroupCommitRefused = "messaging_group_commit_refused"
	logGroupBadCommit     = "messaging_group_bad_commit"
	logGroupRejoin        = "messaging_group_rejoin"
	logGroupReset         = "messaging_group_reset"

	reasonStaleEpoch    = "stale_epoch"
	reasonNotAdmin      = "not_admin"
	reasonWelcomeTarget = "welcome_target"
	reasonBadCommit     = "bad_commit"
	reasonStateLost     = "state_lost"
)

// groupLogAttrs is what every line carries: the group, the pair it is about, the caller and the caller's device.
func groupLogAttrs(gid string, gen, epoch int64, uid, device string) []any {
	return []any{
		slog.String(fieldGroupHash, logger.HashConversation(gid)), slog.Int64("generation", gen), slog.Int64("epoch", epoch),
		slog.String("uid_hash", logger.HashUID(uid)), slog.String("device_hash", logger.HashDevice(device)),
	}
}

// groupCommitRefusal is the reason a commit was not stored, "" for an error that is not about the commit itself.
func groupCommitRefusal(err error) string {
	var stale *groupStale
	switch {
	case errors.As(err, &stale):
		return reasonStaleEpoch
	case errors.Is(err, errNotGroupAdmin):
		return reasonNotAdmin
	case errors.Is(err, errGroupWelcomeTarget):
		return reasonWelcomeTarget
	}
	for _, e := range []error{errCommitNotMLS, errCommitWireFormat, errCommitContentType, errCommitEpoch, errCommitGroupID} {
		if errors.Is(err, e) {
			return e.Error()
		}
	}
	return ""
}

// logCommitRefused writes the line of a refused commit. Losing a race (stale_epoch) is normal, so that one is INFO.
func (s *service) logCommitRefused(ctx context.Context, uid, gid string, m *groupMLS, err error) {
	reason := groupCommitRefusal(err)
	if reason == "" || m == nil {
		return
	}
	level := slog.LevelWarn
	if reason == reasonStaleEpoch {
		level = slog.LevelInfo
	}
	logger.SetRequestField(ctx, fieldRefused, reason)
	s.d.Log.Log(ctx, level, logGroupCommitRefused, append(groupLogAttrs(gid, m.Gen, m.Epoch, uid, m.SenderDevice), slog.String("reason", reason))...)
}

// groupCommitErr is groupErr for a request that carried a commit: the refusal is logged with the commit's sender.
func (s *service) groupCommitErr(ctx context.Context, uid, gid string, m *groupMLS, err error) error {
	s.logCommitRefused(ctx, uid, gid, m, err)
	return s.groupErr(ctx, uid, gid, err)
}

// groupCommitOf validates the commit of a request (validateGroupMLS) and logs one refused from its header.
func (s *service) groupCommitOf(ctx context.Context, uid, gid string, c *messagingv1.GroupMlsChange, gen, epoch uint64, init, needWelcome bool, removed []string) (*groupMLS, error) {
	m, err := validateGroupMLS(c, gen, epoch, init, needWelcome, removed)
	if err != nil && m != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, m, err)
	}
	return m, err
}

// ResetGroupEncryption implements the RPC: the flags ("messaging", "groups", then "groups_reset"), a verified email, the
// key, the group id and the change before any read; the membership and admin pre-read; every member's active devices
// (the welcome targets, and who else is brought back); then one transaction: still an admin, still the expected
// generation (one reset per generation: a second admin's is STALE_EPOCH), and the group moves to the next generation. A
// replay answers the group as it is and writes nothing.
func (s *service) ResetGroupEncryption(ctx context.Context, uid string, req *messagingv1.ResetGroupEncryptionRequest) (*messagingv1.ResetGroupEncryptionResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindResetGroup, "resetting a group's encryption", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	for _, name := range []string{GroupsResetFlagName, keys.FlagName} {
		if err := s.guardClassFlag(ctx, uid, perCaller, name); err != nil {
			return nil, err
		}
	}
	expected := req.GetExpectedGeneration()
	if expected < 1 || expected > maxGroupGeneration {
		return nil, apierr.Validation("expected_generation", "expected_generation must be the group's current generation")
	}
	m, err := s.groupCommitOf(ctx, uid, gid, req.GetChange(), expected+1, 0, true, true, nil)
	if err != nil {
		return nil, err
	}
	pre, err := s.memberGroup(ctx, uid, gid, true)
	if err != nil {
		return nil, err
	}
	if pre.Enc != groupEncMLS {
		return nil, s.groupErr(ctx, uid, gid, errGroupNotEncrypted)
	}
	active, err := s.resolveGroupReset(ctx, uid, m, pre.Members)
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, m, err)
	}
	now := s.d.Now()
	g, replay, err := s.d.Groups.UpdateGroupMLS(ctx, gid, newGroupMlsWrite(uid, gid, m, now), func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if !g.isAdmin(uid) {
			return nil, false, errNotGroupAdmin
		}
		if err := applyGroupReset(g, uid, m, active); err != nil {
			return nil, false, err
		}
		lines := []GroupMsgRow{groupLine(uid, gid, req.GetIdempotencyKey(), groupEvReset, 0, nil, "", now)}
		g.touch(lines, now)
		return lines, true, nil
	})
	if err != nil {
		return nil, s.groupCommitErr(ctx, uid, gid, m, err)
	}
	logger.SetRequestField(ctx, fieldReplay, replay)
	if !replay {
		waiting := 0
		for _, devs := range g.Rejoin {
			waiting += len(devs)
		}
		s.d.Log.InfoContext(ctx, logGroupReset, append(groupLogAttrs(gid, g.MlsGen, g.MlsEpoch, uid, m.SenderDevice),
			slog.Int("members", len(g.Members)), slog.Int("devices_welcomed", len(m.Targets)), slog.Int("devices_waiting", waiting))...)
		s.groupSynced(ctx, uid, gid, g, now)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	return &messagingv1.ResetGroupEncryptionResponse{Group: out}, nil
}

// maxGroupGeneration bounds a generation so that the next one still sorts in a commit document id (commitDocID).
const maxGroupGeneration = math.MaxInt32

// resolveGroupReset fills m.Targets as resolveGroupWelcome does, and answers every member's active devices (one directory
// query each): what decides which devices left out of the reset are asked back. At least one target must be another
// member's while there is one.
func (s *service) resolveGroupReset(ctx context.Context, uid string, m *groupMLS, members []string) (map[string][]string, error) {
	active := make(map[string][]string, len(members))
	if err := s.resolveGroupDevices(ctx, uid, m, members, func(owner string, devs []string) bool {
		active[owner] = devs
		return true
	}); err != nil {
		return nil, err
	}
	if len(members) > 1 && !slices.ContainsFunc(m.Targets, func(t welcomeTarget) bool { return t.Owner != uid }) {
		return nil, errGroupWelcomeTarget
	}
	return active, nil
}

// applyGroupReset is the pair rule of a reset, run on the group as read inside the transaction after the admin check:
// encrypted, still at the generation being replaced, every welcome target a member. The new MLS group holds the caller's
// device and the welcomed ones and no one else, so nothing is pending removal; a device the old group listed (or that
// waited to rejoin) and that is still active for its owner is listed for rejoining, and any member's app adds it.
func applyGroupReset(g *GroupDoc, uid string, m *groupMLS, active map[string][]string) error {
	if g.Enc != groupEncMLS {
		return errGroupNotEncrypted
	}
	if m.Gen != g.MlsGen+1 {
		return &groupStale{Gen: g.MlsGen, Epoch: g.MlsEpoch}
	}
	if slices.Equal(m.GroupID, g.MlsGroupID) {
		return errCommitGroupID // the new generation must be a new MLS group
	}
	devices := map[string][]string{uid: {m.SenderDevice}}
	for _, t := range m.Targets {
		if !g.isMember(t.Owner) {
			return errGroupWelcomeTarget
		}
		devices[t.Owner] = appendNew(devices[t.Owner], t.DeviceID)
	}
	rejoin := map[string][]string{}
	for _, owner := range g.Members {
		known, checked := active[owner]
		for _, d := range appendNew(g.Devices[owner], g.Rejoin[owner]...) {
			if slices.Contains(devices[owner], d) || (checked && !slices.Contains(known, d)) || len(rejoin[owner]) >= maxRejoinPerMember {
				continue
			}
			rejoin[owner] = appendNew(rejoin[owner], d)
		}
	}
	g.MlsGen, g.MlsEpoch, g.MlsGroupID = m.Gen, 1, m.GroupID
	g.Devices, g.Rejoin, g.PendingDevices = devices, rejoin, nil
	return nil
}

// logRejoin writes the line of a rejoin request and, when the device names a commit it could not apply, the line of that
// commit with the device that sent it.
func (s *service) logRejoin(ctx context.Context, uid, gid, dev string, g GroupDoc, bad *commitPair) {
	reason := reasonStateLost
	if bad != nil {
		reason = reasonBadCommit
		sender, senderDevice := "", ""
		c, found, err := s.d.Groups.GetGroupCommit(ctx, gid, bad.Gen, bad.Epoch)
		switch {
		case err != nil:
			s.d.Log.WarnContext(ctx, "messaging_group_bad_commit_lookup_failed", fieldGroupHash, logger.HashConversation(gid), "error", redactErr(err, uid, gid).Error())
		case found:
			sender, senderDevice = c.SenderID, c.SenderDevice
		}
		s.d.Log.WarnContext(ctx, logGroupBadCommit, append(groupLogAttrs(gid, bad.Gen, bad.Epoch, uid, dev), slog.Bool("commit_found", found),
			slog.String("sender_uid_hash", logger.HashUID(sender)), slog.String("sender_device_hash", logger.HashDevice(senderDevice)))...)
	}
	s.d.Log.InfoContext(ctx, logGroupRejoin, append(groupLogAttrs(gid, g.MlsGen, g.MlsEpoch, uid, dev), slog.String("reason", reason))...)
}

// commitPair is the pair a stored commit was built on.
type commitPair struct{ Gen, Epoch int64 }

// badCommitOf is the commit a RejoinGroup names, nil for none; a pair the group never reached is VALIDATION.
func badCommitOf(req *messagingv1.RejoinGroupRequest, g GroupDoc) (*commitPair, error) {
	gen, epoch := req.GetBadCommitGeneration(), req.GetBadCommitEpoch()
	if gen == 0 && epoch == 0 {
		return nil, nil
	}
	if gen < 1 || gen > maxGroupGeneration || epoch > math.MaxInt64 ||
		pairAfter(int64(gen), int64(epoch), g.MlsGen, g.MlsEpoch-1) { //nolint:gosec // G115: both checked just before
		return nil, apierr.Validation("bad_commit_epoch", "bad_commit_generation and bad_commit_epoch must name a stored commit of this group")
	}
	return &commitPair{Gen: int64(gen), Epoch: int64(epoch)}, nil //nolint:gosec // G115: both checked just above
}
