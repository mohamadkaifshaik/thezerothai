package communities

import (
	"context"
	"strings"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func TestReason_ReachesTheRepositoryTrimmed(t *testing.T) {
	f, m := modFixture()
	ctx := context.Background()
	if err := f.svc.HideCommunityPost(ctx, modUID, PostActionInput{Key: goodKey, CommunityID: testCID, PostID: testPost, Reason: "  Off topic "}); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.HideCommunityPost(ctx, modUID, PostActionInput{Key: goodKey, CommunityID: testCID, PostID: testPost}); err != nil {
		t.Fatal(err)
	}
	if m.posts[0].Reason != "Off topic" || m.posts[0].RequestHash == m.posts[1].RequestHash {
		t.Errorf("hide = %+v; the reason must be passed on and be part of the request", m.posts[0])
	}
	for _, a := range []RoleAction{RoleActionBan, RoleActionRemoveMember, RoleActionDeclineRequest} {
		if _, err := f.svc.SetMemberRole(ctx, modUID, RoleInput{Key: goodKey, CommunityID: testCID, UserID: userKey, Action: a, Reason: "Spam"}); err != nil {
			t.Fatalf("%v: %v", a, err)
		}
		if got := m.roles[len(m.roles)-1].Reason; got != "Spam" {
			t.Errorf("%v reason = %q", a, got)
		}
	}
}

func TestReason_Refused(t *testing.T) {
	f, m := modFixture()
	ctx := context.Background()
	hide := func(reason string) error {
		return f.svc.HideCommunityPost(ctx, modUID, PostActionInput{Key: goodKey, CommunityID: testCID, PostID: testPost, Reason: reason})
	}
	role := func(a RoleAction) error {
		_, err := f.svc.SetMemberRole(ctx, ownerUID, RoleInput{Key: goodKey, CommunityID: testCID, UserID: userKey, Action: a, Reason: "x"})
		return err
	}
	for name, err := range map[string]error{
		"too long":  hide(strings.Repeat("a", MaxReasonRunes+1)),
		"two lines": hide("a\nb"),
		"restore":   f.svc.RestoreCommunityPost(ctx, modUID, PostActionInput{Key: goodKey, CommunityID: testCID, PostID: testPost, Reason: "x"}),
		"unban":     role(RoleActionUnban),
		"moderator": role(RoleActionMakeModerator),
		"approve":   role(RoleActionApproveRequest),
		"approving": f.svc.DecideCommunityPost(ctx, modUID, DecideInput{Key: goodKey, CommunityID: testCID, PostID: testPost, Approve: true, Reason: "x"}),
	} {
		t.Run(name, func(t *testing.T) {
			wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "reason"})
		})
	}
	if len(m.posts)+len(m.roles) != 0 {
		t.Error("a refused reason reached the repository")
	}
}

// The hidden queue says who hid each post and why, from the newest hide in the log; a post hidden before the log began says neither.
func TestListHiddenCommunityPosts_WhoAndWhy(t *testing.T) {
	f, h := hiddenFixture()
	const old, gone = "0000000000000000902", "0000000000000000903"
	f.seed(Community{ID: testCID, OwnerID: ownerUID, ModeratorIDs: []string{modUID}, Status: StatusActive, Modlog: []LogEntry{
		{Seq: 1, Actor: ownerUID, Action: ActionHide, PostID: testPost, Reason: "First time"},
		{Seq: 2, Actor: ownerUID, Action: ActionRestore, PostID: testPost},
		{Seq: 3, Actor: modUID, Action: ActionHide, PostID: testPost, Reason: "Off topic"},
		{Seq: 4, Actor: DeletedMarker, Action: ActionHide, PostID: gone},
	}})
	h.rows = []HiddenRow{{PostID: testPost}, {PostID: old}, {PostID: gone}}
	page, err := f.svc.ListHiddenCommunityPosts(context.Background(), ownerUID, HiddenInput{CommunityID: testCID})
	if err != nil || len(page.Items) != 3 {
		t.Fatalf("page = %+v, %v", page, err)
	}
	if it := page.Items[0]; it.HiddenBy == nil || it.HiddenBy.UserID != modUID || it.Reason != "Off topic" || it.ByDeleted {
		t.Errorf("newest hide = %+v", it)
	}
	if it := page.Items[1]; it.HiddenBy != nil || it.ByDeleted || it.Reason != "" {
		t.Errorf("a post the log does not know = %+v", it)
	}
	if it := page.Items[2]; it.HiddenBy != nil || !it.ByDeleted {
		t.Errorf("hidden by a deleted account = %+v", it)
	}
}

func TestServerModeration_Reasons(t *testing.T) {
	svc := &fakeService{logPage: LogPage{Items: []LogItem{{Entry: LogEntry{Seq: 1, At: testNow, Action: ActionBan, Reason: "Spam"}, Actor: &identity.Profile{UserID: modUID}}}}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	ctx := authedCtx(modUID)
	if _, err := s.SetMemberRole(ctx, connect.NewRequest(&communitiesv1.SetMemberRoleRequest{Reason: "Spam"})); err != nil || svc.roles[0].Reason != "Spam" {
		t.Errorf("SetMemberRole passed %+v, %v", svc.roles, err)
	}
	if _, err := s.DecideCommunityPost(ctx, connect.NewRequest(&communitiesv1.DecideCommunityPostRequest{Reason: "Ad"})); err != nil || svc.decides[0].Reason != "Ad" {
		t.Errorf("DecideCommunityPost passed %+v, %v", svc.decides, err)
	}
	l, err := s.ListModerationLog(ctx, connect.NewRequest(&communitiesv1.ListModerationLogRequest{}))
	if err != nil || l.Msg.GetEntries()[0].GetReason() != "Spam" {
		t.Errorf("log = %+v, %v", l, err)
	}
}
