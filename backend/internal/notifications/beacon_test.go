package notifications

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"
)

// beaconA is a 19-digit beacon id (the same Snowflake shape as a post id).
const beaconA = "1234567890123456789"

func beaconEvent(t Type) Event {
	return Event{Type: t, ActorID: "alice", RecipientIDs: []string{"bob"}, BeaconID: beaconA, At: t0}
}

// TestDeliver_BeaconRowsAndPushes: each beacon type writes one row that names the beacon (never a post) under its
// natural key (R22), pushes once with ids only, and a redelivery is a duplicate: no second row, no second push.
func TestDeliver_BeaconRowsAndPushes(t *testing.T) {
	tests := []struct {
		t      Type
		wantID string
	}{
		{TypeBeaconRequest, "beacon_request_" + beaconA + "_alice"},
		{TypeBeaconAccepted, "beacon_accepted_" + beaconA},
		{TypeBeaconCancelled, "beacon_cancelled_" + beaconA},
		{TypeBeaconUpdated, "beacon_updated_" + beaconA + "_" + strconv.FormatInt(t0.UnixMilli(), 10)},
	}
	for _, tt := range tests {
		t.Run(string(tt.t), func(t *testing.T) {
			r := newRig(t, nil)
			r.addDevice("bob", "d1", "tok-1")
			out, err := r.f.Deliver(context.Background(), beaconEvent(tt.t))
			mustNoErr(t, err)
			if out.Created != 1 || out.Pushed != 1 {
				t.Fatalf("outcome = %+v, want one row and one push", out)
			}
			row, ok := r.repo.rows["bob"][tt.wantID]
			if !ok {
				t.Fatalf("rows for bob = %v, want %s", r.repo.rows["bob"], tt.wantID)
			}
			if row.BeaconID != beaconA || row.PostID != "" || row.Type != tt.t || row.Actor.UserID != "alice" {
				t.Errorf("row = %+v", row)
			}
			if got, want := r.sender.sent[0].Push, (Push{Type: tt.t, NotificationID: tt.wantID, BeaconID: beaconA, ActorID: "alice"}); got != want {
				t.Errorf("push = %+v, want %+v", got, want)
			}
			out, err = r.f.Deliver(context.Background(), beaconEvent(tt.t))
			mustNoErr(t, err)
			if out.Duplicate != 1 || out.Created != 0 || out.Pushed != 0 || r.repo.creates != 2 {
				t.Errorf("redelivery = %+v creates=%d, want one duplicate and nothing else", out, r.repo.creates)
			}
		})
	}
}

// TestDeliver_BeaconCancelRerunIsExactlyOnce (B07): the cancellation outbox re-emits every chunk when any chunk was
// lost, so the chunk that did go out is delivered again. Each of the 20 participants still ends with exactly one row
// and one push: the row id is per beacon in each recipient's subtree, and a duplicate never pushes.
func TestDeliver_BeaconCancelRerunIsExactlyOnce(t *testing.T) {
	r := newRig(t, nil)
	var first, second []string
	for i := range 20 {
		uid := "p" + string(rune('a'+i))
		r.dir.profiles[uid] = newDirectory(uid).profiles[uid]
		r.addDevice(uid, "d-"+uid, "tok-"+uid)
		if i < MaxRecipientsPerEvent {
			first = append(first, uid)
		} else {
			second = append(second, uid)
		}
	}
	chunk := func(uids []string) Event {
		ev := beaconEvent(TypeBeaconCancelled)
		ev.RecipientIDs = uids
		return ev
	}
	// The inline run: the first chunk is delivered, the second is lost before publishing.
	out, err := r.f.Deliver(context.Background(), chunk(first))
	mustNoErr(t, err)
	if out.Created != 10 {
		t.Fatalf("first chunk = %+v", out)
	}
	// The sweep's re-run delivers both chunks again (and a lost Done runs it once more).
	for range 2 {
		for _, c := range [][]string{first, second} {
			_, err := r.f.Deliver(context.Background(), chunk(c))
			mustNoErr(t, err)
		}
	}
	pushes := map[string]int{}
	for _, s := range r.sender.sent {
		pushes[s.Token]++
	}
	for _, uid := range append(append([]string(nil), first...), second...) {
		if n := len(r.repo.rows[uid]); n != 1 {
			t.Errorf("%s has %d rows, want 1", uid, n)
		}
		if _, ok := r.repo.rows[uid]["beacon_cancelled_"+beaconA]; !ok {
			t.Errorf("%s rows = %v", uid, r.repo.rows[uid])
		}
		if pushes["tok-"+uid] != 1 {
			t.Errorf("%s got %d pushes, want 1", uid, pushes["tok-"+uid])
		}
	}
}

