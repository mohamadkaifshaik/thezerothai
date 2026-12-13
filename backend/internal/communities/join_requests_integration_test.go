//go:build integration

package communities

import (
	"context"
	"slices"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

const reqCID = "0000000000000000951"

// newRequestEnv is newModEnv's community made PRIVATE before any service call (so the cache reads it private), plus three
// would-be members.
func newRequestEnv(t *testing.T) *env {
	t.Helper()
	e := newModEnv(t)
	e.seedCommunity(t, Community{ID: reqCID, Name: "Private", OwnerID: "owner", ModeratorIDs: []string{"mod1"}, MemberCount: 2},
		map[string]MemberState{"owner": MemberJoined, "mod1": MemberJoined})
	if _, err := e.repo.ref(reqCID).Update(context.Background(), []firestore.Update{{Path: "visibility", Value: VisibilityPrivate}}); err != nil {
		t.Fatal(err)
	}
	e.seedMemberships(t, "owner", Memberships{Joined: []string{modCID, reqCID}, Owned: []string{modCID, reqCID}})
	e.seedMemberships(t, "mod1", Memberships{Joined: []string{modCID, reqCID}})
	for _, u := range []string{"asker1", "asker2", "asker3"} {
		e.user(u)
	}
	return e
}

func (e *env) reqRole(ctx context.Context, uid string, n int, target string, a RoleAction) (RoleResult, error) {
	return e.svc.SetMemberRole(ctx, uid, RoleInput{Key: key(n), CommunityID: reqCID, UserID: target, Action: a})
}

func TestJoinRequest_AskWithdrawApproveDecline(t *testing.T) {
	e := newRequestEnv(t)
	ctx := context.Background()

	// ask: REQUESTED, member count unchanged, pending + 1, memberships.requested
	v, err := e.join(ctx, "asker1", 1, reqCID)
	if err != nil || v.Role != RoleRequested || v.Community.MemberCount != 2 {
		t.Fatalf("ask = %v %d, %v", v.Role, v.Community.MemberCount, err)
	}
	md, _ := e.data(t, "communities/"+reqCID+"/communityMembers/asker1")
	if md["state"] != "REQUESTED" || md["requestedAt"] == nil || md["joinedAt"] != nil {
		t.Errorf("member doc = %v", md)
	}
	c := e.community(t, reqCID)
	if c.MemberCount != 2 || c.PendingRequests != 1 {
		t.Errorf("count %d pending %d, want 2 and 1", c.MemberCount, c.PendingRequests)
	}
	if ms, _ := e.memberships(t, "asker1"); !slices.Equal(ms.Requested, []string{reqCID}) || len(ms.Joined) != 0 {
		t.Errorf("memberships = %+v", ms)
	}
	// asking again (new key) changes nothing
	if v, err = e.join(ctx, "asker1", 2, reqCID); err != nil || v.Role != RoleRequested {
		t.Fatalf("ask again = %v, %v", v.Role, err)
	}
	if c = e.community(t, reqCID); c.PendingRequests != 1 {
		t.Errorf("pending after a repeat = %d", c.PendingRequests)
	}
	// a requester is not a member: the feed's member gate and the member page refuse
	if _, err := e.svc.ListCommunityMembers(ctx, "asker1", MembersInput{CommunityID: reqCID}); err == nil {
		t.Error("a requester read the member page")
	}

	// withdraw: the doc and the request are gone, pending - 1
	if v, err = e.leave(ctx, "asker1", 3, reqCID); err != nil || v.Role != RoleNone {
		t.Fatalf("withdraw = %v, %v", v.Role, err)
	}
	if _, ok := e.data(t, "communities/"+reqCID+"/communityMembers/asker1"); ok {
		t.Error("the request doc survived the withdrawal")
	}
	if c = e.community(t, reqCID); c.PendingRequests != 0 || c.MemberCount != 2 {
		t.Errorf("after withdraw: pending %d count %d", c.PendingRequests, c.MemberCount)
	}

	// two asks, listed oldest first to a moderator only
	if _, err := e.join(ctx, "asker1", 4, reqCID); err != nil {
		t.Fatal(err)
	}
	time.Sleep(5 * time.Millisecond)
	if _, err := e.join(ctx, "asker2", 5, reqCID); err != nil {
		t.Fatal(err)
	}
	page, err := e.svc.ListCommunityMembers(ctx, "mod1", MembersInput{CommunityID: reqCID, Filter: FilterRequested})
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, it := range page.Items {
		got = append(got, it.Profile.UserID)
		if it.Role != RoleRequested {
			t.Errorf("row role %v", it.Role)
		}
	}
	if !slices.Equal(got, []string{"asker1", "asker2"}) {
		t.Errorf("requests = %v, want oldest first", got)
	}
	// the joined page does not list them
	page, _ = e.svc.ListCommunityMembers(ctx, "mod1", MembersInput{CommunityID: reqCID})
	for _, it := range page.Items {
		if it.Profile.UserID == "asker1" || it.Profile.UserID == "asker2" {
			t.Error("a requester is on the joined page")
		}
	}

	// approve asker1: JOINED, count + 1, pending - 1, logged
	r, err := e.reqRole(ctx, "mod1", 6, "asker1", RoleActionApproveRequest)
	if err != nil || r.Role != RoleMember || r.View.Community.MemberCount != 3 {
		t.Fatalf("approve = %+v, %v", r, err)
	}
	md, _ = e.data(t, "communities/"+reqCID+"/communityMembers/asker1")
	if md["state"] != "JOINED" || md["joinedAt"] == nil || md["requestedAt"] != nil {
		t.Errorf("approved doc = %v", md)
	}
	if ms, _ := e.memberships(t, "asker1"); len(ms.Requested) != 0 || !slices.Equal(ms.Joined, []string{reqCID}) || !slices.Equal(ms.Modlogged, []string{reqCID}) {
		t.Errorf("approved memberships = %+v", ms)
	}
	// an approval of someone with no request changes nothing
	if r, err := e.reqRole(ctx, "mod1", 7, "asker3", RoleActionApproveRequest); err != nil || r.Role != RoleNone {
		t.Fatalf("approve without a request = %+v, %v", r, err)
	}

	// decline asker2: DECLINED, pending 0, count unchanged; asking again inside 7 days is LIMIT_REACHED with retry_after
	if r, err = e.reqRole(ctx, "owner", 8, "asker2", RoleActionDeclineRequest); err != nil || r.Role != RoleNone {
		t.Fatalf("decline = %+v, %v", r, err)
	}
	c = e.community(t, reqCID)
	if c.PendingRequests != 0 || c.MemberCount != 3 {
		t.Errorf("after decline: pending %d count %d", c.PendingRequests, c.MemberCount)
	}
	if n := len(c.Modlog); n < 2 || c.Modlog[n-1].Action != ActionDeclineReq || c.Modlog[n-2].Action != ActionApproveReq {
		t.Errorf("modlog = %+v", c.Modlog)
	}
	_, err = e.join(ctx, "asker2", 9, reqCID)
	wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, limitMeta(LimitJoinDeclined))
	// 8 days later the request works again
	old := time.Now().UTC().Add(-8 * 24 * time.Hour)
	if _, err := e.repo.memberRef(reqCID, "asker2").Update(ctx, []firestore.Update{{Path: "declinedAt", Value: old}}); err != nil {
		t.Fatal(err)
	}
	if v, err = e.join(ctx, "asker2", 10, reqCID); err != nil || v.Role != RoleRequested {
		t.Fatalf("ask after the cooldown = %v, %v", v.Role, err)
	}
	// a ban answers a pending request: BANNED, pending - 1
	if r, err = e.reqRole(ctx, "mod1", 11, "asker2", RoleActionBan); err != nil || r.Role != RoleBanned {
		t.Fatalf("ban a requester = %+v, %v", r, err)
	}
	md, _ = e.data(t, "communities/"+reqCID+"/communityMembers/asker2")
	if md["state"] != "BANNED" || md["requestedAt"] != nil || md["declinedAt"] != nil {
		t.Errorf("banned requester doc = %v", md)
	}
	if c = e.community(t, reqCID); c.PendingRequests != 0 {
		t.Errorf("pending after the ban = %d", c.PendingRequests)
	}
	if ms, _ := e.memberships(t, "asker2"); len(ms.Requested) != 0 || !slices.Equal(ms.Banned, []string{reqCID}) {
		t.Errorf("banned requester memberships = %+v", ms)
	}
}

