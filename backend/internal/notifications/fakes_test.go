package notifications

import (
	"context"
	"errors"
	"sort"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

var errBoom = errors.New("boom")

// fakeRepo is an in-memory Repo.
type fakeRepo struct {
	mu        sync.Mutex
	rows      map[string]map[string]Notification // uid -> id -> row
	devices   map[string][]Device                // uid -> devices (insertion order)
	createErr error
	listErr   error
	devErr    error
	creates   int
	addActors int
	foldWrite int      // AddActor calls that changed the row
	removed   []string // "uid/deviceID/onlyIfToken"
	lastList  ListQuery
	// pending is the push-pending marker per "uid/id" (PushRetryStore); pendingReads counts PushPending calls.
	pending      map[string]bool
	pendingReads int
	pendingErr   error
}

func (f *fakeRepo) PushPending(_ context.Context, uid, id string) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.pendingReads++
	if f.pendingErr != nil {
		return false, f.pendingErr
	}
	return f.pending[uid+"/"+id], nil
}

func (f *fakeRepo) SetPushPending(ctx context.Context, uid, id string, pending bool) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if err := ctx.Err(); err != nil { // as Firestore: nothing is written for a request that is over
		return err
	}
	if f.pendingErr != nil {
		return f.pendingErr
	}
	if f.pending == nil {
		f.pending = map[string]bool{}
	}
	if pending {
		f.pending[uid+"/"+id] = true
	} else {
		delete(f.pending, uid+"/"+id)
	}
	return nil
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{rows: map[string]map[string]Notification{}, devices: map[string][]Device{}}
}

func (f *fakeRepo) Create(_ context.Context, uid string, n Notification) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.creates++
	if f.createErr != nil {
		return false, f.createErr
	}
	if f.rows[uid] == nil {
		f.rows[uid] = map[string]Notification{}
	}
	if _, ok := f.rows[uid][n.ID]; ok {
		return false, nil
	}
	f.rows[uid][n.ID] = n
	return true, nil
}

func (f *fakeRepo) AddActor(_ context.Context, uid, id string, a Actor, at time.Time) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.addActors++
	n, ok := f.rows[uid][id]
	if !ok {
		return nil
	}
	ids, changed := foldActor(n.ActorIDs, a.UserID)
	if !changed {
		return nil
	}
	f.foldWrite++
	n.ActorIDs, n.ActorCount = ids, max(n.ActorCount, len(n.ActorIDs))+1
	n.Actor, n.CreatedAt = a, at
	f.rows[uid][id] = n
	return nil
}

// List mirrors the Firestore query: (createdAt, id) descending, strictly after Before, strictly before After.
func (f *fakeRepo) List(_ context.Context, uid string, q ListQuery) ([]Notification, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.lastList = q
	if f.listErr != nil {
		return nil, f.listErr
	}
	var all []Notification
	for _, n := range f.rows[uid] {
		all = append(all, n)
	}
	sort.Slice(all, func(i, j int) bool {
		if !all[i].CreatedAt.Equal(all[j].CreatedAt) {
			return all[i].CreatedAt.After(all[j].CreatedAt)
		}
		return all[i].ID > all[j].ID
	})
	var out []Notification
	for _, n := range all {
		if q.Before != nil && !sortsBefore(n, *q.Before) {
			continue
		}
		if q.After != nil && !sortsAfter(n, *q.After) {
			continue
		}
		out = append(out, n)
		if len(out) == q.Limit {
			break
		}
	}
	return out, nil
}

// sortsBefore: n is strictly older than c in (createdAt, id) order.
func sortsBefore(n Notification, c cursor.Cursor) bool {
	return n.CreatedAt.Before(c.CreatedAt) || (n.CreatedAt.Equal(c.CreatedAt) && n.ID < c.DocID)
}

// sortsAfter: n is strictly newer than c.
func sortsAfter(n Notification, c cursor.Cursor) bool {
	return n.CreatedAt.After(c.CreatedAt) || (n.CreatedAt.Equal(c.CreatedAt) && n.ID > c.DocID)
}

func (f *fakeRepo) Devices(_ context.Context, uid string, limit int) ([]Device, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.devErr != nil {
		return nil, f.devErr
	}
	d := f.devices[uid]
	if len(d) > limit {
		d = d[:limit]
	}
	return append([]Device(nil), d...), nil
}

func (f *fakeRepo) RegisterDevice(_ context.Context, uid string, d Device, _ time.Time) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.devices[uid] = append(f.devices[uid], d)
	return nil
}

func (f *fakeRepo) RemoveDevice(_ context.Context, uid, deviceID, onlyIfToken string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.removed = append(f.removed, uid+"/"+deviceID+"/"+onlyIfToken)
	kept := f.devices[uid][:0:0]
	for _, d := range f.devices[uid] {
		if d.ID != deviceID {
			kept = append(kept, d)
		}
	}
	f.devices[uid] = kept
	return nil
}

