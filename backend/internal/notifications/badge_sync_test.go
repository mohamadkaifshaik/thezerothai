package notifications

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"
)

// fakeCounter is the FanoutDeps.Badge seam: it records each call's uid and since.
type fakeCounter struct {
	mu    sync.Mutex
	n     int64
	err   error
	calls []string
	since []time.Time
}

func (c *fakeCounter) UnreadNotifications(_ context.Context, uid string, since time.Time) (int64, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.calls = append(c.calls, uid)
	c.since = append(c.since, since)
	return c.n, c.err
}

// recordingEmitter is the service's Events seam.
type recordingEmitter struct {
	events []Event
	err    error
}

func (e *recordingEmitter) Emit(_ context.Context, ev Event) error {
	e.events = append(e.events, ev)
	return e.err
}

func badgeRig(t *testing.T, c *fakeCounter) *fanoutRig {
	t.Helper()
	r := newRig(t, nil)
	r.f.d.Badge = c
	return r
}

// The badge_sync message names nothing, clears the iOS icon without a banner, and does not wake Android urgently.
func TestBuildMessage_BadgeSync(t *testing.T) {
	t.Parallel()
	for _, pl := range []Platform{PlatformIOS, PlatformAndroid, PlatformWeb} {
		msg := buildMessage("tok", Push{Type: TypeBadgeSync, Platform: pl})
		if msg.Notification != nil {
			t.Errorf("%s: a visible notification: %+v", pl, msg.Notification)
		}
		if len(msg.Data) != 2 || msg.Data["type"] != "badge_sync" || msg.Data["badge"] != "0" {
			t.Errorf("%s: data = %v, want type and badge only", pl, msg.Data)
		}
		if msg.Android == nil || msg.Android.Priority != "normal" || msg.Android.CollapseKey != "badge_sync" {
			t.Errorf("%s: android = %+v", pl, msg.Android)
		}
		aps := msg.APNS.Payload.Aps
		if aps.Badge == nil || *aps.Badge != 0 || !aps.ContentAvailable || aps.Alert != nil || aps.Sound != "" {
			t.Errorf("%s: aps = %+v, want badge 0 and content-available only", pl, aps)
		}
		if h := msg.APNS.Headers; h["apns-push-type"] != "alert" || h["apns-priority"] != "5" || h["apns-collapse-id"] != "badge_sync" {
			t.Errorf("%s: apns headers = %v", pl, h)
		}
	}
}

// A visible push carries aps.badge on iOS only; a nil badge leaves the icon alone.
func TestBuildMessage_IOSBadge(t *testing.T) {
	t.Parallel()
	n := int64(7)
	for _, ty := range []Type{TypeFollow, TypeReply, TypeBeaconRequest, TypeCommunityJoinRequest} {
		p := Push{Type: ty, NotificationID: "n1", PostID: postA, BeaconID: beaconA, CommunityID: communityA, ActorID: "a1", Badge: &n, Platform: PlatformIOS}
		msg := buildMessage("tok", p)
		if msg.APNS.Payload == nil || msg.APNS.Payload.Aps.Badge == nil || *msg.APNS.Payload.Aps.Badge != 7 {
			t.Errorf("%s ios: apns payload = %+v, want badge 7", ty, msg.APNS.Payload)
		}
		if _, ok := msg.Data["badge"]; ok {
			t.Errorf("%s: badge leaked into the data map", ty)
		}
		p.Platform = PlatformAndroid
		if a := buildMessage("tok", p); a.APNS.Payload != nil && a.APNS.Payload.Aps.Badge != nil {
			t.Errorf("%s android: aps.badge set", ty)
		}
		p.Platform, p.Badge = PlatformIOS, nil
		if b := buildMessage("tok", p); b.APNS.Payload != nil && b.APNS.Payload.Aps.Badge != nil {
			t.Errorf("%s ios without a count: aps.badge set", ty)
		}
	}
}

// badge_sync reaches only the actor's own devices, needs no messaging flag, is never held by a preference or limiter.
func TestDeliver_BadgeSync(t *testing.T) {
	t.Run("own devices", func(t *testing.T) {
		r := newRig(t, nil) // `notifications` only: no messaging flag
		r.addDevice("bob", "dev-1", "tok-1")
		r.repo.devices["bob"] = append(r.repo.devices["bob"], Device{ID: "dev-2", Token: "tok-2", Platform: PlatformIOS}, Device{ID: "dev-3", Token: "tok-3", Platform: PlatformWeb})
		out, err := r.f.Deliver(context.Background(), Event{Type: TypeBadgeSync, ActorID: "bob", RecipientIDs: []string{"bob"}, At: t0})
		mustNoErr(t, err)
		if out.Pushed != 2 || out.Created != 0 || len(r.repo.rows["bob"]) != 0 {
			t.Fatalf("outcome = %+v rows = %v, want 2 pushes (not the web device) and no row", out, r.repo.rows["bob"])
		}
		for _, s := range r.sender.sent {
			if s.Push.Type != TypeBadgeSync || s.Push.ConversationID != "" || s.Push.ActorID != "" || s.Push.Badge != nil {
				t.Errorf("push = %+v", s.Push)
			}
		}
	})
	t.Run("another user's devices are refused", func(t *testing.T) {
		r := newRig(t, nil)
		r.addDevice("bob", "dev-1", "tok-1")
		for _, rec := range [][]string{{"bob"}, {"alice", "bob"}} {
			out, err := r.f.Deliver(context.Background(), Event{Type: TypeBadgeSync, ActorID: "alice", RecipientIDs: rec, At: t0})
			mustNoErr(t, err)
			if out.Dropped != 1 || out.Pushed != 0 {
				t.Errorf("recipients %v: outcome = %+v, want dropped", rec, out)
			}
		}
	})
	t.Run("never held by quiet hours or the message limiter", func(t *testing.T) {
		repo := newFakePrefsRepo()
		p := DefaultPrefs()
		p.PausedUntil = t0.Add(time.Hour)
		repo.docs["bob"] = p
		r := prefsRig(t, prefsFlagsOn("bob"), repo)
		r.addDevice("bob", "dev-1", "tok-1")
		r.f.d.MessagePushLimit = NewPushLimiter(1)
		for i := range 3 {
			out, err := r.f.Deliver(context.Background(), Event{Type: TypeBadgeSync, ActorID: "bob", RecipientIDs: []string{"bob"}, At: t0})
			mustNoErr(t, err)
			if out.Pushed != 1 {
				t.Fatalf("send %d: outcome = %+v", i, out)
			}
		}
	})
}

