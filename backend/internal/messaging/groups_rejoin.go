package messaging

// groups_rejoin.go is RejoinGroup: a device that lost an encrypted group's state asks the other members to add it again
// (audit P0-4, PR 1.5).

import (
	"context"
	"slices"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	kindRejoinGroup = "rejoin_group"
	// maxRejoinPerMember bounds one member's rejoin list: more devices than a person registers. A device already listed
	// is a success that writes nothing, so only distinct devices count.
	maxRejoinPerMember = 10
)

// RejoinGroup implements the RPC: both flags on for the caller, a verified email, the key and the group id before any
// read; e2ee_dm for the caller and device_id one of the caller's registered devices (one read); then one transaction: a
// member of an encrypted group, the device moved to the pending removals when the group still lists it (its stale leaf
// goes before anyone sends) and added to the caller's rejoin list. Already listed writes nothing. UpdatedAt does not
// move (the inbox order is about messages); the members' clients learn of it through the sync event. A device that could
// not apply a stored commit names it (bad_commit_generation, bad_commit_epoch), and the log line names its sender.
func (s *service) RejoinGroup(ctx context.Context, uid string, req *messagingv1.RejoinGroupRequest) (*messagingv1.RejoinGroupResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindRejoinGroup, "rejoining a group's encryption", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	if err := s.guardFlag(ctx, uid, keys.FlagName); err != nil {
		return nil, err
	}
	dev := req.GetDeviceId()
	if err := s.groupOwnDevice(ctx, uid, dev); err != nil {
		return nil, err
	}
	now := s.d.Now()
	changed := false
	var bad *commitPair
	g, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		changed = false
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if g.Enc != groupEncMLS {
			return nil, false, errGroupNotEncrypted
		}
		var err error
		if bad, err = badCommitOf(req, *g); err != nil {
			return nil, false, err
		}
		changed = g.markRejoin(uid, dev)
		return nil, changed, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	logger.SetRequestField(ctx, fieldReplay, !changed)
	if changed || bad != nil {
		s.logRejoin(ctx, uid, gid, dev, g, bad)
	}
	if changed {
		s.groupSynced(ctx, uid, gid, g, now)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	return &messagingv1.RejoinGroupResponse{Group: out}, nil
}

// markRejoin lists dev in uid's rejoin list and, when the group still records it, moves it to the pending removals.
// It reports whether anything changed; a full list (maxRejoinPerMember) changes nothing.
func (g *GroupDoc) markRejoin(uid, dev string) bool {
	changed := false
	if slices.Contains(g.Devices[uid], dev) {
		g.Devices[uid] = slices.DeleteFunc(slices.Clone(g.Devices[uid]), func(d string) bool { return d == dev })
		if len(g.Devices[uid]) == 0 {
			delete(g.Devices, uid)
		}
		g.PendingDevices = appendNew(g.PendingDevices, dev)
		changed = true
	}
	if !slices.Contains(g.Rejoin[uid], dev) && len(g.Rejoin[uid]) < maxRejoinPerMember {
		if g.Rejoin == nil {
			g.Rejoin = map[string][]string{}
		}
		g.Rejoin[uid] = append(slices.Clone(g.Rejoin[uid]), dev)
		changed = true
	}
	return changed
}

// clearRejoin drops dev from owner's rejoin list (a commit welcomed it).
func (g *GroupDoc) clearRejoin(owner, dev string) {
	if len(g.Rejoin[owner]) == 0 {
		return
	}
	g.Rejoin[owner] = slices.DeleteFunc(slices.Clone(g.Rejoin[owner]), func(d string) bool { return d == dev })
	if len(g.Rejoin[owner]) == 0 {
		delete(g.Rejoin, owner)
	}
}
