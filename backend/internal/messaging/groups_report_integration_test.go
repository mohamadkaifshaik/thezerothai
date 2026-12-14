//go:build integration

package messaging

import (
	"context"
	"errors"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

// A moderator takedown removes the text for everyone, rewrites the preview, is visible to members as unsent+removed,
// and a repeat or a dry run writes nothing; the report lookup then answers NOT_FOUND.
func TestGroups_TakedownAndReportLookup(t *testing.T) {
	e, svc := groupIT(t)
	ctx := verifiedCtx()
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Trip", MemberIds: []string{bob, gCarol}})
	if err != nil {
		t.Fatal(err)
	}
	gid := created.GetGroup().GetId()
	e.tick(time.Second)
	sent, err := svc.SendGroupMessage(ctx, bob, &messagingv1.SendGroupMessageRequest{IdempotencyKey: skey(2), GroupId: gid, Text: "claim your prize at bit.ly/x"})
	if err != nil {
		t.Fatal(err)
	}
	mid := sent.GetMessage().GetId()
	bg := context.Background()
	if m, err := svc.ReportableGroupMessage(bg, gCarol, gid, mid); err != nil || m.SenderUID != bob || m.Text == "" {
		t.Fatalf("lookup = %+v %v", m, err)
	}

	dry, err := e.repo.TakedownGroupMessage(bg, gid, mid, e.now(), true)
	if err != nil || dry.Wrote || dry.Before != groupMsgVisible || dry.After != groupMsgRemoved {
		t.Fatalf("dry run = %+v %v", dry, err)
	}
	if m, _, _ := e.repo.GetGroupMessage(bg, gid, mid); m.Text == "" || m.Removed {
		t.Fatalf("dry run wrote: %+v", m)
	}
	e.tick(time.Second)
	res, err := e.repo.TakedownGroupMessage(bg, gid, mid, e.now(), false)
	if err != nil || !res.Wrote || res.After != groupMsgRemoved {
		t.Fatalf("takedown = %+v %v", res, err)
	}
	m, _, _ := e.repo.GetGroupMessage(bg, gid, mid)
	if m.Text != "" || !m.Unsent || !m.Removed || m.Ciphertext != nil || m.Commitment != nil {
		t.Fatalf("message after takedown = %+v", m)
	}
	g, _, _ := e.repo.GetGroup(bg, gid)
	if g.Last.MsgID != mid || g.Last.Snippet != "" || !g.Last.Unsent {
		t.Fatalf("preview after takedown = %+v", g.Last)
	}
	again, err := e.repo.TakedownGroupMessage(bg, gid, mid, e.now(), false)
	if err != nil || again.Wrote || again.Before != groupMsgRemoved {
		t.Fatalf("repeat = %+v %v", again, err)
	}
	list, err := svc.ListGroupMessages(ctx, gCarol, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, gm := range list.GetMessages() {
		if gm.GetId() == mid {
			found = gm.GetRemoved() && gm.GetUnsent() && gm.GetText() == ""
		}
	}
	if !found {
		t.Fatal("members do not see the message as removed")
	}
	if _, err := svc.ReportableGroupMessage(bg, gCarol, gid, mid); !errors.Is(err, ErrNotFound) {
		t.Fatalf("lookup after takedown = %v", err)
	}
	// A system line (the CREATED event) cannot be taken down.
	for _, gm := range list.GetMessages() {
		if gm.GetEvent() != messagingv1.GroupEventKind_GROUP_EVENT_KIND_TEXT {
			if _, err := e.repo.TakedownGroupMessage(bg, gid, gm.GetId(), e.now(), false); !errors.Is(err, ErrNotFound) {
				t.Fatalf("system line takedown = %v", err)
			}
		}
	}
}