// The unread count is read once per recipient per event, only for a visible row push to an iOS device, from the
// recipient's seenAt; a failed count sends the push without a badge.
func TestDeliver_IOSBadgeCount(t *testing.T) {
	seen := t0.Add(-time.Hour)
	setup := func(t *testing.T, c *fakeCounter) *fanoutRig {
		r := badgeRig(t, c)
		p := r.dir.profiles["bob"]
		p.NotificationsSeenAt = seen
		r.dir.profiles["bob"] = p
		r.repo.devices["bob"] = []Device{
			{ID: "dev-i1", Token: "tok-i1", Platform: PlatformIOS},
			{ID: "dev-a", Token: "tok-a", Platform: PlatformAndroid},
			{ID: "dev-i2", Token: "tok-i2", Platform: PlatformIOS},
		}
		return r
	}
	t.Run("one read, iOS only", func(t *testing.T) {
		c := &fakeCounter{n: 4}
		r := setup(t, c)
		out, err := r.f.Deliver(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0})
		mustNoErr(t, err)
		if out.Pushed != 3 || len(c.calls) != 1 || c.calls[0] != "bob" || !c.since[0].Equal(seen) {
			t.Fatalf("outcome = %+v, counter calls = %v since %v", out, c.calls, c.since)
		}
		for _, s := range r.sender.sent {
			ios := s.Token != "tok-a"
			if ios && (s.Push.Badge == nil || *s.Push.Badge != 4 || s.Push.Platform != PlatformIOS) {
				t.Errorf("%s: push = %+v, want badge 4", s.Token, s.Push)
			}
			if !ios && s.Push.Badge != nil {
				t.Errorf("android push carries a badge")
			}
		}
	})
	t.Run("a failed count still pushes", func(t *testing.T) {
		c := &fakeCounter{err: errors.New("boom")}
		r := setup(t, c)
		out, err := r.f.Deliver(context.Background(), Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0})
		mustNoErr(t, err)
		if out.Pushed != 3 || len(c.calls) != 1 {
			t.Fatalf("outcome = %+v, calls = %d", out, len(c.calls))
		}
		for _, s := range r.sender.sent {
			if s.Push.Badge != nil {
				t.Errorf("%s: badge set after a failed count", s.Token)
			}
		}
	})
	t.Run("push-only and silent pushes never count", func(t *testing.T) {
		c := &fakeCounter{n: 4}
		r := setup(t, c)
		r.f.d.Flags = messagingFlags{}
		for _, ev := range []Event{
			{Type: TypeMessage, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: "0123456789abcdef0123456789abcdef", At: t0},
			{Type: TypeBadgeSync, ActorID: "bob", RecipientIDs: []string{"bob"}, At: t0},
		} {
			_, err := r.f.Deliver(context.Background(), ev)
			mustNoErr(t, err)
		}
		if len(c.calls) != 0 {
			t.Errorf("counter called %d times", len(c.calls))
		}
	})
}

// MarkSeen nudges the caller's own devices after a write, never on the no-op path, and a failed emit is not an error.
func TestMarkSeen_EmitsBadgeSync(t *testing.T) {
	em := &recordingEmitter{}
	dir := newDirectory("me")
	svc := NewService(Deps{Repo: newFakeRepo(), Directory: dir, Social: &fakeSocial{}, Seen: &fakeSeen{}, CursorKey: testKey, Now: func() time.Time { return t0 }, Events: em})
	_, err := svc.MarkSeen(context.Background(), "me", goodKey)
	mustNoErr(t, err)
	if len(em.events) != 1 {
		t.Fatalf("events = %+v", em.events)
	}
	if ev := em.events[0]; ev.Type != TypeBadgeSync || ev.ActorID != "me" || len(ev.RecipientIDs) != 1 || ev.RecipientIDs[0] != "me" || !ev.At.Equal(t0) {
		t.Errorf("event = %+v", ev)
	}
	if reason := validateEvent(em.events[0]); reason != "" {
		t.Errorf("the emitted event is not deliverable: %s", reason)
	}

	// A fresh seenAt (inside MarkSeenMinInterval) writes nothing and sends nothing.
	p := dir.profiles["me"]
	p.NotificationsSeenAt = t0.Add(-time.Second)
	dir.profiles["me"] = p
	_, err = svc.MarkSeen(context.Background(), "me", goodKey)
	mustNoErr(t, err)
	if len(em.events) != 1 {
		t.Errorf("no-op mark sent a nudge: %+v", em.events)
	}

	em2 := &recordingEmitter{err: errBoom}
	svc2 := NewService(Deps{Repo: newFakeRepo(), Directory: newDirectory("me"), Social: &fakeSocial{}, Seen: &fakeSeen{}, CursorKey: testKey, Now: func() time.Time { return t0 }, Events: em2})
	if _, err := svc2.MarkSeen(context.Background(), "me", goodKey); err != nil {
		t.Errorf("a failed nudge failed MarkSeen: %v", err)
	}
}
