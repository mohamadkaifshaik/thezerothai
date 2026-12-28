package keys

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"time"
)

// fakeRepo mirrors the Firestore repository's rules in memory: the cap of 5 devices, key mismatch, the 24 h last-seen
// refresh, the pool cap with excess dropped (oldest stay), dedupe by package bytes, unknown device, remove of a missing
// device succeeding, and the claim rules (one-time package consumed, last resort reused, exclusion, inactivity); and the
// removed marks: a marked id is refused by Register (before the cap; a live document under a mark is stamped removedAt
// as it is refused) and Upload (before NOT_FOUND), and a device whose
// document carries removedAt (removing) is skipped by every read but still holds its slot under the cap (at the cap,
// Register names the removing ids in a StuckRemovalsError).
type fakeRepo struct {
	mu         sync.Mutex
	devices    map[string][]Device // per uid, oldest first
	pool       map[string][][]byte // uid|deviceID -> packages in insertion order
	lastResort map[string][]byte
	// marks is uid|deviceID -> the removed mark; removing is uid|deviceID -> the device document carries removedAt.
	marks    map[string]RemovalMark
	removing map[string]bool
	// removedAt is uid|deviceID -> the removing document's removedAt; absent reads as long ago.
	removedAt map[string]time.Time
	// cuts is uid|deviceID -> the mark's session-cut state (cutAt, cutDone); cutDoneErr fails MarkCutDone only.
	cuts       map[string]MarkState
	cutDoneErr error
	// revokeDoneErr fails MarkRevokeDone only.
	revokeDoneErr error
	err           error
	// markErr fails MarkRemoved only; removeErr fails Remove only.
	markErr   error
	removeErr error
	// beforeRemove and afterRemove, when set, run inside Remove and RemoveRemoving (under the lock), before the work and
	// after a successful delete.
	beforeRemove, afterRemove func()
	calls                     int
	// listCalls and activeCalls count the device reads of GetDevices (List and ActiveDevices) separately from calls.
	listCalls, activeCalls int
	// ops is every repository call in order (by method name).
	ops []string
	// took is what each claim call took, per device: the same call again gets it back.
	took map[claimKey]map[string][]byte
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{devices: map[string][]Device{}, pool: map[string][][]byte{}, lastResort: map[string][]byte{},
		marks: map[string]RemovalMark{}, removing: map[string]bool{}, removedAt: map[string]time.Time{}, cuts: map[string]MarkState{}}
}

// MarkRemovedCut mirrors FirestoreRepo.MarkRemovedCut (recorded as op "MarkRemoved"): without a recent sign-in only a
// retry (a mark, and no device document or one already carrying removedAt) goes on, else ErrReauthRequired with nothing
// written; the mark is created once (a second call keeps the first time), a present device document gets removedAt, and a
// non-zero cut is recorded only on a mark without one. It returns the mark's cut state.
func (f *fakeRepo) MarkRemovedCut(_ context.Context, uid, deviceID string, now time.Time, recent bool, cut time.Time) (MarkState, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ops = append(f.ops, "MarkRemoved")
	if f.markErr != nil {
		return MarkState{}, f.markErr
	}
	k := devKey(uid, deviceID)
	_, marked := f.marks[k]
	retry := marked && (f.find(uid, deviceID) < 0 || !f.live(uid, deviceID))
	if !recent && !retry {
		return MarkState{}, ErrReauthRequired
	}
	if !marked {
		f.marks[k] = RemovalMark{DeviceID: deviceID, RemovedAt: now, ExpireAt: now.Add(RemovalMarkTTL)}
	}
	st := f.cuts[k]
	if st.CutAt.IsZero() && !cut.IsZero() {
		st = MarkState{CutAt: cut}
		f.cuts[k] = st
	}
	if f.find(uid, deviceID) >= 0 && f.live(uid, deviceID) {
		f.removing[k] = true
		f.removedAt[k] = now
	}
	return st, nil
}

// MarkCutDone mirrors FirestoreRepo.MarkCutDone: the mark's cutDone becomes true; a missing mark is an error.
func (f *fakeRepo) MarkCutDone(_ context.Context, uid, deviceID string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ops = append(f.ops, "MarkCutDone")
	if f.cutDoneErr != nil {
		return f.cutDoneErr
	}
	k := devKey(uid, deviceID)
	if _, ok := f.marks[k]; !ok {
		return errors.New("keys: no mark")
	}
	st := f.cuts[k]
	st.CutDone = true
	f.cuts[k] = st
	return nil
}

