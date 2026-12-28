package messaging

// groups_mls.go is the end-to-end encryption of group chats (the proto's "End-to-end encryption" paragraph of the
// "Group chats" section): validation of the MLS fields, the welcome-device rule for groups, the per-member device record
// and the pure pair rules, shared by the service, the Firestore transaction and the unit tests' fake.

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"slices"
	"strconv"
	"time"

	"golang.org/x/sync/errgroup"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Group encryption limits. A Connect request is at most 256 KiB, so a commit and its welcome fit in one request. One commit
// welcomes at most a whole group but its sender (MaxGroupDevices). Both byte limits are what a device's engine can process
// (MAX_WIRE_LEN in crypto/dzmls): a larger commit would be stored and then stop every member.
const (
	MaxGroupCommitBytes    = 64 * 1024
	MaxGroupWelcomeBytes   = 64 * 1024
	MaxGroupWelcomeDevices = MaxGroupDevices - 1
	groupEncMLS            = "mls"
	// groupFirstGen is the generation a group is created at; each ResetGroupEncryption starts the next one.
	groupFirstGen int64 = 1
)

// Collections of encrypted groups: the commit records and welcome bytes under the group, and one welcome pointer per
// device under its owner (users/{uid}/groupWelcomes).
const (
	groupCommitsCollection     = "groupCommits"
	groupWelcomeDataCollection = "groupWelcomeData"
	groupWelcomesCollection    = "groupWelcomes"
)

// Group encryption refusals inside a change function.
var (
	errGroupNotEncrypted  = errors.New("messaging: group is not end-to-end encrypted")
	errGroupEncrypted     = errors.New("messaging: group is end-to-end encrypted")
	errMembershipPending  = errors.New("messaging: a removal commit is pending")
	errGroupDevicesFull   = errors.New("messaging: group has no room for another device")
	errGroupWelcomeTarget = errors.New("messaging: welcome devices are not active devices of the group's members")
)

// groupStale is the STALE_EPOCH of a group at its current pair.
type groupStale struct{ Gen, Epoch int64 }

func (e *groupStale) Error() string { return "messaging: group pair moved on" }

// GroupCommitDoc is groups/{gid}/groupCommits/{commitDocID(gen, epoch)}: the commit built on (Gen, Epoch). Hash binds the
// request so a retry is recognised. ExpireAt is the TTL field (CommitRetention).
type GroupCommitDoc struct {
	Data     []byte `firestore:"data"`
	SenderID string `firestore:"senderId"`
	// SenderDevice is the sender's device that built the commit ("" on a record from before it was stored).
	SenderDevice string    `firestore:"senderDevice,omitempty"`
	Gen          int64     `firestore:"gen"`
	Epoch        int64     `firestore:"epoch"`
	Hash         string    `firestore:"hash"`
	CreatedAt    time.Time `firestore:"createdAt"`
	ExpireAt     time.Time `firestore:"expireAt"`
}

// GroupWelcomeDataDoc is groups/{gid}/groupWelcomeData/{commitDocID(gen, epoch)}: the welcome of one commit, stored once.
type GroupWelcomeDataDoc struct {
	Data      []byte    `firestore:"data"`
	Gen       int64     `firestore:"gen"`
	Epoch     int64     `firestore:"epoch"`
	CreatedAt time.Time `firestore:"createdAt"`
	ExpireAt  time.Time `firestore:"expireAt"`
}

// GroupWelcomeDoc is users/{uid}/groupWelcomes/{groupWelcomeID(device, gid)}: one device's pending welcome to a group
// (the newest replaces an older one), pointing at the welcome data.
type GroupWelcomeDoc struct {
	DeviceID  string    `firestore:"deviceId"`
	GroupID   string    `firestore:"groupId"`
	Gen       int64     `firestore:"gen"`
	Epoch     int64     `firestore:"epoch"`
	CreatedAt time.Time `firestore:"createdAt"`
	ExpireAt  time.Time `firestore:"expireAt"`
}

