package notifications

import (
	"context"
	"testing"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	notificationsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1"
)

func TestQuietHours_Active(t *testing.T) {
	night := QuietHours{Enabled: true, StartMinute: 22 * 60, EndMinute: 7 * 60, Zone: "Asia/Kolkata"} // crosses midnight
	lunch := QuietHours{Enabled: true, StartMinute: 13 * 60, EndMinute: 14 * 60, Zone: "Europe/London"}
	ist := time.FixedZone("IST", 5*3600+30*60)
	tests := []struct {
		name string
		q    QuietHours
		at   time.Time
		want bool
	}{
		{"23:00 IST is quiet", night, time.Date(2026, 12, 17, 23, 0, 0, 0, ist), true},
		{"06:59 IST is quiet", night, time.Date(2026, 12, 17, 6, 59, 0, 0, ist), true},
		{"07:00 IST is not (end exclusive)", night, time.Date(2026, 12, 17, 7, 0, 0, 0, ist), false},
		{"22:00 IST is quiet (start inclusive)", night, time.Date(2026, 12, 17, 22, 0, 0, 0, ist), true},
		{"18:00 IST is not", night, time.Date(2026, 12, 17, 18, 0, 0, 0, ist), false},
		{"the zone, not UTC, decides: 13:30 London in winter", lunch, time.Date(2026, 12, 17, 13, 30, 0, 0, time.UTC), true},
		{"13:30 UTC in London summer time is 14:30", lunch, time.Date(2026, 7, 17, 13, 30, 0, 0, time.UTC), false},
		{"disabled", QuietHours{StartMinute: 0, EndMinute: 1439, Zone: "UTC"}, t0, false},
		{"unknown zone fails open", QuietHours{Enabled: true, StartMinute: 0, EndMinute: 1439, Zone: "Mars/Olympus"}, t0, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := tt.q.Active(tt.at); got != tt.want {
				t.Errorf("Active = %v, want %v", got, tt.want)
			}
		})
	}
}

// A fixed offset zone shifts the window like the IANA zone with the same offset.
func TestQuietHours_FixedOffset(t *testing.T) {
	at := time.Date(2026, 12, 17, 17, 0, 0, 0, time.UTC) // 22:30 in UTC+05:30
	q := QuietHours{Enabled: true, StartMinute: 22 * 60, EndMinute: 7 * 60, Zone: "UTC+05:30"}
	ist := q
	ist.Zone = "Asia/Kolkata"
	if !q.Active(at) || !ist.Active(at) {
		t.Errorf("22:30 local: fixed %v, IANA %v, want both quiet", q.Active(at), ist.Active(at))
	}
	if q.Active(at.Add(-time.Hour)) {
		t.Error("21:30 local is quiet")
	}
	west := QuietHours{Enabled: true, StartMinute: 22 * 60, EndMinute: 7 * 60, Zone: "UTC-03:00"}
	if !west.Active(time.Date(2026, 12, 17, 2, 0, 0, 0, time.UTC)) { // 23:00 in UTC-03:00
		t.Error("23:00 in UTC-03:00 is not quiet")
	}
}

func TestQuietHours_Validate(t *testing.T) {
	for _, tt := range []struct {
		q    QuietHours
		want bool
	}{
		{QuietHours{}, true},
		{QuietHours{Enabled: true, StartMinute: 1320, EndMinute: 420, Zone: "Asia/Kolkata"}, true},
		{QuietHours{Enabled: true, StartMinute: 600, EndMinute: 600, Zone: "UTC"}, false},
		{QuietHours{Enabled: true, StartMinute: -1, EndMinute: 600, Zone: "UTC"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 1440, Zone: "UTC"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "Not/AZone"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "Local"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC+05:30"}, true},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC-03:00"}, true},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC+14:00"}, true},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC+14:30"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC+5:30"}, false},
		{QuietHours{Enabled: true, StartMinute: 0, EndMinute: 60, Zone: "UTC+05:60"}, false},
	} {
		if _, ok := tt.q.Validate(); ok != tt.want {
			t.Errorf("Validate(%+v) = %v, want %v", tt.q, ok, tt.want)
		}
	}
}