// TestDeliver_BeaconSuppressionMatrix (spec 7.3): a cancellation never crosses a block or a mute in either direction;
// the other accepted participant still gets the row and the push.
func TestDeliver_BeaconSuppressionMatrix(t *testing.T) {
	tests := []struct {
		name string
		snap graphSnap
	}{
		{"participant blocked the organiser", graphSnap{Blocked: map[string]bool{"alice": true}}},
		{"organiser blocked the participant", graphSnap{BlockedBy: map[string]bool{"alice": true}}},
		{"participant muted the organiser", graphSnap{Muted: map[string]bool{"alice": true}}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			r := newRig(t, nil)
			r.social.snaps["bob"] = tt.snap
			r.addDevice("bob", "d1", "tok-b")
			r.addDevice("carol", "d2", "tok-c")
			ev := beaconEvent(TypeBeaconCancelled)
			ev.RecipientIDs = []string{"bob", "carol"}
			out, err := r.f.Deliver(context.Background(), ev)
			mustNoErr(t, err)
			if out.Suppressed != 1 || out.Created != 1 || out.Pushed != 1 {
				t.Fatalf("outcome = %+v, want bob suppressed and carol delivered", out)
			}
			if len(r.repo.rows["bob"]) != 0 || len(r.repo.rows["carol"]) != 1 || r.sender.sent[0].Token != "tok-c" {
				t.Errorf("rows bob=%v carol=%v sent=%+v", r.repo.rows["bob"], r.repo.rows["carol"], r.sender.sent)
			}
		})
	}
}

// TestValidateBeaconEvent: a beacon event without a 19-digit beacon id can never be delivered; the handler acknowledges
// it (no retry, no DLQ) and writes nothing.
func TestValidateBeaconEvent(t *testing.T) {
	base := func(ty Type) Event { return Event{Type: ty, ActorID: "alice", RecipientIDs: []string{"bob"}} }
	with := func(e Event, f func(*Event)) Event { f(&e); return e }
	tests := []struct {
		name string
		ev   Event
		want string
	}{
		{"valid", beaconEvent(TypeBeaconRequest), ""},
		{"empty id", base(TypeBeaconAccepted), "invalid_beacon"},
		{"short id", with(base(TypeBeaconCancelled), func(e *Event) { e.BeaconID = "123" }), "invalid_beacon"},
		{"letter", with(base(TypeBeaconRequest), func(e *Event) { e.BeaconID = "12345678901234567a9" }), "invalid_beacon"},
		{"post instead of beacon", with(base(TypeBeaconRequest), func(e *Event) { e.PostID = postA }), "invalid_beacon"},
	}
	for _, tt := range tests {
		if got := validateEvent(tt.ev); got != tt.want {
			t.Errorf("%s: validateEvent = %q, want %q", tt.name, got, tt.want)
		}
	}
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-1")
	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelope(t, []byte(`{"v":1,"type":"beacon_request","actorId":"alice","recipientIds":["bob"],"beaconId":"123","at":1}`)))
	if w.Code != http.StatusNoContent || len(r.repo.rows) != 0 || len(r.sender.sent) != 0 {
		t.Errorf("code=%d rows=%d sent=%d, want an ack and nothing else", w.Code, len(r.repo.rows), len(r.sender.sent))
	}
	if !strings.Contains(r.logs.String(), `"dropped":1`) {
		t.Errorf("delivery line does not count the drop: %s", r.logs.String())
	}
}

// TestBeaconPushPayloadAndText (R26): a beacon push's data is type, notificationId, beaconId and actorId (no postId);
// the text is generic and names no title, venue or account.
func TestBeaconPushPayloadAndText(t *testing.T) {
	want := map[Type][2]string{
		TypeBeaconRequest:   {"New join request", "Someone asked to join your plan"},
		TypeBeaconAccepted:  {"Request accepted", "Your request to join a plan was accepted"},
		TypeBeaconCancelled: {"Plan cancelled", "A plan you joined was cancelled"},
	}
	for ty, text := range want {
		m := buildMessage("tok", Push{Type: ty, NotificationID: "n1", BeaconID: beaconA, ActorID: "alice"})
		if len(m.Data) != 4 || m.Data["type"] != string(ty) || m.Data["notificationId"] != "n1" || m.Data["beaconId"] != beaconA || m.Data["actorId"] != "alice" {
			t.Errorf("%s: data = %v, want type, notificationId, beaconId, actorId", ty, m.Data)
		}
		if _, has := m.Data["postId"]; has {
			t.Errorf("%s: data carries postId", ty)
		}
		if m.Notification.Title != text[0] || m.Notification.Body != text[1] {
			t.Errorf("%s: text = %q / %q, want %q / %q", ty, m.Notification.Title, m.Notification.Body, text[0], text[1])
		}
		if strings.Contains(m.Notification.Title+m.Notification.Body, "@") {
			t.Errorf("%s: push text names an account", ty)
		}
	}
}

