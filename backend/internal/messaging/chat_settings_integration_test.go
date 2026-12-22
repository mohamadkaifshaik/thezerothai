//go:build integration

package messaging

import (
	"testing"
	"time"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// organizeIT is newIT with "inbox_organize" on, and a page of one row at a time.
func organizeIT(t *testing.T) *itEnv {
	t.Helper()
	return newIT(t, func(e *itEnv) {
		e.reg = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: InboxOrganizeFlagName, Mode: flags.On})
		e.addUser(gCarol, "carol", false)
	})
}

func (e *itEnv) organize(uid, convID string, n int, set func(*messagingv1.UpdateChatSettingsRequest)) *messagingv1.ChatSettings {
	e.t.Helper()
	req := &messagingv1.UpdateChatSettingsRequest{IdempotencyKey: skey(n), ConversationId: convID}
	set(req)
	resp, err := e.svc.UpdateChatSettings(verifiedCtx(), uid, req)
	if err != nil {
		e.t.Fatalf("UpdateChatSettings: %v", err)
	}
	return resp.GetSettings()
}

func (e *itEnv) folderPage(uid string, folder messagingv1.Folder, size int32, page, since string) *messagingv1.ListConversationsResponse {
	e.t.Helper()
	resp, err := e.svc.ListConversations(verifiedCtx(), uid, &messagingv1.ListConversationsRequest{Folder: folder, PageSize: size, PageToken: page, SinceToken: since})
	if err != nil {
		e.t.Fatalf("ListConversations: %v", err)
	}
	return resp
}

const archive = messagingv1.Folder_FOLDER_ARCHIVED

func pinIt(q *messagingv1.UpdateChatSettingsRequest)     { q.Pinned = ptr(true) }
func archiveIt(q *messagingv1.UpdateChatSettingsRequest) { q.Archived = ptr(true) }

// A pinned conversation off the first page is listed beside it, an archived one in its own folder; both reach another
// device's since refresh, and neither the other person's entry nor their list knows.
func TestChatSettings_PagesAndSync_Firestore(t *testing.T) {
	e := organizeIT(t)
	e.mutual(alice, bob)
	withBob := e.must(alice, toUser(skey(1), bob, "hi bob")).GetConversation().GetId()
	e.tick(time.Minute)
	e.mutual(alice, gCarol)
	withCarol := e.must(alice, toUser(skey(2), gCarol, "hi carol")).GetConversation().GetId()
	e.tick(time.Minute)
	other := e.folderPage(alice, inbox, 20, "", "") // another device, before the change
	e.tick(time.Minute)

	if s := e.organize(alice, withBob, 3, pinIt); !s.GetPinned() {
		t.Fatalf("settings = %v", s)
	}
	first := e.folderPage(alice, inbox, 1, "", "")
	if len(first.GetConversations()) != 1 || first.GetConversations()[0].GetId() != withCarol || len(first.GetPinned()) != 1 || first.GetPinned()[0].GetId() != withBob || !first.GetPinned()[0].GetSettings().GetPinned() {
		t.Fatalf("first page = %v", first)
	}
	if next := e.folderPage(alice, inbox, 1, first.GetNextPageToken(), ""); next.GetConversations()[0].GetId() != withBob || len(next.GetPinned()) != 0 {
		t.Fatalf("second page = %v", next)
	}
	synced := e.folderPage(alice, inbox, 20, "", other.GetSinceToken())
	if len(synced.GetConversations()) != 1 || !synced.GetConversations()[0].GetSettings().GetPinned() {
		t.Fatalf("the other device got %v", synced.GetConversations())
	}

	e.tick(time.Minute)
	e.organize(alice, withBob, 4, archiveIt)
	e.tick(time.Minute)
	e.organize(alice, withCarol, 5, archiveIt)
	page := e.folderPage(alice, archive, 1, "", "")
	if len(page.GetConversations()) != 1 || page.GetConversations()[0].GetId() != withCarol || page.GetSinceToken() != "" || page.GetNextPageToken() == "" {
		t.Fatalf("archive = %v", page)
	}
	page = e.folderPage(alice, archive, 1, page.GetNextPageToken(), "")
	if s := page.GetConversations()[0].GetSettings(); page.GetConversations()[0].GetId() != withBob || !s.GetArchived() || s.GetPinned() {
		t.Fatalf("archive, second page = %v", page)
	}
	if got := e.folderPage(alice, inbox, 20, "", ""); got.GetArchivedCount() != 2 || !got.GetConversations()[0].GetSettings().GetArchived() {
		t.Fatalf("inbox = %v", got)
	}
	_, err := e.svc.ListConversations(verifiedCtx(), alice, &messagingv1.ListConversationsRequest{Folder: inbox, PageToken: e.folderPage(alice, archive, 1, "", "").GetNextPageToken()})
	wantField(t, err, "page_token")
	if s := e.folderPage(bob, inbox, 20, "", "").GetConversations()[0].GetSettings(); s.GetPinned() || s.GetArchived() || s.GetMuted() {
		t.Fatalf("bob sees %v", s)
	}
}

