package messaging

import (
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func organizeRig(t *testing.T) *groupRig {
	t.Helper()
	return newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On}, flags.Spec{Name: InboxOrganizeFlagName, Mode: flags.On})
}

func chatReq(gid string) *messagingv1.UpdateChatSettingsRequest {
	return &messagingv1.UpdateChatSettingsRequest{IdempotencyKey: groupKey(), GroupId: gid}
}

func (r *groupRig) settings(t *testing.T, uid string, req *messagingv1.UpdateChatSettingsRequest) *messagingv1.ChatSettings {
	t.Helper()
	resp, err := r.svc.UpdateChatSettings(verifiedCtx(), uid, req)
	if err != nil {
		t.Fatalf("UpdateChatSettings: %v", err)
	}
	return resp.GetSettings()
}

// What a request may ask for, before anything is read.
func TestChatSettingsOf(t *testing.T) {
	now := time.Date(2026, 12, 10, 12, 0, 0, 0, time.UTC)
	yes, no := ptr(true), ptr(false)
	for name, tc := range map[string]struct {
		req   *messagingv1.UpdateChatSettingsRequest
		field string // VALIDATION, or ""
		until time.Time
	}{
		"nothing":         {&messagingv1.UpdateChatSettingsRequest{}, "pinned", time.Time{}},
		"pin and archive": {&messagingv1.UpdateChatSettingsRequest{Pinned: yes, Archived: yes}, "archived", time.Time{}},
		"unknown mute":    {&messagingv1.UpdateChatSettingsRequest{Mute: 9}, "mute", time.Time{}},
		"unpin, archive":  {&messagingv1.UpdateChatSettingsRequest{Pinned: no, Archived: yes}, "", time.Time{}},
		"8 hours":         {&messagingv1.UpdateChatSettingsRequest{Mute: messagingv1.ChatMute_CHAT_MUTE_8_HOURS}, "", now.Add(8 * time.Hour)},
		"1 week":          {&messagingv1.UpdateChatSettingsRequest{Mute: messagingv1.ChatMute_CHAT_MUTE_1_WEEK}, "", now.AddDate(0, 0, 7)},
		"always":          {&messagingv1.UpdateChatSettingsRequest{Mute: messagingv1.ChatMute_CHAT_MUTE_ALWAYS}, "", mutedAlways},
	} {
		t.Run(name, func(t *testing.T) {
			got, err := chatSettingsOf(tc.req, now)
			if tc.field != "" {
				wantField(t, err, tc.field)
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if !tc.until.IsZero() && (got.MuteUntil == nil || !got.MuteUntil.Equal(tc.until)) {
				t.Fatalf("until = %v, want %v", got.MuteUntil, tc.until)
			}
		})
	}
	if c, err := chatSettingsOf(&messagingv1.UpdateChatSettingsRequest{Pinned: yes}, now); err != nil || c.Archived == nil || *c.Archived {
		t.Errorf("a pin does not take the chat out of the archive: %+v, %v", c, err)
	}
	if c, err := chatSettingsOf(&messagingv1.UpdateChatSettingsRequest{Archived: yes}, now); err != nil || c.Pinned == nil || *c.Pinned {
		t.Errorf("archiving does not unpin: %+v, %v", c, err)
	}
}

// Off for the caller: FEATURE_DISABLED naming the flag, the archive too, and the lists carry nothing.
func TestInboxOrganize_Off(t *testing.T) {
	r := newGroupRig(t)
	gid := r.create(t, bob).GetId()
	req := chatReq(gid)
	req.Pinned = ptr(true)
	_, err := r.svc.UpdateChatSettings(verifiedCtx(), alice, req)
	wantFeatureDisabled(t, err, InboxOrganizeFlagName)
	_, err = r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{ArchivedOnly: true})
	wantFeatureDisabled(t, err, InboxOrganizeFlagName)
	_, err = r.svc.ListConversations(verifiedCtx(), alice, &messagingv1.ListConversationsRequest{Folder: messagingv1.Folder_FOLDER_ARCHIVED})
	wantFeatureDisabled(t, err, InboxOrganizeFlagName)
	list, err := r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{})
	if err != nil || list.GetGroups()[0].Settings != nil {
		t.Errorf("settings with the flag off: %v, %v", list, err)
	}
	// A timed mute from before the flag went off does not hold back alerts.
	g := r.groups.groups[gid]
	g.MutedUntil = map[string]time.Time{bob: r.now.Add(time.Hour)}
	r.groups.groups[gid] = g
	r.events.got = nil
	r.send(t, alice, gid, "hello")
	if len(r.events.got) != 1 {
		t.Errorf("pushed %d, want 1", len(r.events.got))
	}
}