// GroupWelcomeRow is a pointer with its id and the welcome bytes it points at.
type GroupWelcomeRow struct {
	ID string
	GroupWelcomeDoc
	Data []byte
}

// GroupCommitRow is a stored commit.
type GroupCommitRow = GroupCommitDoc

func groupWelcomeID(deviceID, gid string) string { return digest32("gw1|" + deviceID + "|" + gid) }

// groupMLS is a validated GroupMlsChange (with the pair it is built on).
type groupMLS struct {
	Commit, Welcome []byte
	DeviceIDs       []string
	SenderDevice    string
	Removed         []string
	// Gen and Epoch are the pair the commit is built on; GroupID is the MLS group id in its header.
	Gen, Epoch int64
	GroupID    []byte
	// Targets is filled by the service (resolveGroupWelcome) before the transaction.
	Targets []welcomeTarget
}

// hash binds what a retry must resend identically.
func (m *groupMLS) hash(uid, gid string) string {
	ids := slices.Clone(m.DeviceIDs)
	slices.Sort(ids)
	rm := slices.Clone(m.Removed)
	slices.Sort(rm)
	parts := append([]string{"gcommit1", uid, gid, strconv.FormatInt(m.Epoch, 10), string(m.Commit), string(m.Welcome), m.SenderDevice}, ids...)
	parts = append(parts, "|removed")
	parts = append(parts, rm...)
	sum := sha256.Sum256([]byte(lengthPrefixed(parts...)))
	return hex.EncodeToString(sum[:])
}

// validateGroupMLS checks a GroupMlsChange and its pair (gen >= 1; epoch 0 for an init and >= 1 otherwise). needWelcome:
// the change must add devices (create, add members, reset). A commit refused from its header comes back with the error,
// for the log line; every other refusal answers nil.
func validateGroupMLS(c *messagingv1.GroupMlsChange, gen, epoch uint64, init, needWelcome bool, removed []string) (*groupMLS, error) {
	if c == nil {
		return nil, apierr.Validation("mls", "this group is end-to-end encrypted: send the MLS commit with the change")
	}
	if gen < 1 || gen > maxGroupGeneration+1 {
		return nil, apierr.Validation("mls_generation", "mls_generation is not valid for this request")
	}
	if epoch > math.MaxInt64 || (init && epoch != 0) || (!init && epoch < 1) {
		return nil, apierr.Validation("mls_epoch", "mls_epoch is not valid for this request")
	}
	pair := int64(epoch) //nolint:gosec // G115: checked against math.MaxInt64 just above
	if n := len(c.GetCommit()); n < 1 || n > MaxGroupCommitBytes {
		return nil, apierr.Validation("commit", "commit must be 1-"+strconv.Itoa(MaxGroupCommitBytes)+" bytes")
	}
	w, ids := c.GetWelcome(), c.GetWelcomeDeviceIds()
	switch {
	case len(w) > MaxGroupWelcomeBytes:
		return nil, apierr.Validation("welcome", "welcome must be at most "+strconv.Itoa(MaxGroupWelcomeBytes)+" bytes")
	case (len(w) == 0) != (len(ids) == 0) || len(ids) > MaxGroupWelcomeDevices || (needWelcome && len(ids) == 0):
		return nil, apierr.Validation("welcome_device_ids", "welcome and welcome_device_ids go together: 1-"+strconv.Itoa(MaxGroupWelcomeDevices)+" device ids")
	}
	if !distinctDeviceIDs(ids) {
		return nil, apierr.Validation("welcome_device_ids", "welcome_device_ids must be distinct, valid device ids")
	}
	if !keys.ValidDeviceID(c.GetSenderDeviceId()) {
		return nil, apierr.Validation("sender_device_id", "sender_device_id must be one of your encryption devices")
	}
	if len(removed) > MaxLargeGroupMembers*keys.MaxDevicesPerUser || !distinctDeviceIDs(removed) {
		return nil, apierr.Validation("removed_device_ids", "removed_device_ids must be distinct, valid device ids")
	}
	m := &groupMLS{Commit: c.GetCommit(), Welcome: w, DeviceIDs: ids, SenderDevice: c.GetSenderDeviceId(), Removed: removed, Gen: int64(gen), Epoch: pair} //nolint:gosec // G115: checked against maxGroupGeneration above
	h, err := checkCommitHeader(m.Commit, epoch)
	if err != nil {
		return m, err
	}
	m.GroupID = h.GroupID
	return m, nil
}