func TestJoinRequest_Caps(t *testing.T) {
	e := newRequestEnv(t)
	ctx := context.Background()
	// the community's pending cap: the counter says full
	if _, err := e.repo.ref(reqCID).Update(ctx, []firestore.Update{{Path: "pendingRequestCount", Value: MaxPendingRequests}}); err != nil {
		t.Fatal(err)
	}
	_, err := e.join(ctx, "asker1", 1, reqCID)
	wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, limitMeta(LimitPendingRequests))
	if _, ok := e.data(t, "communities/"+reqCID+"/communityMembers/asker1"); ok {
		t.Error("a refused request wrote the member doc")
	}
	// the person's cap
	full := make([]string, MaxRequestsPerUser)
	for i := range full {
		full[i] = "x" + string(rune('a'+i))
	}
	if _, err := e.repo.membershipsRef("asker2").Set(ctx, membershipsDoc{
		Joined: []string{}, Owned: []string{}, Banned: []string{}, Modlogged: []string{}, Requested: full, UpdatedAt: time.Now().UTC(),
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.repo.ref(reqCID).Update(ctx, []firestore.Update{{Path: "pendingRequestCount", Value: 0}}); err != nil {
		t.Fatal(err)
	}
	_, err = e.join(ctx, "asker2", 2, reqCID)
	wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, limitMeta(LimitJoinRequests))
}