func TestUpdateChatSettings_Refusals(t *testing.T) {
	r := organizeRig(t)
	gid := r.create(t, bob).GetId()
	for name, tc := range map[string]struct {
		mut   func(*messagingv1.UpdateChatSettingsRequest)
		field string
	}{
		"key":      {func(q *messagingv1.UpdateChatSettingsRequest) { q.IdempotencyKey = "x" }, "idempotency_key"},
		"neither":  {func(q *messagingv1.UpdateChatSettingsRequest) { q.GroupId = "" }, "conversation_id"},
		"both":     {func(q *messagingv1.UpdateChatSettingsRequest) { q.ConversationId = gid }, "conversation_id"},
		"bad id":   {func(q *messagingv1.UpdateChatSettingsRequest) { q.GroupId, q.ConversationId = "", "x" }, "conversation_id"},
		"bad gid":  {func(q *messagingv1.UpdateChatSettingsRequest) { q.GroupId = "x" }, "group_id"},
		"no field": {func(q *messagingv1.UpdateChatSettingsRequest) { q.Pinned = nil }, "pinned"},
	} {
		t.Run(name, func(t *testing.T) {
			req := chatReq(gid)
			req.Pinned = ptr(true)
			tc.mut(req)
			_, err := r.svc.UpdateChatSettings(verifiedCtx(), alice, req)
			wantField(t, err, tc.field)
		})
	}
	req := chatReq(gid)
	req.Pinned = ptr(true)
	_, err := r.svc.UpdateChatSettings(verifiedCtx(), gDan, req)
	wantGroupCode(t, err, connect.CodeNotFound)
	if r.groups.groups[gid].PinnedBy != nil {
		t.Error("a refused change was written")
	}
}

// Pinned, archived and muted are the caller's own: nobody else sees them, no line, no nudge, no reorder. Leaving drops them.
func TestGroupChatSettings_OwnOnly(t *testing.T) {
	r := organizeRig(t)
	gid := r.create(t, bob, gCarol).GetId()
	before, synced := r.groups.groups[gid].UpdatedAt, len(r.events.synced)
	pin := chatReq(gid)
	pin.Pinned, pin.Mute = ptr(true), messagingv1.ChatMute_CHAT_MUTE_8_HOURS
	got := r.settings(t, bob, pin)
	if !got.GetPinned() || got.GetArchived() || !got.GetMuted() || !got.GetMutedUntil().AsTime().Equal(r.now.Add(8*time.Hour)) {
		t.Fatalf("settings = %v", got)
	}
	writes := r.groups.writes
	r.settings(t, bob, pin)
	if r.groups.writes != writes {
		t.Error("the same settings again were written")
	}
	if g := r.groups.groups[gid]; !g.UpdatedAt.Equal(before) || g.Last.Event != groupEvCreated || len(r.events.synced) != synced {
		t.Error("the setting touched the group")
	}
	other, err := r.svc.GetGroup(verifiedCtx(), alice, &messagingv1.GetGroupRequest{GroupId: gid})
	if err != nil || other.GetGroup().GetCallerMuted() || other.GetGroup().GetSettings().GetPinned() || other.GetGroup().GetSettings() == nil {
		t.Errorf("alice sees %v, %v", other.GetGroup().GetSettings(), err)
	}
	arch := chatReq(gid)
	arch.Archived = ptr(true)
	if got := r.settings(t, bob, arch); got.GetPinned() || !got.GetArchived() || !got.GetMuted() {
		t.Fatalf("archived = %v, want unpinned and still muted", got)
	}
	if _, err := r.svc.RemoveGroupMember(verifiedCtx(), bob, &messagingv1.RemoveGroupMemberRequest{IdempotencyKey: groupKey(), GroupId: gid, UserId: bob}); err != nil {
		t.Fatal(err)
	}
	if g := r.groups.groups[gid]; len(g.PinnedBy)+len(g.ArchivedBy)+len(g.MutedUntil) != 0 {
		t.Errorf("left behind: %v %v %v", g.PinnedBy, g.ArchivedBy, g.MutedUntil)
	}
}

// A timed mute holds the alert back and sends the silent nudge until it ends by itself; the unread count grows meanwhile.
// "Always" is the mute an older app sets and shows, and either way out ends both.
func TestGroupChatSettings_Mute(t *testing.T) {
	r := organizeRig(t)
	gid := r.create(t, bob, gCarol).GetId()
	pushed := func() (loud, silent []string) {
		r.events.got, r.events.synced = nil, nil
		r.send(t, alice, gid, "hello")
		for _, e := range r.events.got {
			loud = append(loud, e.RecipientUIDs...)
		}
		for _, e := range r.events.synced {
			silent = append(silent, e.RecipientUIDs...)
		}
		return loud, silent
	}
	req := chatReq(gid)
	req.Mute = messagingv1.ChatMute_CHAT_MUTE_1_WEEK
	r.settings(t, bob, req)
	if loud, silent := pushed(); !slices.Equal(loud, []string{gCarol}) || !slices.Equal(silent, []string{bob}) {
		t.Errorf("muted for a week: loud %v, silent %v", loud, silent)
	}
	if r.groups.groups[gid].Unread[bob] != 1 {
		t.Error("the unread count did not grow")
	}
	r.now = r.now.AddDate(0, 0, 7)
	if loud, _ := pushed(); !slices.Equal(loud, []string{bob, gCarol}) {
		t.Errorf("after a week: %v", loud)
	}
	got, _ := r.svc.GetGroup(verifiedCtx(), bob, &messagingv1.GetGroupRequest{GroupId: gid})
	if got.GetGroup().GetCallerMuted() || got.GetGroup().GetSettings().GetMuted() {
		t.Error("an ended mute still shows")
	}

	req = chatReq(gid)
	req.Mute = messagingv1.ChatMute_CHAT_MUTE_ALWAYS
	if s := r.settings(t, bob, req); !s.GetMuted() || s.GetMutedUntil() != nil {
		t.Errorf("always = %v", s)
	}
	if g := r.groups.groups[gid]; !slices.Equal(g.Muted, []string{bob}) || len(g.MutedUntil) != 0 {
		t.Errorf("stored %v %v", g.Muted, g.MutedUntil)
	}
	req = chatReq(gid)
	req.Mute = messagingv1.ChatMute_CHAT_MUTE_8_HOURS
	r.settings(t, bob, req)
	old := settingsReq(gid)
	old.Muted = ptr(false)
	resp, err := r.svc.UpdateGroupSettings(verifiedCtx(), bob, old)
	if err != nil || resp.GetGroup().GetCallerMuted() || len(r.groups.groups[gid].MutedUntil) != 0 {
		t.Errorf("an older app could not end the mute: %v, %v", resp, err)
	}
}