func distinctDeviceIDs(ids []string) bool {
	seen := make(map[string]bool, len(ids))
	for _, id := range ids {
		if seen[id] || !keys.ValidDeviceID(id) {
			return false
		}
		seen[id] = true
	}
	return true
}

// resolveGroupWelcome fills m.Targets: each welcome device id must be an ACTIVE device of one of candidates (the
// members after the change), and the sender device a registered device of the caller. At most len(candidates) + 1
// directory queries, stopping once every id is placed. errGroupWelcomeTarget for an id nobody owns.
func (s *service) resolveGroupWelcome(ctx context.Context, uid string, m *groupMLS, candidates []string) error {
	return s.resolveGroupDevices(ctx, uid, m, candidates, nil)
}

// memberLookups is how many members' devices resolveGroupDevices reads at a time.
const memberLookups = 8

// resolveGroupDevices is resolveGroupWelcome; each (when set) sees every candidate's active devices and says whether to
// go on once every id is placed.
func (s *service) resolveGroupDevices(ctx context.Context, uid string, m *groupMLS, candidates []string, each func(owner string, active []string) bool) error {
	if s.d.Devices == nil {
		return errors.New("messaging: group encryption has no device directory configured")
	}
	own, err := s.d.Devices.DeviceIDs(ctx, uid)
	if err != nil {
		return fmt.Errorf("messaging: caller devices: %w", err)
	}
	if !slices.Contains(own, m.SenderDevice) {
		return apierr.Validation("sender_device_id", "sender_device_id must be one of your encryption devices")
	}
	left := slices.Clone(m.DeviceIDs)
	m.Targets = m.Targets[:0]
	more := each != nil
	// Read a few members at a time: one by one, a commit in the largest group waits for 20 lookups in a row.
	devices := make([][]string, len(candidates))
	read := 0
	for i, c := range candidates {
		if len(left) == 0 && !more {
			break
		}
		if i == read {
			g, gctx := errgroup.WithContext(ctx)
			for read = i; read < min(i+memberLookups, len(candidates)); read++ {
				n := read
				g.Go(func() (err error) {
					devices[n], err = s.d.Devices.ActiveDeviceIDs(gctx, candidates[n])
					return err
				})
			}
			if err := g.Wait(); err != nil {
				return fmt.Errorf("messaging: member devices: %w", err)
			}
		}
		active := devices[i]
		if each != nil {
			more = each(c, active)
		}
		left = slices.DeleteFunc(left, func(id string) bool {
			if slices.Contains(active, id) {
				m.Targets = append(m.Targets, welcomeTarget{Owner: c, DeviceID: id})
				return true
			}
			return false
		})
	}
	if len(left) > 0 {
		return errGroupWelcomeTarget
	}
	return nil
}

