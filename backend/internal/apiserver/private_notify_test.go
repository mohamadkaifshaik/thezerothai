package apiserver

import (
	"context"
	"slices"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

type joinedMembers map[string]bool

func (j joinedMembers) IsMember(_ context.Context, uid, cid string) (bool, error) {
	return j[uid+"|"+cid], nil
}

// TestPostNotifier_PrivateCommunity: a private community's post notifies members only (mentions and the replied-to author);
// with the seam unwired it notifies nobody; a public post is unchanged.
func TestPostNotifier_PrivateCommunity(t *testing.T) {
	const cid = "7000000000000000001"
	reply := func(private bool) *posts.Post {
		p := &posts.Post{ID: "1000000000000000002", AuthorID: "alice", IsReply: true, ReplyToAuthorID: "dave",
			Mentions: []posts.Mention{{UserID: "bob"}, {UserID: "carol"}}}
		if private {
			p.ConversationCommunityID, p.PrivateCommunityID = cid, cid
		}
		return p
	}
	recipients := func(em *recordingEmitter) map[notifications.Type][]string {
		out := map[notifications.Type][]string{}
		for _, e := range em.events {
			out[e.Type] = append(out[e.Type], e.RecipientIDs...)
		}
		return out
	}
	members := joinedMembers{"bob|" + cid: true, "dave|" + cid: true}

	em := &recordingEmitter{}
	postNotifier{slot: &emitterSlot{em: em}, members: &privateMembersSlot{m: members}}.Created(context.Background(), reply(true))
	got := recipients(em)
	if !slices.Equal(got[notifications.TypeMention], []string{"bob"}) || !slices.Equal(got[notifications.TypeReply], []string{"dave"}) {
		t.Errorf("private, wired: %v, want mention bob and reply dave", got)
	}

	em = &recordingEmitter{}
	postNotifier{slot: &emitterSlot{em: em}, members: &privateMembersSlot{}}.Created(context.Background(), reply(true))
	if len(em.events) != 0 {
		t.Errorf("private, unwired: events = %+v, want none", em.events)
	}

	em = &recordingEmitter{}
	postNotifier{slot: &emitterSlot{em: em}}.Created(context.Background(), reply(false))
	got = recipients(em)
	if !slices.Equal(got[notifications.TypeMention], []string{"bob", "carol"}) || !slices.Equal(got[notifications.TypeReply], []string{"dave"}) {
		t.Errorf("public: %v", got)
	}
}

// TestWirePrivateCommunities: every Audience gets the seam; a nil one refuses startup.
func TestWirePrivateCommunities(t *testing.T) {
	a := posts.NewSnapshotAudience(nil)
	if err := wirePrivateCommunities([]namedAudience{{"a", a}}, joinedMembers{}); err != nil {
		t.Fatal(err)
	}
	if err := wirePrivateCommunities([]namedAudience{{"a", a}, {"missing", nil}}, joinedMembers{}); err == nil || !strings.Contains(err.Error(), "missing") {
		t.Fatalf("err = %v, want one naming the nil Audience", err)
	}
}