// MarkRevokeDone mirrors FirestoreRepo.MarkRevokeDone: the mark's revokeDone becomes true; a missing mark is an error.
func (f *fakeRepo) MarkRevokeDone(_ context.Context, uid, deviceID string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ops = append(f.ops, "MarkRevokeDone")
	if f.revokeDoneErr != nil {
		return f.revokeDoneErr
	}
	k := devKey(uid, deviceID)
	if _, ok := f.marks[k]; !ok {
		return errors.New("keys: no mark")
	}
	st := f.cuts[k]
	st.RevokeDone = true
	f.cuts[k] = st
	return nil
}

// live reports whether the device document does not carry removedAt.
func (f *fakeRepo) live(uid, id string) bool { return !f.removing[devKey(uid, id)] }

func devKey(uid, id string) string { return uid + "|" + id }

func (f *fakeRepo) view(uid string, d Device) Device {
	k := devKey(uid, d.ID)
	d.PoolCount = len(f.pool[k])
	d.HasLastResort = len(f.lastResort[k]) > 0
	return d
}

func (f *fakeRepo) find(uid, id string) int {
	for i, d := range f.devices[uid] {
		if d.ID == id {
			return i
		}
	}
	return -1
}

func (f *fakeRepo) Register(_ context.Context, uid string, d Device, now time.Time) (Device, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	f.ops = append(f.ops, "Register")
	if f.err != nil {
		return Device{}, f.err
	}
	if i := f.find(uid, d.ID); i >= 0 {
		if !f.live(uid, d.ID) {
			return Device{}, ErrDeviceRemoved
		}
		if _, marked := f.marks[devKey(uid, d.ID)]; marked {
			f.removing[devKey(uid, d.ID)] = true // a live document under a mark: stamped, then refused
			f.removedAt[devKey(uid, d.ID)] = now
			return Device{}, ErrDeviceStamped
		}
		cur := f.devices[uid][i]
		if !bytes.Equal(cur.SignatureKey, d.SignatureKey) {
			return Device{}, ErrKeyMismatch
		}
		if now.Sub(cur.LastSeenAt) > seenRefreshInterval {
			cur.LastSeenAt = now
			f.devices[uid][i] = cur
		}
		return f.view(uid, cur), nil
	}
	if _, marked := f.marks[devKey(uid, d.ID)]; marked {
		return Device{}, ErrDeviceRemoved // before the count: a marked id never learns about the cap
	}
	if len(f.devices[uid]) >= MaxDevicesPerUser { // a removing device still holds its slot
		var stuck []string
		for _, have := range f.devices[uid] {
			if !f.live(uid, have.ID) && now.Sub(f.removedAt[devKey(uid, have.ID)]) >= StuckRemovalMinAge {
				stuck = append(stuck, have.ID) // a fresher one may be a REMOTE removal still in flight
			}
		}
		if len(stuck) > 0 {
			return Device{}, &StuckRemovalsError{DeviceIDs: stuck}
		}
		return Device{}, ErrDeviceLimit
	}
	d.CreatedAt, d.LastSeenAt = now, now
	if !d.HeldUntil.IsZero() {
		held := false
		for _, have := range f.devices[uid] {
			held = held || f.live(uid, have.ID)
		}
		if !held {
			d.HeldUntil = time.Time{} // a user's first device is never held
		}
	}
	f.devices[uid] = append(f.devices[uid], d)
	return f.view(uid, d), nil
}

func (f *fakeRepo) List(_ context.Context, uid string) ([]Device, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	f.listCalls++
	if f.err != nil {
		return nil, f.err
	}
	out := make([]Device, 0, len(f.devices[uid]))
	for _, d := range f.devices[uid] {
		if f.live(uid, d.ID) {
			out = append(out, f.view(uid, d))
		}
	}
	return out, nil
}

func (f *fakeRepo) PackageIDs(_ context.Context, uid, deviceID string) (PackageIDs, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	if f.err != nil {
		return PackageIDs{}, f.err
	}
	if f.find(uid, deviceID) < 0 || !f.live(uid, deviceID) {
		return PackageIDs{}, ErrNotFound
	}
	k := devKey(uid, deviceID)
	var out PackageIDs
	for _, p := range f.pool[k] {
		out.OneTime = append(out.OneTime, packageID(p))
	}
	if lr := f.lastResort[k]; len(lr) > 0 {
		out.LastResort = packageID(lr)
	}
	return out, nil
}