// TestPushAllowed_HeldAndSilent: quiet hours and a pause hold every visible push, never a silent sync nudge, and the
// group switches still apply outside them.
func TestPushAllowed_HeldAndSilent(t *testing.T) {
	quiet := DefaultPrefs()
	quiet.Quiet = QuietHours{Enabled: true, StartMinute: 0, EndMinute: 1439, Zone: "UTC"}
	paused := DefaultPrefs()
	paused.PausedUntil = t0.Add(time.Hour)
	for _, p := range []Prefs{quiet, paused} {
		for _, ty := range []Type{TypeFollow, TypeReply, TypeMessage, TypeGroupMessage, TypeBeaconCancelled, TypeCommunityBanned} {
			if p.PushAllowed(ty, t0) {
				t.Errorf("%s allowed while held (%+v)", ty, p)
			}
		}
		for _, ty := range []Type{TypeMessageSync, TypeMessageRead, TypeGroupSync} {
			if !p.PushAllowed(ty, t0) {
				t.Errorf("silent %s held", ty)
			}
		}
	}
	if !paused.PushAllowed(TypeFollow, t0.Add(2*time.Hour)) {
		t.Error("an expired pause still holds")
	}
	if GroupOf(TypeBeaconUpdated) != GroupPlans {
		t.Error("beacon_updated must follow the Plans switch")
	}
	communitiesOff := DefaultPrefs()
	communitiesOff.Communities = false
	if communitiesOff.PushAllowed(TypeCommunityJoinRequest, t0) || !communitiesOff.PushAllowed(TypeCommunityBanned, t0) {
		t.Error("communities off must hold join requests and never a change to your own standing")
	}
}

// TestDeliver_QuietHoursHoldThePushNotTheRow: the row and the badge are written; only the push waits (it is not
// re-sent later: the in-app list is the source of truth).
func TestDeliver_QuietHoursHoldThePushNotTheRow(t *testing.T) {
	repo := newFakePrefsRepo()
	p := DefaultPrefs()
	p.Quiet = QuietHours{Enabled: true, StartMinute: 12 * 60, EndMinute: 13 * 60, Zone: "UTC"} // t0 is 12:30 UTC
	repo.docs["bob"] = p
	r := prefsRig(t, prefsFlagsOn("alice", "bob"), repo)
	r.addDevice("bob", "d1", "tok-1")
	out, err := r.f.Deliver(context.Background(), Event{Type: TypeReply, ActorID: "alice", RecipientIDs: []string{"bob"}, PostID: postA, At: t0})
	mustNoErr(t, err)
	if out.Created != 1 || out.Pushed != 0 || out.PrefSuppressed != 1 {
		t.Fatalf("outcome = %+v", out)
	}
	out, err = r.f.Deliver(context.Background(), Event{Type: TypeMessageSync, ActorID: "alice", RecipientIDs: []string{"bob"}, ConversationID: convA, At: t0})
	mustNoErr(t, err)
	if out.Pushed != 1 {
		t.Fatalf("a silent sync nudge was held: %+v", out)
	}
}

// TestPrefsStore_UpdateMergesLaterFields: an older client (no communities, quiet hours or pause in the request) never
// clears them; a current client sets them; a pause in the past clears; validation refuses bad values before any write.
func TestPrefsStore_UpdateMergesLaterFields(t *testing.T) {
	ctx := context.Background()
	repo := newFakePrefsRepo()
	s := NewPrefsStore(repo, newDirectory("me"))
	s.now = func() time.Time { return t0 }
	night := QuietHours{Enabled: true, StartMinute: 1320, EndMinute: 420, Zone: "Asia/Kolkata"}
	set := DefaultPrefs()
	set.Communities, set.Quiet, set.PausedUntil = false, night, t0.Add(time.Hour)
	got, err := s.UpdatePrefs(ctx, "me", goodKey, upd(set))
	mustNoErr(t, err)
	if got != set {
		t.Fatalf("set = %+v, want %+v", got, set)
	}
	old := PrefsUpdate{Prefs: pr(true, true, false, true, true)} // an older client: likes off, nothing else known
	got, err = s.UpdatePrefs(ctx, "me", goodKey, old)
	mustNoErr(t, err)
	if got.LikesReposts || got.Communities || got.Quiet != night || !got.PausedUntil.Equal(set.PausedUntil) {
		t.Fatalf("older client update = %+v, want the later fields kept", got)
	}
	clear := upd(got)
	clear.PausedUntil = t0.Add(-time.Minute)
	clear.Quiet = QuietHours{}
	got, err = s.UpdatePrefs(ctx, "me", goodKey, clear)
	mustNoErr(t, err)
	if !got.PausedUntil.IsZero() || got.Quiet.Enabled {
		t.Fatalf("clear = %+v", got)
	}
	writes := repo.writes
	bad := upd(DefaultPrefs())
	bad.Quiet = QuietHours{Enabled: true, StartMinute: 60, EndMinute: 60, Zone: "UTC"}
	if _, err := s.UpdatePrefs(ctx, "me", goodKey, bad); wantAPI(t, err).Metadata["field"] != "quiet_hours" {
		t.Errorf("bad quiet hours: %v", err)
	}
	bad = upd(DefaultPrefs())
	bad.PausedUntil = t0.Add(MaxPause + time.Hour)
	if _, err := s.UpdatePrefs(ctx, "me", goodKey, bad); wantAPI(t, err).Metadata["field"] != "paused_until" {
		t.Errorf("pause too long: %v", err)
	}
	if repo.writes != writes {
		t.Error("a refused update wrote")
	}
}

