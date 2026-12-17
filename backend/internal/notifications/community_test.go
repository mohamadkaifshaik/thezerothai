package notifications

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	notificationsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1"
)

// communityA is a 19-digit community id (the same Snowflake shape as a post id).
const communityA = "1987654321098765432"

var communityTypes = []Type{
	TypeCommunityBanned, TypeCommunityUnbanned, TypeCommunityModeratorAdded, TypeCommunityModeratorRemoved,
	TypeCommunityRemoved, TypeCommunityOwner, TypeCommunityJoinApproved,
}

func communityEvent(t Type) Event {
	return Event{Type: t, ActorID: "alice", RecipientIDs: []string{"bob"}, CommunityID: communityA, At: t0}
}

// TestDeliver_CommunityRowsAndPushes: each community type writes one row that names the community (never a post or a
// beacon) under <type>_<community>_<commit millis>, pushes once with ids only, and a redelivery is a duplicate.
func TestDeliver_CommunityRowsAndPushes(t *testing.T) {
	for _, ty := range communityTypes {
		t.Run(string(ty), func(t *testing.T) {
			r := newRig(t, nil)
			r.addDevice("bob", "d1", "tok-1")
			wantID := string(ty) + "_" + communityA + "_" + strconv.FormatInt(t0.UnixMilli(), 10)
			out, err := r.f.Deliver(context.Background(), communityEvent(ty))
			mustNoErr(t, err)
			if out.Created != 1 || out.Pushed != 1 {
				t.Fatalf("outcome = %+v, want one row and one push", out)
			}
			row, ok := r.repo.rows["bob"][wantID]
			if !ok {
				t.Fatalf("rows for bob = %v, want %s", r.repo.rows["bob"], wantID)
			}
			if row.CommunityID != communityA || row.PostID != "" || row.BeaconID != "" || row.Type != ty || row.Actor.UserID != "alice" {
				t.Errorf("row = %+v", row)
			}
			if got, want := r.sender.sent[0].Push, (Push{Type: ty, NotificationID: wantID, CommunityID: communityA, ActorID: "alice"}); got != want {
				t.Errorf("push = %+v, want %+v", got, want)
			}
			out, err = r.f.Deliver(context.Background(), communityEvent(ty))
			mustNoErr(t, err)
			if out.Duplicate != 1 || out.Created != 0 || out.Pushed != 0 {
				t.Errorf("redelivery = %+v, want one duplicate and nothing else", out)
			}
		})
	}
}

// TestDeliver_CommunityBanUnbanBanIsThreeRows: a second ban after an unban is a new change, so a new row and a new push
// (the commit time is in the id), while a redelivery of the first ban stays a duplicate.
func TestDeliver_CommunityBanUnbanBanIsThreeRows(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-1")
	ban := communityEvent(TypeCommunityBanned)
	unban := communityEvent(TypeCommunityUnbanned)
	unban.At = ban.At.Add(time.Minute)
	again := ban
	again.At = ban.At.Add(2 * time.Minute)
	for _, ev := range []Event{ban, unban, ban, again} {
		_, err := r.f.Deliver(context.Background(), ev)
		mustNoErr(t, err)
	}
	if n := len(r.repo.rows["bob"]); n != 3 {
		t.Fatalf("rows = %v, want 3", r.repo.rows["bob"])
	}
	if len(r.sender.sent) != 3 {
		t.Fatalf("pushes = %d, want 3", len(r.sender.sent))
	}
}

// TestDeliver_CommunitySuppressedByBlock: a member who blocked or muted the moderator gets no row and no push.
func TestDeliver_CommunitySuppressedByBlock(t *testing.T) {
	for name, snap := range map[string]graphSnap{
		"blocked": {Blocked: map[string]bool{"alice": true}},
		"muted":   {Muted: map[string]bool{"alice": true}},
	} {
		t.Run(name, func(t *testing.T) {
			r := newRig(t, nil)
			r.addDevice("bob", "d1", "tok-1")
			r.social.snaps["bob"] = snap
			out, err := r.f.Deliver(context.Background(), communityEvent(TypeCommunityBanned))
			mustNoErr(t, err)
			if out.Suppressed != 1 || len(r.repo.rows["bob"]) != 0 || len(r.sender.sent) != 0 {
				t.Errorf("outcome = %+v rows=%v sent=%d, want suppressed", out, r.repo.rows["bob"], len(r.sender.sent))
			}
		})
	}
}

