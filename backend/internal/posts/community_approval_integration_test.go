//go:build integration

package posts

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

const approvalCID = "0000000000000000811"

// newApprovalInstance is newCommunityInstance with the posts moderation seam wired into the communities repository (as apiserver
// does), so the communities service can list and decide waiting posts.
func newApprovalInstance(t *testing.T, client *firestore.Client) (*createInstance, communities.Service) {
	t.Helper()
	in := newCreateInstance(t, client)
	repo := communities.NewFirestoreRepo(client, idempotency.New(client)).WithPostModerator(NewCommunityModerator(client))
	svc := communities.New(communities.Deps{
		Repo: repo, Directory: in.svc.directory, Graph: in.svc.graph,
		Limits: communities.Limits{MaxOwned: 2, MaxJoined: 50, MaxRules: 10, ModlogMax: 100, CacheEntries: 100, MembersCacheEntries: 100},
	})
	in.svc.SetCommunityGate(communities.NewPostGate(svc.(communities.Reader), repo, ratelimit.NewDailyCap(100)))
	return in, svc
}

func setApproval(t *testing.T, client *firestore.Client, cid, mode string) {
	t.Helper()
	if _, err := client.Doc("communities/"+cid).Update(context.Background(), []firestore.Update{{Path: "postApproval", Value: mode}}); err != nil {
		t.Fatal(err)
	}
}

func setJoinedAt(t *testing.T, client *firestore.Client, cid, uid string, at time.Time) {
	t.Helper()
	if _, err := client.Doc("communities/"+cid+"/communityMembers/"+uid).Update(context.Background(),
		[]firestore.Update{{Path: "joinedAt", Value: at}}); err != nil {
		t.Fatal(err)
	}
}

func approvalDoc(t *testing.T, client *firestore.Client, id string) postDoc {
	t.Helper()
	snap, err := client.Collection(postsCollection).Doc(id).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var d postDoc
	if err := snap.DataTo(&d); err != nil {
		t.Fatal(err)
	}
	return d
}