// TestServer_PrefsLaterFieldsOnTheWire: the response always carries communities_push and quiet_hours, and paused_until
// only while in the future; a request without them is an older client.
func TestServer_PrefsLaterFieldsOnTheWire(t *testing.T) {
	repo := newFakePrefsRepo()
	s := prefsServer(prefFlags(map[string][]string{"me": {FlagName, PrefsFlagName}}), repo)
	got, err := s.GetNotificationPrefs(authedCtx("me"), connect.NewRequest(&notificationsv1.GetNotificationPrefsRequest{}))
	mustNoErr(t, err)
	if m := got.Msg.GetPrefs(); m.CommunitiesPush == nil || !m.GetCommunitiesPush() || m.GetQuietHours() == nil || m.GetPausedUntil() != nil {
		t.Fatalf("defaults on the wire = %v", m)
	}
	until := time.Now().Add(time.Hour).UTC()
	upd, err := s.UpdateNotificationPrefs(authedCtx("me"), connect.NewRequest(&notificationsv1.UpdateNotificationPrefsRequest{
		IdempotencyKey: goodKey, Prefs: &notificationsv1.NotificationPrefs{
			PlansPush: true, MentionsRepliesPush: true, LikesRepostsPush: true, FollowersPush: true, MessagesPush: true,
			CommunitiesPush: proto.Bool(false),
			QuietHours:      &notificationsv1.QuietHours{Enabled: true, StartMinute: 1320, EndMinute: 420, TimeZone: "Asia/Kolkata"},
			PausedUntil:     timestamppb.New(until),
		},
	}))
	mustNoErr(t, err)
	m := upd.Msg.GetPrefs()
	if m.GetCommunitiesPush() || m.GetQuietHours().GetStartMinute() != 1320 || m.GetQuietHours().GetTimeZone() != "Asia/Kolkata" || m.GetPausedUntil().AsTime().Unix() != until.Unix() {
		t.Fatalf("update response = %v", m)
	}
	if u := PrefsFromProto(&notificationsv1.NotificationPrefs{PlansPush: true}); u.HasCommunities || u.HasQuiet || u.HasPause || !u.Communities {
		t.Errorf("older client request = %+v", u)
	}
}

func TestExportSettings_LaterFields(t *testing.T) {
	until := time.Date(2026, 12, 20, 8, 0, 0, 0, time.UTC)
	got := exportSettings(Prefs{Communities: true, Quiet: QuietHours{Enabled: true, StartMinute: 1320, EndMinute: 420, Zone: "Asia/Kolkata"}, PausedUntil: until})
	if len(got.PushEnabled) != len(Groups) || !got.PushEnabled["communities"] {
		t.Errorf("pushEnabled = %v", got.PushEnabled)
	}
	if got.QuietHours == nil || got.QuietHours.StartMinute != 1320 || got.QuietHours.EndMinute != 420 || got.QuietHours.TimeZone != "Asia/Kolkata" {
		t.Errorf("quietHours = %+v", got.QuietHours)
	}
	if got.PausedUntil == nil || !got.PausedUntil.Equal(until) {
		t.Errorf("pausedUntil = %v", got.PausedUntil)
	}
	if off := exportSettings(Prefs{}); off.QuietHours != nil || off.PausedUntil != nil {
		t.Errorf("unset later fields exported: %+v", off)
	}
}