// TestEmitterBeaconNeedsOnlyNotificationsFlag (R21): a beacon event is published when the recipient has `notifications`
// on, with no second flag; the wire event names the beacon and no post.
func TestEmitterBeaconNeedsOnlyNotificationsFlag(t *testing.T) {
	pub := &fakePublisher{}
	e := NewPubSubEmitter(pub, flagSet{"bob|" + FlagName: true}, nil)
	mustNoErr(t, e.Emit(context.Background(), beaconEvent(TypeBeaconRequest)))
	if len(pub.data) != 1 {
		t.Fatalf("published = %d, want 1", len(pub.data))
	}
	var raw map[string]any
	mustNoErr(t, json.Unmarshal(pub.data[0], &raw))
	if raw["type"] != "beacon_request" || raw["beaconId"] != beaconA || raw["postId"] != nil {
		t.Errorf("wire = %v", raw)
	}
	var w wireEvent
	mustNoErr(t, json.Unmarshal(pub.data[0], &w))
	if w.BeaconID != beaconA {
		t.Errorf("wireEvent.BeaconID = %q", w.BeaconID)
	}
	e = NewPubSubEmitter(pub, flagSet{}, nil)
	mustNoErr(t, e.Emit(context.Background(), beaconEvent(TypeBeaconAccepted)))
	if len(pub.data) != 1 {
		t.Errorf("published with notifications off for the recipient")
	}
}

// TestDeliver_BeaconUpdatedOneRowPerEdit (F28): a redelivery of the same edit is a duplicate (no second row, no second
// push); a later edit of the same beacon is a new row and a new push.
func TestDeliver_BeaconUpdatedOneRowPerEdit(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-1")
	first := beaconEvent(TypeBeaconUpdated)
	for range 2 {
		_, err := r.f.Deliver(context.Background(), first)
		mustNoErr(t, err)
	}
	second := first
	second.At = first.At.Add(time.Minute)
	out, err := r.f.Deliver(context.Background(), second)
	mustNoErr(t, err)
	if out.Created != 1 || out.Pushed != 1 {
		t.Fatalf("second edit = %+v, want a new row and push", out)
	}
	if n := len(r.repo.rows["bob"]); n != 2 {
		t.Fatalf("rows = %v, want 2 (one per edit)", r.repo.rows["bob"])
	}
	if len(r.sender.sent) != 2 {
		t.Fatalf("pushes = %d, want 2", len(r.sender.sent))
	}
}

// TestBeaconUpdated_CarriesTheMove: the old and the new start of a moved plan travel the queue, the stored row and the
// API answer; a change of duration or cost only carries neither, on the wire or in the row.
func TestBeaconUpdated_CarriesTheMove(t *testing.T) {
	was, now := t0.Add(5*time.Hour), t0.Add(5*time.Hour+30*time.Minute)
	for _, tc := range []struct {
		name     string
		was, now time.Time
	}{{"moved", was, now}, {"cost only", time.Time{}, time.Time{}}} {
		t.Run(tc.name, func(t *testing.T) {
			ev := beaconEvent(TypeBeaconUpdated)
			ev.PreviousStartAt, ev.StartAt = tc.was, tc.now
			data, err := encodeEvent(ev)
			mustNoErr(t, err)
			moved := !tc.was.IsZero()
			if got := strings.Contains(string(data), "StartAt"); got != moved {
				t.Fatalf("wire = %s, times present = %v, want %v", data, got, moved)
			}
			r := newRig(t, nil)
			w := httptest.NewRecorder()
			r.f.Handler().ServeHTTP(w, envelope(t, data))
			if w.Code != http.StatusNoContent {
				t.Fatalf("status = %d", w.Code)
			}
			for _, row := range r.repo.rows["bob"] {
				if !row.PreviousStartAt.Equal(tc.was) || !row.StartAt.Equal(tc.now) {
					t.Errorf("row times = %v -> %v, want %v -> %v", row.PreviousStartAt, row.StartAt, tc.was, tc.now)
				}
				p := ToProto(row)
				if (p.PreviousStartAt != nil) != moved || (p.StartAt != nil) != moved {
					t.Fatalf("proto = %v", p)
				}
				if moved && (!p.PreviousStartAt.AsTime().Equal(tc.was) || !p.StartAt.AsTime().Equal(tc.now)) {
					t.Errorf("proto times = %v -> %v", p.PreviousStartAt.AsTime(), p.StartAt.AsTime())
				}
			}
			if len(r.repo.rows["bob"]) != 1 {
				t.Fatalf("rows = %v", r.repo.rows["bob"])
			}
			// The push stays ids only.
			for _, s := range r.sender.sent {
				if strings.Contains(fmt.Sprint(buildMessage("tok", s.Push).Data), "tart") {
					t.Error("the push carries a time")
				}
			}
		})
	}
}

