package identity

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/clientinfo"
)

// UpdateSessions mirrors FirestoreRepo: change decides on the stored profile and only a change is written.
func (f *fakeRepo) UpdateSessions(_ context.Context, uid string, change func(p Profile) ([]AccountSession, bool, error)) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	p, ok := f.profiles[uid]
	if !ok {
		return false, ErrNotFound
	}
	next, changed, err := change(p)
	if err != nil || !changed {
		return false, err
	}
	p.SessionsEnc = encodeSessions(next)
	f.profiles[uid] = p
	f.sessionWrites++
	return true, nil
}

func sessionIDs(all []AccountSession) string {
	var out []string
	for _, s := range all {
		out = append(out, s.ID())
	}
	return strings.Join(out, ",")
}

// session signed in d after cutT0 and was last seen at seen.
func session(d time.Duration, seen time.Time, ended bool) AccountSession {
	return AccountSession{SignedInAt: cutT0.Add(d), Platform: "android", LastSeenAt: seen, Ended: ended}
}

// TestSeenSession: a new sign-in is noted, a known one at most once a day, an ended one never comes back.
func TestSeenSession(t *testing.T) {
	now := cutT0.Add(48 * time.Hour)
	fresh := session(0, now.Add(-time.Hour), false)
	stale := session(0, now.Add(-25*time.Hour), false)
	for name, tc := range map[string]struct {
		all     []AccountSession
		changed bool
	}{
		"new":        {nil, true},
		"seen today": {[]AccountSession{fresh}, false},
		"stale":      {[]AccountSession{stale}, true},
		"ended":      {[]AccountSession{session(0, now.Add(-25*time.Hour), true)}, false},
	} {
		got, changed := seenSession(tc.all, cutT0, "web", time.Time{}, now)
		if changed != tc.changed {
			t.Errorf("%s: changed = %v, want %v", name, changed, tc.changed)
		}
		if changed && (len(got) != 1 || got[0].Platform != "web" || !got[0].LastSeenAt.Equal(now) || !got[0].SignedInAt.Equal(cutT0)) {
			t.Errorf("%s: got %+v", name, got)
		}
	}
}

// TestKeptSessions: what may be forgotten is forgotten, and an ended session only once the cut covers it.
func TestKeptSessions(t *testing.T) {
	now := cutT0.Add(200 * 24 * time.Hour)
	old := now.Add(-sessionListedFor - time.Hour)
	all := []AccountSession{
		session(1*time.Second, old, false), // not used for 90 days
		session(2*time.Second, old, true),  // ended: kept however old
		session(3*time.Second, now, false),
		session(time.Hour, now, false),
	}
	if got := keptSessions(all, time.Time{}, now); len(got) != 3 {
		t.Errorf("kept = %s, want all but the unused one", sessionIDs(got))
	}
	if got := keptSessions(all, cutT0.Add(time.Minute), now); len(got) != 1 || !got[0].SignedInAt.Equal(cutT0.Add(time.Hour)) {
		t.Errorf("kept after the cut = %s, want the last only", sessionIDs(got))
	}
	var many []AccountSession
	for i := range maxOpenSessions + 5 {
		many = append(many, session(time.Duration(i)*time.Second, now.Add(-time.Duration(i)*time.Hour), false))
	}
	if got := keptSessions(many, time.Time{}, now); len(got) != maxOpenSessions || got[0].ID() != many[0].ID() {
		t.Errorf("kept %d open sessions, want the %d last used", len(got), maxOpenSessions)
	}
}

// fakePushDrops records the drops as "before <unix>" and "of <unix>" and can fail.
type fakePushDrops struct {
	calls []string
	err   error
}

func (f *fakePushDrops) DropPushRegistrationsBefore(_ context.Context, uid string, cut time.Time) (int, error) {
	f.calls = append(f.calls, fmt.Sprintf("%s before %d", uid, cut.Unix()))
	return 1, f.err
}

func (f *fakePushDrops) DropPushRegistrationsOf(_ context.Context, uid string, signedInAt time.Time) (int, error) {
	f.calls = append(f.calls, fmt.Sprintf("%s of %d", uid, signedInAt.Unix()))
	return 1, f.err
}