// TestJoinRequest_PurgeRemovesRequestAndDecline: the account-deletion step reaches a pending request (memberships.requested) and a
// declined one (modlogged), deletes the member docs and lowers the pending count.
func TestJoinRequest_PurgeRemovesRequestAndDecline(t *testing.T) {
	e := newRequestEnv(t)
	ctx := context.Background()
	if _, err := e.join(ctx, "asker1", 1, reqCID); err != nil {
		t.Fatal(err)
	}
	ms, _ := e.memberships(t, "asker1")
	if !slices.Contains(ms.union(), reqCID) {
		t.Fatalf("union %v misses the requested community", ms.union())
	}
	if _, err := e.repo.PurgeCommunity(ctx, "asker1", reqCID, PurgeParams{}); err != nil {
		t.Fatal(err)
	}
	if _, ok := e.data(t, "communities/"+reqCID+"/communityMembers/asker1"); ok {
		t.Error("purge left the request doc")
	}
	if c := e.community(t, reqCID); c.PendingRequests != 0 {
		t.Errorf("pending after purge = %d", c.PendingRequests)
	}
	// a declined request is in modlogged
	if _, err := e.join(ctx, "asker2", 2, reqCID); err != nil {
		t.Fatal(err)
	}
	if _, err := e.reqRole(ctx, "owner", 3, "asker2", RoleActionDeclineRequest); err != nil {
		t.Fatal(err)
	}
	if ms, _ := e.memberships(t, "asker2"); !slices.Contains(ms.union(), reqCID) {
		t.Errorf("a declined requester's union %v misses the community", ms.union())
	}
}

func limitMeta(limit string) map[string]string { return map[string]string{"limit": limit} }