// A new message brings the group back from the archive, for its sender and for everyone who did not mute it.
func TestGroupChatSettings_ArchiveComesBack(t *testing.T) {
	r := organizeRig(t)
	gid := r.create(t, bob, gCarol).GetId()
	for _, u := range []string{alice, bob, gCarol} {
		req := chatReq(gid)
		req.Archived = ptr(true)
		if u == bob {
			req.Mute = messagingv1.ChatMute_CHAT_MUTE_ALWAYS
		}
		r.settings(t, u, req)
	}
	list, err := r.svc.ListGroups(verifiedCtx(), gCarol, &messagingv1.ListGroupsRequest{})
	if err != nil || list.GetArchivedCount() != 1 || !list.GetGroups()[0].GetSettings().GetArchived() {
		t.Fatalf("carol's list = %v, %v", list, err)
	}
	only, err := r.svc.ListGroups(verifiedCtx(), gCarol, &messagingv1.ListGroupsRequest{ArchivedOnly: true})
	if err != nil || len(only.GetGroups()) != 1 || only.GetNextPageToken() != "" {
		t.Fatalf("carol's archive = %v, %v", only, err)
	}
	r.send(t, alice, gid, "hello")
	if by := r.groups.groups[gid].ArchivedBy; !slices.Equal(by, []string{bob}) {
		t.Errorf("still archived by %v, want bob, who muted it", by)
	}
	r.send(t, bob, gid, "hi")
	if by := r.groups.groups[gid].ArchivedBy; len(by) != 0 {
		t.Errorf("still archived by %v after bob wrote", by)
	}
}

// Five pins, groups and conversations together; a pinned group off the first page is listed beside it.
func TestPinnedChats_LimitAndList(t *testing.T) {
	r := organizeRig(t)
	var gids []string
	for range MaxPinnedChats + 1 {
		r.now = r.now.Add(time.Second)
		gids = append(gids, r.create(t, bob).GetId())
	}
	pin := func(gid string) error {
		req := chatReq(gid)
		req.Pinned = ptr(true)
		_, err := r.svc.UpdateChatSettings(verifiedCtx(), alice, req)
		return err
	}
	for _, gid := range gids[:MaxPinnedChats] {
		if err := pin(gid); err != nil {
			t.Fatal(err)
		}
	}
	wantGroupCode(t, pin(gids[MaxPinnedChats]), connect.CodeFailedPrecondition)
	if err := pin(gids[0]); err != nil {
		t.Errorf("pinning a pinned chat again: %v", err)
	}
	list, err := r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{PageSize: 2})
	if err != nil || len(list.GetGroups()) != 2 {
		t.Fatal(list, err)
	}
	var off []string
	for _, g := range list.GetPinned() {
		off = append(off, g.GetId())
	}
	if want := []string{gids[3], gids[2], gids[1], gids[0]}; !slices.Equal(off, want) {
		t.Errorf("pinned off the page = %v, want %v", off, want)
	}
	next, err := r.svc.ListGroups(verifiedCtx(), alice, &messagingv1.ListGroupsRequest{PageSize: 2, PageToken: list.GetNextPageToken()})
	if err != nil || len(next.GetPinned()) != 0 {
		t.Errorf("a later page repeats the pinned: %v, %v", next, err)
	}
	// A pinned conversation counts too.
	repo := r.svc.d.Repo.(*fakeRepo)
	repo.entries = map[string][]EntryRow{entryKey(alice, dmInboxCollection): {{ID: "x", EntryDoc: EntryDoc{PinnedAt: r.now}}}}
	unpin := chatReq(gids[0])
	unpin.Pinned = ptr(false)
	r.settings(t, alice, unpin)
	wantGroupCode(t, pin(gids[5]), connect.CodeFailedPrecondition)
}