// fakeDirectory serves profiles; uids not in the map are "gone, suspended or deleting".
type fakeDirectory struct {
	// mu guards the recorded calls: an InlineEmitter delivers chunks on concurrent goroutines.
	mu        sync.Mutex
	profiles  map[string]identity.Profile
	err       error
	forgotten []string
	// forgottenUnread is what ForgetUnread was called with.
	forgottenUnread []string
	seenAt          time.Time
	// lookups records every GetProfiles call's uids, in call order.
	lookups [][]string
	// anyActive answers every uid outside profiles as an ACTIVE stub (newOpenDirectory), for tests whose subject is
	// not account status; inactive then lists the uids that are not ACTIVE.
	anyActive bool
	inactive  map[string]bool
}

// newOpenDirectory is a directory where every uid is ACTIVE except inactive (gone, suspended or deleting).
func newOpenDirectory(inactive ...string) *fakeDirectory {
	d := newDirectory()
	d.anyActive = true
	d.inactive = map[string]bool{}
	for _, u := range inactive {
		d.inactive[u] = true
	}
	return d
}

func newDirectory(uids ...string) *fakeDirectory {
	d := &fakeDirectory{profiles: map[string]identity.Profile{}}
	for _, u := range uids {
		d.profiles[u] = identity.Profile{UserID: u, Handle: "h_" + u, DisplayName: "N " + u, AvatarURL: "https://x/" + u, Status: identity.AccountStatusActive}
	}
	return d
}

func (d *fakeDirectory) GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.lookups = append(d.lookups, append([]string(nil), uids...))
	if d.err != nil {
		return nil, d.err
	}
	// Like the real directory, a lookup on a cancelled context fails.
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	out := map[string]identity.Profile{}
	for _, u := range uids {
		p, ok := d.profiles[u]
		if !ok && d.anyActive && !d.inactive[u] {
			p, ok = identity.Profile{UserID: u, Handle: "h_" + u, Status: identity.AccountStatusActive}, true
		}
		if ok {
			if u == uids[0] && !d.seenAt.IsZero() {
				p.NotificationsSeenAt = d.seenAt
			}
			out[u] = p
		}
	}
	return out, nil
}

func (d *fakeDirectory) LookupProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, []string, error) {
	p, err := d.GetProfiles(ctx, uids)
	return p, nil, err
}

func (d *fakeDirectory) ResolveHandles(context.Context, []string) (map[string]string, error) {
	return nil, nil
}

func (d *fakeDirectory) Forget(uids ...string) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.forgotten = append(d.forgotten, uids...)
}

// ForgetUnread records the uids it was called with.
func (d *fakeDirectory) ForgetUnread(uids ...string) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.forgottenUnread = append(d.forgottenUnread, uids...)
}

// fakeSocial serves per-recipient graph snapshots.
type fakeSocial struct {
	snaps map[string]graph.Snapshot
	err   error
	// failFor makes Snapshot fail for that one uid only.
	failFor string
}

func (s *fakeSocial) Snapshot(_ context.Context, uid string) (graph.Snapshot, error) {
	if s.err != nil || (s.failFor != "" && s.failFor == uid) {
		return graph.Snapshot{}, errBoom
	}
	return s.snaps[uid], nil
}

// fakeSender records pushes; tokens in dead answer ErrTokenUnregistered, tokens in fail answer errBoom.
type fakeSender struct {
	mu   sync.Mutex
	sent []sentPush
	dead map[string]bool
	fail map[string]bool
	// coded maps a token to the FCM code its non-pruning failure carries.
	coded map[string]string
	// onSend runs before every send (ordering assertions).
	onSend func()
}

type sentPush struct {
	Token string
	Push  Push
}

func (s *fakeSender) Send(_ context.Context, token string, p Push) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.onSend != nil {
		s.onSend()
	}
	switch {
	case s.coded[token] != "":
		return &PushError{Code: s.coded[token]}
	case s.dead[token]:
		return ErrTokenUnregistered
	case s.fail[token]:
		return errBoom
	}
	s.sent = append(s.sent, sentPush{token, p})
	return nil
}

type fakeFlags map[string]bool

func (f fakeFlags) Enabled(uid, name string) bool { return name == FlagName && f[uid] }

type allFlags struct{}

func (allFlags) Enabled(_, name string) bool { return name == FlagName }

// messagingFlags has `notifications` and `messaging` on for everyone (the push-only message types need both).
type messagingFlags struct{}

func (messagingFlags) Enabled(_, name string) bool {
	return name == FlagName || name == MessagingFlagName
}

type fakePublisher struct {
	data [][]byte
	err  error
	// failFirst fails that many publishes with errBoom before succeeding.
	failFirst int
}

func (p *fakePublisher) Publish(_ context.Context, data []byte) error {
	if p.err != nil {
		return p.err
	}
	if p.failFirst > 0 {
		p.failFirst--
		return errBoom
	}
	p.data = append(p.data, data)
	return nil
}

type fakeSeen struct {
	uid string
	at  time.Time
	err error
}

func (s *fakeSeen) MarkNotificationsSeen(_ context.Context, uid string, at time.Time) error {
	s.uid, s.at = uid, at
	return s.err
}

func mustNoErr(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

const (
	postA = "1000000000000000001"
	postB = "1000000000000000002"
)

// SearchHandles satisfies identity.Directory; this fake never serves handle-prefix search.
func (d *fakeDirectory) SearchHandles(context.Context, string, int) ([]identity.Profile, error) {
	return nil, nil
}
