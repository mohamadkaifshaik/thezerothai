package messaging

import (
	"context"
	"fmt"
	"slices"
)

// RemoveGroupDevice takes one removed key device of uid out of every encrypted group uid belongs to (audit P0, PR 1.2):
// the id leaves the member's device list and joins the group's pending removals, as a leaver's devices do. From then on
// no member can send until one of them commits the removal (groupSendRule refuses ciphertext while removals are
// pending, and the client commits them before its next send), so a revoked or signed-out device never receives
// another epoch's keys.
//
// Called by keys before it deletes the device (keys.GroupDevices), so a failure leaves the device for the retry. One
// query (groups WHERE members array-contains uid, the automatic index; devices is exempt from indexing) and one
// transaction per group that lists the device; plaintext groups and groups without the device are not written.
// Idempotent: a retry finds the id already gone and writes nothing. Answers how many groups changed.
func (r *FirestoreRepo) RemoveGroupDevice(ctx context.Context, uid, deviceID string) (int, error) {
	if uid == "" || deviceID == "" {
		return 0, nil
	}
	docs, err := r.client.Collection(groupsCollection).Where("members", "array-contains", uid).Documents(ctx).GetAll()
	if err != nil {
		return 0, redactErr(fmt.Errorf("messaging: groups of a removed device: %w", err), uid)
	}
	changed := 0
	for _, d := range docs {
		g, _, err := decodeGroup(d, nil)
		if err != nil {
			return changed, err
		}
		if g.Enc != groupEncMLS || !slices.Contains(g.Devices[uid], deviceID) {
			continue
		}
		wrote := false
		if _, err := r.UpdateGroup(ctx, d.Ref.ID, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
			wrote = false
			if !found || g.Enc != groupEncMLS || !g.isMember(uid) {
				return nil, false, nil
			}
			if !pendGroupDevice(g, uid, deviceID) {
				return nil, false, nil
			}
			// UpdatedAt (the inbox order) stays: a device change is not activity. Every send reads the group first and
			// commits the pending removal before it encrypts.
			wrote = true
			return nil, true, nil
		}); err != nil {
			return changed, redactErr(fmt.Errorf("messaging: remove group device: %w", err), uid, d.Ref.ID)
		}
		if wrote {
			changed++
		}
	}
	return changed, nil
}

// pendGroupDevice moves deviceID from uid's devices to the group's pending removals; false when uid does not list it.
func pendGroupDevice(g *GroupDoc, uid, deviceID string) bool {
	devs := g.Devices[uid]
	i := slices.Index(devs, deviceID)
	if i < 0 {
		return false
	}
	devs = slices.Delete(slices.Clone(devs), i, i+1)
	if len(devs) == 0 {
		delete(g.Devices, uid)
	} else {
		g.Devices[uid] = devs
	}
	g.PendingDevices = appendNew(g.PendingDevices, deviceID)
	return true
}