// TestPostApproval_HoldListApproveDecline: with post approval ALL a member's post waits (queue key, no feed key, author-only), the owner's
// does not; the owner lists the queue with the text and the author, approves one (feed key set, logged) and declines another (withheld
// for good); a second decision and a moderator restore never list a waiting or declined post.
func TestPostApproval_HoldListApproveDecline(t *testing.T) {
	client := newTestClient(t)
	in, svc := newApprovalInstance(t, client)
	ctx := context.Background()
	in.signUp(t, "uid-owner", "owner")
	in.signUp(t, "uid-alice", "alice")
	in.signUp(t, "uid-bob", "bob")
	seedCommunityDoc(t, client, approvalCID, "Reviewed", "ACTIVE")
	setApproval(t, client, approvalCID, "all")
	seedMember(t, client, approvalCID, "uid-owner", "JOINED")
	seedMember(t, client, approvalCID, "uid-alice", "JOINED")

	held, err := in.postIn(t, "uid-alice", key(1), approvalCID, "")
	if err != nil {
		t.Fatal(err)
	}
	if held.PendingCommunityID != approvalCID || held.CommunityID != "" || !held.HeldByCommunity() {
		t.Fatalf("returned post = pending %q community %q", held.PendingCommunityID, held.CommunityID)
	}
	if d := approvalDoc(t, client, held.ID); d.PendingCommunityID != approvalCID || d.CommunityID != "" ||
		d.ConversationCommunityID != approvalCID || d.Community == nil || d.Community.ID != approvalCID {
		t.Fatalf("stored = pending %q community %q conversation %q", d.PendingCommunityID, d.CommunityID, d.ConversationCommunityID)
	}
	second, err := in.postIn(t, "uid-alice", key(2), approvalCID, "")
	if err != nil {
		t.Fatal(err)
	}
	own, err := in.postIn(t, "uid-owner", key(3), approvalCID, "")
	if err != nil || own.HeldByCommunity() || own.CommunityID != approvalCID {
		t.Fatalf("owner's post = %+v err=%v (the owner never waits)", own, err)
	}

	// Only the author can read it: Decide refuses everyone else, and no reply can be written under it.
	aud := in.svc.aud
	if ok, _ := aud.CanReadPrivate(ctx, "uid-bob", held); ok {
		t.Fatal("another user may read a waiting post")
	}
	if ok, _ := aud.CanReadPrivate(ctx, "uid-alice", held); !ok {
		t.Fatal("the author may not read their waiting post")
	}
	if _, err := in.replyIn(t, "uid-alice", key(4), held.ID); err == nil {
		t.Fatal("a reply under a waiting post was accepted")
	}

	// The feed lists the owner's post only.
	feed, err := in.svc.ByCommunity(ctx, approvalCID, Window{}, 10)
	if err != nil || len(feed) != 1 || feed[0].ID != own.ID {
		t.Fatalf("feed = %d posts err=%v, want the owner's only", len(feed), err)
	}

	// A plain member cannot list the queue; the owner sees both waiting posts, oldest first.
	_, err = svc.ListPendingCommunityPosts(ctx, "uid-alice", communities.HiddenInput{CommunityID: approvalCID})
	wantRefusal(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "reason", "not_moderator")
	page, err := svc.ListPendingCommunityPosts(ctx, "uid-owner", communities.HiddenInput{CommunityID: approvalCID})
	if err != nil || len(page.Items) != 2 || page.Items[0].Row.ID != held.ID || page.Items[1].Row.ID != second.ID {
		t.Fatalf("queue = %+v err=%v", page, err)
	}
	if it := page.Items[0]; it.Row.Text != "hello community" || it.Row.AuthorID != "uid-alice" || it.Author == nil || it.Author.Handle != "alice" {
		t.Fatalf("row = %+v author %+v", it.Row, it.Author)
	}

	// A moderator restore must not list a waiting post past approval.
	if err := svc.RestoreCommunityPost(ctx, "uid-owner", communities.PostActionInput{Key: key(5), CommunityID: approvalCID, PostID: held.ID}); err == nil {
		if d := approvalDoc(t, client, held.ID); d.CommunityID != "" {
			t.Fatal("a restore listed a waiting post")
		}
	}

	// A plain member cannot decide.
	err = svc.DecideCommunityPost(ctx, "uid-alice", communities.DecideInput{Key: key(6), CommunityID: approvalCID, PostID: held.ID, Approve: true})
	wantRefusal(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "reason", "not_moderator")

	// Approve the first, decline the second.
	if err := svc.DecideCommunityPost(ctx, "uid-owner", communities.DecideInput{Key: key(7), CommunityID: approvalCID, PostID: held.ID, Approve: true}); err != nil {
		t.Fatal(err)
	}
	if d := approvalDoc(t, client, held.ID); d.CommunityID != approvalCID || d.PendingCommunityID != "" || d.CommunityDeclined {
		t.Fatalf("approved = community %q pending %q declined %v", d.CommunityID, d.PendingCommunityID, d.CommunityDeclined)
	}
	if err := svc.DecideCommunityPost(ctx, "uid-owner", communities.DecideInput{Key: key(8), CommunityID: approvalCID, PostID: second.ID, Reason: "An advert"}); err != nil {
		t.Fatal(err)
	}
	log, err := svc.ListModerationLog(ctx, "uid-owner", communities.LogInput{CommunityID: approvalCID})
	if err != nil || log.Items[0].Entry.Action != communities.ActionDeclinePost || log.Items[0].Entry.Reason != "An advert" {
		t.Fatalf("log = %+v, %v", log.Items, err)
	}
	if d := approvalDoc(t, client, second.ID); d.CommunityID != "" || d.PendingCommunityID != "" || !d.CommunityDeclined {
		t.Fatalf("declined = community %q pending %q declined %v", d.CommunityID, d.PendingCommunityID, d.CommunityDeclined)
	}
	// A second decision on a decided post changes nothing (success, idempotency doc only).
	if err := svc.DecideCommunityPost(ctx, "uid-owner", communities.DecideInput{Key: key(9), CommunityID: approvalCID, PostID: second.ID, Approve: true}); err != nil {
		t.Fatal(err)
	}
	if d := approvalDoc(t, client, second.ID); d.CommunityID != "" || !d.CommunityDeclined {
		t.Fatal("a second decision listed a declined post")
	}
	page, err = svc.ListPendingCommunityPosts(ctx, "uid-owner", communities.HiddenInput{CommunityID: approvalCID})
	if err != nil || len(page.Items) != 0 {
		t.Fatalf("queue after decisions = %d err=%v", len(page.Items), err)
	}
	feed, _ = in.svc.ByCommunity(ctx, approvalCID, Window{}, 10)
	if len(feed) != 2 {
		t.Fatalf("feed after approval = %d posts, want 2", len(feed))
	}
	// What is new since a post counts the feed's posts above it: not that one, not the declined one, and no more than asked for.
	repo := NewFirestoreRepo(client)
	for _, tt := range []struct {
		after       string
		limit, want int
	}{{zeroPostID, 100, 2}, {feed[1].ID, 100, 1}, {feed[0].ID, 100, 0}, {zeroPostID, 1, 1}} {
		if n, err := repo.CountCommunityPostsAfter(ctx, approvalCID, tt.after, tt.limit); err != nil || n != tt.want {
			t.Errorf("new since %s, at most %d = %d, %v; want %d", tt.after, tt.limit, n, err, tt.want)
		}
	}
	logPage, err := svc.ListModerationLog(ctx, "uid-owner", communities.LogInput{CommunityID: approvalCID})
	if err != nil || len(logPage.Items) != 2 || logPage.Items[0].Entry.Action != communities.ActionDeclinePost ||
		logPage.Items[1].Entry.Action != communities.ActionApprovePost {
		t.Fatalf("log = %+v err=%v", logPage.Items, err)
	}
}

// TestPostApproval_NewMembers: NEW_MEMBERS holds a member who joined less than seven days ago and passes one who joined earlier.
func TestPostApproval_NewMembers(t *testing.T) {
	client := newTestClient(t)
	in, _ := newApprovalInstance(t, client)
	in.signUp(t, "uid-new", "newbie")
	in.signUp(t, "uid-old", "oldie")
	seedCommunityDoc(t, client, approvalCID, "Fresh", "ACTIVE")
	setApproval(t, client, approvalCID, "new_members")
	seedMember(t, client, approvalCID, "uid-new", "JOINED")
	seedMember(t, client, approvalCID, "uid-old", "JOINED")
	setJoinedAt(t, client, approvalCID, "uid-old", time.Now().Add(-communities.NewMemberWindow-time.Hour))

	p, err := in.postIn(t, "uid-new", key(1), approvalCID, "")
	if err != nil || !p.HeldByCommunity() {
		t.Fatalf("new member's post held=%v err=%v, want held", p != nil && p.HeldByCommunity(), err)
	}
	p, err = in.postIn(t, "uid-old", key(2), approvalCID, "")
	if err != nil || p.HeldByCommunity() || p.CommunityID != approvalCID {
		t.Fatalf("older member's post held=%v err=%v, want listed", p != nil && p.HeldByCommunity(), err)
	}
}