// TestValidateCommunityEvent: a community event without a 19-digit community id can never be delivered; the handler
// acknowledges it and writes nothing.
func TestValidateCommunityEvent(t *testing.T) {
	base := func(ty Type) Event { return Event{Type: ty, ActorID: "alice", RecipientIDs: []string{"bob"}} }
	with := func(e Event, f func(*Event)) Event { f(&e); return e }
	tests := []struct {
		name string
		ev   Event
		want string
	}{
		{"valid", communityEvent(TypeCommunityBanned), ""},
		{"empty id", base(TypeCommunityUnbanned), "invalid_community"},
		{"short id", with(base(TypeCommunityModeratorAdded), func(e *Event) { e.CommunityID = "123" }), "invalid_community"},
		{"post instead of community", with(base(TypeCommunityModeratorRemoved), func(e *Event) { e.PostID = postA }), "invalid_community"},
		{"beacon instead of community", with(base(TypeCommunityBanned), func(e *Event) { e.BeaconID = beaconA }), "invalid_community"},
	}
	for _, tt := range tests {
		if got := validateEvent(tt.ev); got != tt.want {
			t.Errorf("%s: validateEvent = %q, want %q", tt.name, got, tt.want)
		}
	}
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-1")
	w := httptest.NewRecorder()
	r.f.Handler().ServeHTTP(w, envelope(t, []byte(`{"v":1,"type":"community_banned","actorId":"alice","recipientIds":["bob"],"communityId":"12","at":1}`)))
	if w.Code != http.StatusNoContent || len(r.repo.rows) != 0 || len(r.sender.sent) != 0 {
		t.Errorf("code=%d rows=%d sent=%d, want an ack and nothing else", w.Code, len(r.repo.rows), len(r.sender.sent))
	}
}

// TestCommunityPushPayloadAndText: data is type, notificationId, communityId and actorId (no postId); the text is
// generic and names no community and no account. The collapse key is per community.
func TestCommunityPushPayloadAndText(t *testing.T) {
	want := map[Type][2]string{
		TypeCommunityBanned:           {"Banned from a community", "A moderator banned you from a community"},
		TypeCommunityUnbanned:         {"Ban lifted", "You can join a community you were banned from again"},
		TypeCommunityModeratorAdded:   {"You're a moderator", "You were made a moderator of a community"},
		TypeCommunityModeratorRemoved: {"Moderator role removed", "You are no longer a moderator of a community"},
		TypeCommunityRemoved:          {"Removed from a community", "A moderator removed you from a community. You can join again"},
		TypeCommunityOwner:            {"You're the owner", "You are now the owner of a community"},
		TypeCommunityJoinRequest:      {"New join request", "Someone asked to join a private community you moderate"},
		TypeCommunityJoinApproved:     {"Request approved", "You're now a member of a private community"},
	}
	for ty, text := range want {
		m := buildMessage("tok", Push{Type: ty, NotificationID: "n1", CommunityID: communityA, ActorID: "alice", Platform: PlatformAndroid})
		if len(m.Data) != 4 || m.Data["type"] != string(ty) || m.Data["notificationId"] != "n1" || m.Data["communityId"] != communityA || m.Data["actorId"] != "alice" {
			t.Errorf("%s: data = %v, want type, notificationId, communityId, actorId", ty, m.Data)
		}
		if m.Notification.Title != text[0] || m.Notification.Body != text[1] {
			t.Errorf("%s: text = %q / %q, want %q / %q", ty, m.Notification.Title, m.Notification.Body, text[0], text[1])
		}
		if m.Android == nil || m.Android.CollapseKey != "community:"+communityA {
			t.Errorf("%s: android = %+v, want collapse key community:%s", ty, m.Android, communityA)
		}
	}
}