func (f *fakeRepo) Remove(_ context.Context, uid, deviceID string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ops = append(f.ops, "Remove")
	return f.removeLocked(uid, deviceID, false)
}

// RemoveRemoving mirrors FirestoreRepo.RemoveRemoving: a live device document is left alone (nil, nothing deleted).
func (f *fakeRepo) RemoveRemoving(_ context.Context, uid, deviceID string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.ops = append(f.ops, "RemoveRemoving")
	return f.removeLocked(uid, deviceID, true)
}

func (f *fakeRepo) removeLocked(uid, deviceID string, onlyRemoving bool) error {
	f.calls++
	if f.err != nil {
		return f.err
	}
	if f.removeErr != nil {
		return f.removeErr
	}
	if f.beforeRemove != nil {
		f.beforeRemove()
	}
	i := f.find(uid, deviceID)
	if i < 0 {
		return nil
	}
	if onlyRemoving && f.live(uid, deviceID) {
		return nil
	}
	f.devices[uid] = append(f.devices[uid][:i:i], f.devices[uid][i+1:]...)
	delete(f.pool, devKey(uid, deviceID))
	delete(f.lastResort, devKey(uid, deviceID))
	delete(f.removing, devKey(uid, deviceID))
	delete(f.removedAt, devKey(uid, deviceID))
	if f.afterRemove != nil {
		f.afterRemove()
	}
	return nil
}

func (f *fakeRepo) Upload(_ context.Context, uid, deviceID string, packages [][]byte, lastResort []byte, now time.Time) (int, bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	f.ops = append(f.ops, "Upload")
	if f.err != nil {
		return 0, false, f.err
	}
	i := f.find(uid, deviceID)
	k := devKey(uid, deviceID)
	if i >= 0 && !f.live(uid, deviceID) {
		return 0, false, ErrDeviceRemoved
	}
	if i < 0 {
		if _, marked := f.marks[k]; marked {
			return 0, false, ErrDeviceRemoved
		}
		return 0, false, ErrNotFound
	}
	for _, p := range packages {
		if len(f.pool[k]) >= MaxPoolSize {
			break
		}
		dup := false
		for _, have := range f.pool[k] {
			if bytes.Equal(have, p) {
				dup = true
				break
			}
		}
		if !dup {
			f.pool[k] = append(f.pool[k], append([]byte(nil), p...))
		}
	}
	if len(lastResort) > 0 { // the repository's presence rule: empty bytes are none
		f.lastResort[k] = append([]byte(nil), lastResort...)
	}
	if cur := f.devices[uid][i]; now.Sub(cur.LastSeenAt) > seenRefreshInterval {
		cur.LastSeenAt = now
		f.devices[uid][i] = cur
	}
	return len(f.pool[k]), len(f.lastResort[k]) > 0, nil
}

func (f *fakeRepo) ActiveDevices(_ context.Context, uid string, now time.Time) ([]Device, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	f.activeCalls++
	if f.err != nil {
		return nil, f.err
	}
	out := make([]Device, 0, len(f.devices[uid]))
	for _, d := range f.devices[uid] {
		if d.Usable(now) && f.live(uid, d.ID) {
			out = append(out, f.view(uid, d))
		}
	}
	return out, nil
}

// Claim mirrors FirestoreRepo.Claim: a non-empty exclude must name one of the target's devices (inactive ones included),
// else ErrExcludeNotFound with nothing consumed; per remaining active device one pool package is consumed (which one is
// unspecified, as in the repository; here the oldest), else the last-resort package is returned (kept), else
// HasKeyPackage is false. LastSeenAt is untouched.
func (f *fakeRepo) Claim(ctx context.Context, targetUID, excludeDeviceID string, now time.Time) ([]Claimed, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	if f.err != nil {
		return nil, f.err
	}
	if excludeDeviceID != "" && (f.find(targetUID, excludeDeviceID) < 0 || !f.live(targetUID, excludeDeviceID)) {
		return nil, ErrExcludeNotFound
	}
	out := []Claimed{}
	for _, d := range f.devices[targetUID] {
		if d.ID == excludeDeviceID || !d.Usable(now) || !f.live(targetUID, d.ID) {
			continue
		}
		k := devKey(targetUID, d.ID)
		c := Claimed{DeviceID: d.ID, SignatureKey: cloneBytes(d.SignatureKey)}
		call, _ := ctx.Value(claimKeyCtx{}).(claimKey)
		if took := f.took[call][k]; call.key != "" && took != nil {
			c.KeyPackage, c.HasKeyPackage, c.Replayed = cloneBytes(took), true, true // claim_replay.go
		} else if pool := f.pool[k]; len(pool) > 0 {
			c.KeyPackage, c.HasKeyPackage = cloneBytes(pool[0]), true
			f.pool[k] = pool[1:]
			if call.key != "" {
				if f.took == nil {
					f.took = map[claimKey]map[string][]byte{}
				}
				if f.took[call] == nil {
					f.took[call] = map[string][]byte{}
				}
				f.took[call][k] = pool[0]
			}
		} else if lr := f.lastResort[k]; len(lr) > 0 {
			c.KeyPackage, c.HasKeyPackage, c.LastResort = cloneBytes(lr), true, true
		}
		out = append(out, c)
	}
	return out, nil
}