// TestNotedSession_ContinuesTheDevicesEarlierOne: a device that confirmed the person again keeps one line in the list; an
// ended session, another kind of app and a later or unknown session are left alone.
func TestNotedSession_ContinuesTheDevicesEarlierOne(t *testing.T) {
	now := cutT0.Add(48 * time.Hour)
	seen := now.Add(-time.Hour)
	other := session(time.Minute, seen, false)
	re := cutT0.Add(47 * time.Hour)
	for name, tc := range map[string]struct {
		all      []AccountSession
		was      time.Time
		platform string
		want     int
	}{
		"continued":           {[]AccountSession{session(0, seen, false), other}, cutT0, "android", 2},
		"no word of it":       {[]AccountSession{session(0, seen, false), other}, time.Time{}, "android", 3},
		"unknown":             {[]AccountSession{other}, cutT0, "android", 2},
		"ended stays refused": {[]AccountSession{session(0, seen, true), other}, cutT0, "android", 3},
		"another platform":    {[]AccountSession{session(0, seen, false), other}, cutT0, "web", 3},
		"itself":              {[]AccountSession{session(0, seen, false), other}, re, "android", 3},
	} {
		got, changed := notedSession(tc.all, tc.was, re, tc.platform, time.Time{}, now)
		if !changed || len(got) != tc.want {
			t.Errorf("%s: %d sessions (changed %v), want %d", name, len(got), changed, tc.want)
		}
		if tc.want == 2 && slices.ContainsFunc(got, func(s AccountSession) bool { return s.is(cutT0) }) {
			t.Errorf("%s: the earlier session is still listed", name)
		}
	}
	// Already noted (GetMe without the header came first): the earlier one still goes, with a write.
	both := []AccountSession{session(0, seen, false), {SignedInAt: re, Platform: "android", LastSeenAt: now}}
	if got, changed := notedSession(both, cutT0, re, "android", time.Time{}, now); !changed || len(got) != 1 || !got[0].is(re) {
		t.Errorf("noted before = %s (changed %v), want the new one only", sessionIDs(got), changed)
	}
	if _, changed := notedSession(both[1:], cutT0, re, "android", time.Time{}, now); changed {
		t.Error("a repeat writes again")
	}
}

// TestGetMe_SessionWasHeader: the header reaches the sessions; garbage is ignored.
func TestGetMe_SessionWasHeader(t *testing.T) {
	for header, want := range map[string]int{strconv.FormatInt(cutT0.Unix(), 10): 1, "": 2, "x": 2, "-5": 2} {
		repo := newFakeRepo()
		old := AccountSession{SignedInAt: cutT0, Platform: "web", LastSeenAt: cutT1}
		repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsEnc: encodeSessions([]AccountSession{old})}
		s := New(repo, NewCache(time.Minute), time.Hour, WithFeatureFlags(&fakeFeatureFlags{enabled: []string{DeviceSignOutFlag}})).(*service)
		s.now = func() time.Time { return cutT2 }
		req := connect.NewRequest(&identityv1.GetMeRequest{})
		req.Header().Set(SessionWasHeader, header)
		if _, err := NewServer(s, WithClock(s.now)).GetMe(webSessionCtx(cutT1), req); err != nil {
			t.Fatal(err)
		}
		if got := repo.profiles["u1"].Sessions(); len(got) != want {
			t.Errorf("header %q: sessions = %s, want %d", header, sessionIDs(got), want)
		}
	}
}

func webSessionCtx(authTime time.Time) context.Context {
	return clientinfo.WithClient(endSessionsCtx(authTime), clientinfo.Client{Platform: clientinfo.PlatformWeb, Level: 1})
}