// TestCommunityTypesOnTheWire: the emitter publishes communityId and no post; the listed row maps each type to its own
// enum value and carries community_id; the export keeps the community id; no preference group mutes them.
func TestCommunityTypesOnTheWire(t *testing.T) {
	pub := &fakePublisher{}
	e := NewPubSubEmitter(pub, flagSet{"bob|" + FlagName: true}, nil)
	mustNoErr(t, e.Emit(context.Background(), communityEvent(TypeCommunityModeratorAdded)))
	if len(pub.data) != 1 {
		t.Fatalf("published = %d, want 1", len(pub.data))
	}
	var raw map[string]any
	mustNoErr(t, json.Unmarshal(pub.data[0], &raw))
	if raw["type"] != "community_moderator_added" || raw["communityId"] != communityA || raw["postId"] != nil || raw["beaconId"] != nil {
		t.Errorf("wire = %v", raw)
	}
	enums := map[Type]notificationsv1.NotificationType{
		TypeCommunityBanned:           notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_BANNED,
		TypeCommunityUnbanned:         notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_UNBANNED,
		TypeCommunityModeratorAdded:   notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED,
		TypeCommunityModeratorRemoved: notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED,
		TypeCommunityRemoved:          notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_REMOVED,
		TypeCommunityOwner:            notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_OWNER,
		TypeCommunityJoinRequest:      notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST,
		TypeCommunityJoinApproved:     notificationsv1.NotificationType_NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED,
	}
	for ty, want := range enums {
		p := ToProto(Notification{ID: "n1", Type: ty, ActorIDs: []string{"alice"}, CommunityID: communityA, CreatedAt: t0})
		if p.GetType() != want || p.GetCommunityId() != communityA || p.GetPostId() != "" {
			t.Errorf("%s: proto = %v", ty, p)
		}
		// A change to your own standing is always pushed; community activity is the communities group (P1-9).
		wantGroup := Group("")
		if ty == TypeCommunityJoinRequest || ty == TypeCommunityJoinApproved {
			wantGroup = GroupCommunities
		}
		if g := GroupOf(ty); g != wantGroup {
			t.Errorf("%s: group = %q, want %q", ty, g, wantGroup)
		}
		if !ty.directSocial() || ty.ActorKeyedID() {
			t.Errorf("%s: directSocial=%v actorKeyed=%v, want direct and not actor-keyed", ty, ty.directSocial(), ty.ActorKeyedID())
		}
	}
	if got := exportRow(notificationDoc{Type: string(TypeCommunityBanned), CommunityID: communityA}); got.CommunityID != communityA {
		t.Errorf("export = %+v", got)
	}
	if strings.Contains(string(pub.data[0]), "name") {
		t.Errorf("wire event carries a name: %s", pub.data[0])
	}
}

// TestDeliver_JoinRequestIsOneRowPerCommunityHour: a burst of join requests to one community inside an hour is one row and
// one push for each moderator (the hour is in the row id); the next hour is a new row.
func TestDeliver_JoinRequestIsOneRowPerCommunityHour(t *testing.T) {
	r := newRig(t, nil)
	r.addDevice("bob", "d1", "tok-1")
	ev := communityEvent(TypeCommunityJoinRequest)
	out, err := r.f.Deliver(context.Background(), ev)
	mustNoErr(t, err)
	if out.Created != 1 || out.Pushed != 1 {
		t.Fatalf("first = %+v, want one row and one push", out)
	}
	if _, ok := r.repo.rows["bob"][string(TypeCommunityJoinRequest)+"_"+communityA+"_"+t0.UTC().Format("2006010215")]; !ok {
		t.Fatalf("rows = %v, want the hour-bucketed id", r.repo.rows)
	}
	ev.ActorID, ev.At = "carol", t0.Add(time.Minute)
	if out, err = r.f.Deliver(context.Background(), ev); err != nil || out.Created != 0 || out.Pushed != 0 {
		t.Fatalf("same hour = %+v, %v, want nothing new", out, err)
	}
	ev.At = t0.Add(time.Hour)
	if out, err = r.f.Deliver(context.Background(), ev); err != nil || out.Created != 1 {
		t.Fatalf("next hour = %+v, %v, want a new row", out, err)
	}
}