// TestNotificationDoc_KeepsTheMove: the times survive the stored form; without them the fields are absent, not zero.
func TestNotificationDoc_KeepsTheMove(t *testing.T) {
	was, now := t0.Add(time.Hour), t0.Add(2*time.Hour)
	d := toDoc(Notification{Type: TypeBeaconUpdated, BeaconID: beaconA, CreatedAt: t0, PreviousStartAt: was, StartAt: now})
	if n := d.toNotification("n"); !n.PreviousStartAt.Equal(was) || !n.StartAt.Equal(now) {
		t.Errorf("round trip = %v -> %v", n.PreviousStartAt, n.StartAt)
	}
	d = toDoc(Notification{Type: TypeBeaconUpdated, BeaconID: beaconA, CreatedAt: t0})
	if d.PreviousStartAt != nil || d.StartAt != nil {
		t.Errorf("doc = %+v, want no times", d)
	}
}

// A plan that went with its host's account: the notice still arrives (the host is no longer in the directory), names a
// role and no person, holds no id the erasure would look for, and stays in the list. Without ActorGone the same event is
// dropped as before.
func TestDeliver_BeaconCancelledByAGoneHost(t *testing.T) {
	r := newRig(t, nil)
	delete(r.dir.profiles, "alice")
	r.addDevice("bob", "d1", "tok-b")
	ev := beaconEvent(TypeBeaconCancelled)
	out, err := r.f.Deliver(context.Background(), ev)
	mustNoErr(t, err)
	if out.Dropped != 1 || len(r.repo.rows["bob"]) != 0 {
		t.Fatalf("an unmarked event of a gone actor = %+v", out)
	}

	ev.ActorGone = true
	for range 2 { // a redelivery writes and pushes nothing more
		_, err = r.f.Deliver(context.Background(), ev)
		mustNoErr(t, err)
	}
	row, ok := r.repo.rows["bob"]["beacon_cancelled_"+beaconA]
	if !ok || len(r.repo.rows["bob"]) != 1 || row.Actor != goneHost || row.ActorIDs == nil || len(row.ActorIDs) != 0 || row.BeaconID != beaconA {
		t.Fatalf("row = %+v", row)
	}
	if len(r.sender.sent) != 1 || strings.Contains(fmt.Sprintf("%+v", r.sender.sent), "alice") {
		t.Fatalf("pushes = %+v", r.sender.sent)
	}
	got, err := newService(r.repo, r.dir, &fakeSeen{}, func() time.Time { return t0.Add(time.Hour) }).List(context.Background(), "bob", ListInput{})
	mustNoErr(t, err)
	if len(got.Notifications) != 1 {
		t.Fatalf("listed = %+v", got.Notifications)
	}
	p := ToProto(got.Notifications[0])
	if p.GetActor().GetDisplayName() != "The host" || p.GetActor().GetUserId() != "" || p.GetActorCount() != 1 || len(p.GetActors()) != 0 {
		t.Fatalf("wire = %v", p)
	}
}

// ActorGone travels on the wire and is refused on every type whose row says who did it.
func TestActorGone_WireAndValidation(t *testing.T) {
	ev := beaconEvent(TypeBeaconCancelled)
	ev.ActorGone = true
	data, err := encodeEvent(ev)
	mustNoErr(t, err)
	if !strings.Contains(string(data), `"actorGone":true`) || validateEvent(ev) != "" {
		t.Fatalf("wire = %s, invalid %q", data, validateEvent(ev))
	}
	other := beaconEvent(TypeBeaconAccepted)
	other.ActorGone = true
	if got := validateEvent(other); got != "invalid_actor" {
		t.Fatalf("an accepted request by nobody = %q", got)
	}
}