// commitRemovalsAllowed is who may take which device out of the tree with a CommitGroup (audit P0, PR 1.3). Before it,
// any member could evict any other member's devices with a bare commit. An admin may remove any device (as an admin may
// remove any member). Any other member may remove only:
//   - a device the group queues for removal (PendingDevices: a leaver's, an erased account's, a revoked key device's);
//   - one of their own devices;
//   - a device no member lists (a leaf the server has no owner for, which every client refuses to send to).
//
// Removing a device another member still lists is an admin's call. Membership changes keep their own RPCs and rules.
func commitRemovalsAllowed(g *GroupDoc, uid string, removed []string) bool {
	if len(removed) == 0 || g.isAdmin(uid) {
		return true
	}
	for _, d := range removed {
		if slices.Contains(g.PendingDevices, d) || slices.Contains(g.Devices[uid], d) {
			continue
		}
		for owner, devs := range g.Devices {
			if owner != uid && slices.Contains(devs, d) {
				return false
			}
		}
	}
	return true
}

// applyGroupCommit is the pair rule of every commit to an encrypted group, run on the group as read inside the
// transaction after the change function's own rules: encrypted, built on the current pair, a commit of the group's own
// MLS group (a group from before MlsGroupID was stored is not checked: its id is not known, and taking it from the next
// commit would let one bad commit lock everyone out), every welcome target a member, and (needEach) every member in
// needEach welcomed on at least one device. It records the sender device and the welcomed devices per member, drops the
// removed devices from the record and from the pending removals, and moves the group to epoch + 1. A commit that welcomes
// someone may not leave the group with more than MaxGroupDevices; one that only removes or renews keys always may.
func applyGroupCommit(g *GroupDoc, uid string, m *groupMLS, needEach []string) error {
	if g.Enc != groupEncMLS {
		return errGroupNotEncrypted
	}
	if m.Gen != g.MlsGen || m.Epoch != g.MlsEpoch {
		return &groupStale{Gen: g.MlsGen, Epoch: g.MlsEpoch}
	}
	if len(g.MlsGroupID) > 0 && !bytes.Equal(m.GroupID, g.MlsGroupID) {
		return errCommitGroupID
	}
	welcomed := map[string]bool{}
	for _, t := range m.Targets {
		if !g.isMember(t.Owner) {
			return errGroupWelcomeTarget
		}
		welcomed[t.Owner] = true
	}
	for _, n := range needEach {
		if !welcomed[n] {
			return errGroupWelcomeTarget
		}
	}
	if g.Devices == nil {
		g.Devices = map[string][]string{}
	}
	for owner, devs := range g.Devices {
		g.Devices[owner] = slices.DeleteFunc(slices.Clone(devs), func(d string) bool { return slices.Contains(m.Removed, d) })
		if len(g.Devices[owner]) == 0 {
			delete(g.Devices, owner)
		}
	}
	addDevice := func(owner, d string) {
		if !slices.Contains(g.Devices[owner], d) {
			g.Devices[owner] = append(slices.Clone(g.Devices[owner]), d)
		}
	}
	addDevice(uid, m.SenderDevice)
	for _, t := range m.Targets {
		addDevice(t.Owner, t.DeviceID)
		g.clearRejoin(t.Owner, t.DeviceID)
	}
	g.PendingDevices = slices.DeleteFunc(slices.Clone(g.PendingDevices), func(d string) bool { return slices.Contains(m.Removed, d) })
	if len(m.Targets) > 0 && g.treeDevices() > MaxGroupDevices {
		return errGroupDevicesFull
	}
	g.MlsEpoch++
	return nil
}

// treeDevices is how many devices the group's MLS tree holds as recorded: the members' and those that wait for removal.
func (g *GroupDoc) treeDevices() int {
	all := map[string]bool{}
	for _, devs := range g.Devices {
		for _, d := range devs {
			all[d] = true
		}
	}
	for _, d := range g.PendingDevices {
		all[d] = true
	}
	return len(all)
}

// groupMlsWrite is what a commit stores besides the group: the commit record, the welcome data and pointers.
type groupMlsWrite struct {
	Gen, Epoch int64
	Commit     GroupCommitDoc
	Welcome    []byte
	Targets    []welcomeTarget
	Now        time.Time
}