// TestSessions_NotedListedAndEnded: GetMe notes the session once, the list has this one first, and an ended session is
// refused and gone from the list while its push registrations are dropped.
func TestSessions_NotedListedAndEnded(t *testing.T) {
	now := cutT2
	repo := newFakeRepo()
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsEnc: encodeSessions([]AccountSession{session(0, now.Add(-time.Hour), false)})}
	push := &fakePushDrops{}
	s := New(repo, NewCache(time.Minute), time.Hour, WithFeatureFlags(&fakeFeatureFlags{enabled: []string{DeviceSignOutFlag}}), WithPushDrop(push)).(*service)
	s.now = func() time.Time { return now }
	ctx := webSessionCtx(cutT1)

	for range 2 {
		if _, err := s.GetMe(ctx, "u1"); err != nil {
			t.Fatal(err)
		}
	}
	if repo.sessionWrites != 1 {
		t.Fatalf("GetMe wrote the session %d times, want once", repo.sessionWrites)
	}
	srv := NewServer(s, WithFlagChecker(signOutOn{}), WithReauthMaxAge(2*time.Hour), WithClock(s.now))
	list, err := srv.ListSessions(ctx, connect.NewRequest(&identityv1.ListSessionsRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	got := list.Msg.GetSessions()
	if len(got) != 2 || !got[0].GetCurrent() || got[0].GetPlatform() != identityv1.SessionPlatform_SESSION_PLATFORM_WEB ||
		got[1].GetCurrent() || got[1].GetPlatform() != identityv1.SessionPlatform_SESSION_PLATFORM_ANDROID || !got[1].GetSignedInAt().AsTime().Equal(cutT0) {
		t.Fatalf("sessions = %v", got)
	}
	end := func(id string) error {
		_, err := srv.EndSession(ctx, connect.NewRequest(&identityv1.EndSessionRequest{SessionId: id}))
		return err
	}
	for _, id := range []string{got[0].GetId(), "", "x", "-1"} {
		if err := end(id); err == nil {
			t.Errorf("EndSession(%q) = %v, want VALIDATION", id, err)
		}
	}
	for range 2 { // a repeat writes nothing and drops push again
		if err := end(got[1].GetId()); err != nil {
			t.Fatal(err)
		}
	}
	drop := fmt.Sprintf("u1 of %d", cutT0.Unix()) // the ended session's own registrations, no other device's
	if repo.sessionWrites != 2 || !slices.Equal(push.calls, []string{drop, drop}) {
		t.Fatalf("writes %d, drops %v; want 2 writes and %q twice", repo.sessionWrites, push.calls, drop)
	}
	for at, want := range map[time.Time]bool{cutT0: true, cutT1: false} {
		if ended, err := s.SessionEnded(ctx, "u1", at); err != nil || ended != want {
			t.Errorf("SessionEnded(%v) = %v, %v; want %v", at, ended, err, want)
		}
	}
	if list, err = srv.ListSessions(ctx, connect.NewRequest(&identityv1.ListSessionsRequest{})); err != nil || len(list.Msg.GetSessions()) != 1 {
		t.Fatalf("after = %v, %v; want this session only", list, err)
	}
}

// TestEndSession_Refusals: a stale sign-in, the flag off, and too many ended sessions write nothing; a failed push drop is
// an error the app sends again.
func TestEndSession_Refusals(t *testing.T) {
	now := cutT2
	var full []AccountSession
	for i := range maxEndedSessions {
		full = append(full, session(time.Duration(i+1)*time.Second, now, true))
	}
	full = append(full, session(0, now, false))
	repo := newFakeRepo()
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsEnc: encodeSessions(full)}
	s := New(repo, NewCache(time.Minute), time.Hour, WithPushDrop(&fakePushDrops{err: errors.New("down")})).(*service)
	s.now = func() time.Time { return now }
	req := connect.NewRequest(&identityv1.EndSessionRequest{SessionId: session(0, now, false).ID()})
	fresh := endSessionsCtx(cutT1)

	on := NewServer(s, WithFlagChecker(signOutOn{}), WithReauthMaxAge(2*time.Hour), WithClock(s.now))
	if _, err := NewServer(s, WithReauthMaxAge(2*time.Hour), WithClock(s.now)).EndSession(fresh, req); err == nil {
		t.Error("flag off: want a refusal")
	}
	if _, err := NewServer(s, WithFlagChecker(signOutOn{}), WithReauthMaxAge(time.Minute), WithClock(s.now)).EndSession(fresh, req); err == nil {
		t.Error("a sign-in an hour ago: want a refusal")
	}
	if _, err := on.EndSession(fresh, req); err == nil || !strings.Contains(err.Error(), "too many") {
		t.Errorf("full = %v, want LIMIT_REACHED", err)
	}
	if repo.sessionWrites != 0 {
		t.Fatalf("a refusal wrote %d times", repo.sessionWrites)
	}
	repo.profiles["u1"] = Profile{UserID: "u1", Status: AccountStatusActive, SessionsEnc: encodeSessions(full[maxEndedSessions-1:])}
	if _, err := on.EndSession(fresh, req); err == nil || repo.sessionWrites != 1 {
		t.Errorf("push drop failed = %v with %d writes, want an error after the write", err, repo.sessionWrites)
	}
	if raw, _ := json.Marshal(profileSection(repo.profiles["u1"])); !strings.Contains(string(raw), `"platform":"android"`) {
		t.Errorf("export section = %s, want the sessions", raw)
	}
}