// fakePermission is a Permission: refuse maps a target to the (cause-specific) error the messaging rules would give;
// every one wraps ErrCannotMessage. calls counts the checks.
type fakePermission struct {
	mu     sync.Mutex
	refuse map[string]error
	calls  []string
	err    error
	// shares maps a target to "shares an encrypted conversation with the caller"; sharesErr fails every such check;
	// sharesCalls records the targets asked about.
	shares      map[string]bool
	sharesErr   error
	sharesCalls []string
	// groups maps "groupID/target" to "both are members of that encrypted group".
	groups map[string]bool
}

func (p *fakePermission) SharesEncryptedGroup(_ context.Context, _, targetUID, groupID string) (bool, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.groups[groupID+"/"+targetUID], nil
}

func (p *fakePermission) CanMessage(_ context.Context, _, targetUID string) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.calls = append(p.calls, targetUID)
	if p.err != nil {
		return p.err
	}
	return p.refuse[targetUID]
}

func (p *fakePermission) SharesEncryptedConversation(_ context.Context, _, targetUID string) (bool, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.sharesCalls = append(p.sharesCalls, targetUID)
	if p.sharesErr != nil {
		return false, p.sharesErr
	}
	return p.shares[targetUID], nil
}

// fakeConvID is the injected ConversationID: readable, order-dependent, so a test can tell the argument order.
func fakeConvID(callerUID, targetUID string) string { return "c-" + callerUID + "-" + targetUID }

// fakeFlags is a FlagChecker: on lists the uids the flag is on for; off is the kill switch.
type fakeFlags struct {
	on  map[string]bool
	off bool
	// hold is DeviceHoldFlag, and PruneFlagName, per uid (off unless set; off globally with off).
	hold map[string]bool
	// signed is SignedWritesFlag per uid (off unless set; off globally with off).
	signed map[string]bool
}

func (f fakeFlags) Enabled(uid, name string) bool {
	switch name {
	case FlagName:
		return !f.off && f.on[uid]
	case DeviceHoldFlag, PruneFlagName:
		return !f.off && f.hold[uid]
	case SignedWritesFlag:
		return !f.off && f.signed[uid]
	}
	return false
}
func (f fakeFlags) GloballyOff(name string) bool {
	return (name == FlagName || name == DeviceHoldFlag) && f.off
}

// fakeClock is a settable clock.
type fakeClock struct{ t time.Time }

func (c *fakeClock) now() time.Time { return c.t }

// Approve mirrors FirestoreRepo.Approve.
func (f *fakeRepo) Approve(_ context.Context, uid, deviceID, approverDeviceID string, now time.Time, verify func(approverKey, approvedKey []byte) bool) (Device, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls++
	f.ops = append(f.ops, "Approve")
	if f.err != nil {
		return Device{}, f.err
	}
	i := f.find(uid, deviceID)
	if i < 0 || !f.live(uid, deviceID) {
		return Device{}, ErrNotFound
	}
	cur := f.devices[uid][i]
	if !cur.Held(now) {
		return f.view(uid, cur), nil
	}
	j := f.find(uid, approverDeviceID)
	if approverDeviceID == deviceID || j < 0 || !f.live(uid, approverDeviceID) || !f.devices[uid][j].Usable(now) {
		return Device{}, ErrApproverInvalid
	}
	if !verify(f.devices[uid][j].SignatureKey, cur.SignatureKey) {
		return Device{}, ErrBadApproval
	}
	cur.HeldUntil = time.Time{}
	f.devices[uid][i] = cur
	return f.view(uid, cur), nil
}