func newGroupMlsWrite(uid, gid string, m *groupMLS, now time.Time) *groupMlsWrite {
	return &groupMlsWrite{
		Gen: m.Gen, Epoch: m.Epoch, Welcome: m.Welcome, Targets: m.Targets, Now: now,
		Commit: GroupCommitDoc{Data: m.Commit, SenderID: uid, SenderDevice: m.SenderDevice, Gen: m.Gen, Epoch: m.Epoch, Hash: m.hash(uid, gid), CreatedAt: now, ExpireAt: now.Add(CommitRetention)},
	}
}

// groupMlsErr maps the encryption refusals of a group write; ok false leaves err to groupErr's other cases.
func groupMlsErr(err error) (error, bool) {
	var stale *groupStale
	switch {
	case errors.As(err, &stale):
		return staleEpoch(stale.Gen, stale.Epoch, ""), true
	case errors.Is(err, errCommitNotMLS), errors.Is(err, errCommitWireFormat), errors.Is(err, errCommitContentType),
		errors.Is(err, errCommitEpoch), errors.Is(err, errCommitGroupID):
		return apierr.Validation("commit", "commit must be an MLS commit of this group, built on the stated epoch"), true
	case errors.Is(err, errMembershipPending):
		return pendingMembership(), true
	case errors.Is(err, errRequiredPolicy):
		return encryptionRequiredByPolicy(""), true
	case errors.Is(err, errGroupNotEncrypted):
		return apierr.Validation("mls", "this group is not end-to-end encrypted"), true
	case errors.Is(err, errGroupEncrypted):
		return encryptionRequiredText("", "this group is end-to-end encrypted: send ciphertext"), true
	case errors.Is(err, errGroupWelcomeTarget):
		return apierr.Validation("welcome_device_ids", "welcome_device_ids must be active encryption devices of the group's members, at least one of each person added"), true
	}
	return nil, false
}

// pendingMembership is the STALE_EPOCH of a send while a removal commit is pending: metadata["membership"] = "pending".
func pendingMembership() *apierr.Error {
	return apierr.New(staleEpoch(0, 0, "").Code, staleEpoch(0, 0, "").Reason,
		"someone left the group: sync the group and commit their removal first").WithMeta("membership", "pending")
}

// validateGroupCiphertext checks an encrypted SendGroupMessage; nil, nil for a plaintext one.
func validateGroupCiphertext(req *messagingv1.SendGroupMessageRequest) (*encSend, error) {
	if len(req.GetCiphertext()) == 0 && len(req.GetReportCommitment()) == 0 && req.GetMlsGeneration() == 0 && req.GetMlsEpoch() == 0 {
		return nil, refusePlaintextControl(req.GetControlMessage())
	}
	if req.GetText() != "" {
		return nil, apierr.Validation("text", "text must be empty for an encrypted message")
	}
	if n := len(req.GetCiphertext()); n < 1 || n > MaxCiphertextBytes {
		return nil, apierr.Validation("ciphertext", "ciphertext must be 1-"+strconv.Itoa(MaxCiphertextBytes)+" bytes")
	}
	if len(req.GetReportCommitment()) != CommitmentBytes {
		return nil, apierr.Validation("report_commitment", "report_commitment must be exactly "+strconv.Itoa(CommitmentBytes)+" bytes")
	}
	gen := req.GetMlsGeneration()
	if gen < 1 || gen > maxGroupGeneration {
		return nil, apierr.Validation("mls_generation", "mls_generation is not valid for this request")
	}
	e := req.GetMlsEpoch()
	if e < 1 || e > math.MaxInt64 {
		return nil, apierr.Validation("mls_epoch", "mls_epoch is not valid for this request")
	}
	epoch := int64(e) //nolint:gosec // G115: checked against math.MaxInt64 just above
	return &encSend{Ciphertext: req.GetCiphertext(), Commitment: req.GetReportCommitment(), Gen: int64(gen), Epoch: epoch, ControlMessage: req.GetControlMessage()}, nil
}