// A message brings the chat back from the archive, except for someone who muted it: they get the silent nudge and the
// unread count. The mute ends by itself, and a chat deleted for me is forgotten with its settings.
func TestChatSettings_MuteAndArchive_Firestore(t *testing.T) {
	e := organizeIT(t)
	e.mutual(alice, bob)
	convID := e.must(alice, toUser(skey(1), bob, "hi")).GetConversation().GetId()
	e.tick(time.Minute)
	s := e.organize(bob, convID, 2, func(q *messagingv1.UpdateChatSettingsRequest) {
		archiveIt(q)
		q.Mute = messagingv1.ChatMute_CHAT_MUTE_8_HOURS
	})
	if !s.GetArchived() || !s.GetMutedUntil().AsTime().Equal(wireTime(e.now().Add(8*time.Hour))) {
		t.Fatalf("settings = %v", s)
	}
	e.organize(alice, convID, 3, archiveIt)
	pushes := len(e.events.got)
	e.tick(time.Minute)
	e.must(alice, toConv(skey(4), convID, "are you there"))
	bobs, _ := e.entry(bob, dmInboxCollection, convID)
	if bobs.ArchivedAt.IsZero() || bobs.UnreadCount != 2 || bobs.MutedUntil.IsZero() {
		t.Errorf("bob's entry = %+v", bobs)
	}
	if alices, _ := e.entry(alice, dmInboxCollection, convID); !alices.ArchivedAt.IsZero() {
		t.Error("alice wrote in it and it is still in her archive")
	}
	if last := e.events.synced[len(e.events.synced)-1]; len(e.events.got) != pushes || len(last.RecipientUIDs) != 1 || last.RecipientUIDs[0] != bob {
		t.Errorf("pushes %d -> %d, nudged %v", pushes, len(e.events.got), last.RecipientUIDs)
	}
	header, err := e.svc.ListMessages(verifiedCtx(), bob, &messagingv1.ListMessagesRequest{ConversationId: convID})
	if err != nil || !header.GetConversation().GetSettings().GetMuted() {
		t.Errorf("the thread header = %v, %v", header.GetConversation().GetSettings(), err)
	}

	e.tick(8 * time.Hour)
	e.must(alice, toConv(skey(5), convID, "hello?"))
	if bobs, _ = e.entry(bob, dmInboxCollection, convID); !bobs.ArchivedAt.IsZero() || len(e.events.got) != pushes+1 {
		t.Errorf("after the mute ended: archived %v, pushes %d -> %d", bobs.ArchivedAt, pushes, len(e.events.got))
	}

	e.organize(bob, convID, 6, func(q *messagingv1.UpdateChatSettingsRequest) { q.Mute = messagingv1.ChatMute_CHAT_MUTE_ALWAYS })
	if c, _ := e.conv(convID); !c.MutedUntil[bob].Equal(mutedAlways) || len(c.MutedUntil) != 1 {
		t.Errorf("stored %v", c.MutedUntil)
	}
	if _, err := e.svc.Delete(verifiedCtx(), bob, &messagingv1.DeleteConversationRequest{IdempotencyKey: skey(7), ConversationId: convID}); err != nil {
		t.Fatal(err)
	}
	if c, _ := e.conv(convID); len(c.MutedUntil) != 0 {
		t.Errorf("a deleted chat is still muted: %v", c.MutedUntil)
	}
	_, err = e.svc.UpdateChatSettings(verifiedCtx(), bob, &messagingv1.UpdateChatSettingsRequest{IdempotencyKey: skey(8), ConversationId: convID, Pinned: ptr(true)})
	wantGroupCode(t, err, connect.CodeNotFound)
	_, err = e.svc.UpdateChatSettings(verifiedCtx(), gCarol, &messagingv1.UpdateChatSettingsRequest{IdempotencyKey: skey(9), ConversationId: convID, Pinned: ptr(true)})
	wantGroupCode(t, err, connect.CodeNotFound)
}
