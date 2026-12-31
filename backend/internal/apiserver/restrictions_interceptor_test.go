package apiserver

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"connectrpc.com/connect"

	beaconsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/beacons/v1/beaconsv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type fixedRestrictions struct {
	r   moderation.Restrictions
	err error
	n   int
}

func (f *fixedRestrictions) Get(context.Context, string) (moderation.Restrictions, error) {
	f.n++
	return f.r, f.err
}

var restrictNow = time.Date(2026, 12, 10, 0, 0, 0, 0, time.UTC)

// callRestricted serves proc behind the restriction interceptor as uid and returns the call's error.
func callRestricted(t *testing.T, rc restrictionGetter, uid, proc string, msg *messagingv1.SendMessageRequest) error {
	t.Helper()
	return callRestrictedWith(t, rc, uid, proc, msg, false)
}

// callRestrictedWith is callRestricted with RESTRICTED_BLOCKS_ENGAGEMENT set to blockEngagement.
func callRestrictedWith(t *testing.T, rc restrictionGetter, uid, proc string, msg *messagingv1.SendMessageRequest, blockEngagement bool) error {
	t.Helper()
	if msg == nil {
		msg = &messagingv1.SendMessageRequest{}
	}
	return callRestrictedMsg(t, rc, uid, proc, msg, blockEngagement)
}

// callRestrictedMsg is callRestrictedWith for any request message.
func callRestrictedMsg[T any](t *testing.T, rc restrictionGetter, uid, proc string, msg *T, blockEngagement bool) error {
	t.Helper()
	withUID := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			if uid != "" {
				ctx = authn.WithClaims(ctx, authn.Claims{UID: uid, SignInProvider: authn.SignInProviderGoogle})
			}
			return next(ctx, req)
		}
	})
	h := connect.NewUnaryHandler(proc, func(context.Context, *connect.Request[T]) (*connect.Response[T], error) {
		return connect.NewResponse(new(T)), nil
	}, connect.WithInterceptors(withUID, restrictionsInterceptorWith(rc, func() time.Time { return restrictNow }, blockEngagement)))
	mux := http.NewServeMux()
	mux.Handle(proc, h)
	srv := httptest.NewServer(mux)
	defer srv.Close()
	_, err := connect.NewClient[T, T](srv.Client(), srv.URL+proc).CallUnary(context.Background(), connect.NewRequest(msg))
	return err
}

// What is published without a call of its author asks the same summary, for the same two restrictions.
func TestPostingBlocked(t *testing.T) {
	until := restrictNow.Add(time.Hour)
	for _, tc := range []struct {
		name string
		rc   fixedRestrictions
		want bool
	}{
		{"none", fixedRestrictions{}, false},
		{"posting", fixedRestrictions{r: moderation.Restrictions{PostingUntil: until}}, true},
		{"temporary suspension", fixedRestrictions{r: moderation.Restrictions{SuspendedUntil: until}}, true},
		{"posting, over", fixedRestrictions{r: moderation.Restrictions{PostingUntil: restrictNow}}, false},
		{"messaging only", fixedRestrictions{r: moderation.Restrictions{MessagingUntil: until, LeaderboardUntil: until}}, false},
	} {
		got, err := postingBlocked(&tc.rc, func() time.Time { return restrictNow })(context.Background(), "uid-1")
		if err != nil || got != tc.want {
			t.Errorf("%s: blocked = %t, %v; want %t", tc.name, got, err, tc.want)
		}
	}
	down := errors.New("restrictions unavailable")
	if _, err := postingBlocked(&fixedRestrictions{err: down}, nil)(context.Background(), "uid-1"); !errors.Is(err, down) {
		t.Errorf("err = %v, want the failed read", err)
	}
}

func restrictedCode(err error) (connect.Code, string) {
	var ce *connect.Error
	if !errors.As(err, &ce) {
		return connect.CodeUnknown, ""
	}
	return ce.Code(), ce.Message()
}

func TestRestrictions_PostingMessagingAndSuspension(t *testing.T) {
	hour := time.Hour
	posting := &fixedRestrictions{r: moderation.Restrictions{PostingUntil: restrictNow.Add(hour)}}
	if err := callRestricted(t, posting, "u", postsv1connect.PostServiceCreatePostProcedure, nil); err == nil {
		t.Fatal("CreatePost passed a posting restriction")
	} else if code, msg := restrictedCode(err); code != connect.CodePermissionDenied || msg == "" {
		t.Fatalf("CreatePost = %v %q", code, msg)
	}
	if err := callRestricted(t, posting, "u", messagingv1connect.MessagingServiceSendMessageProcedure, nil); err != nil {
		t.Fatalf("SendMessage under a posting restriction = %v", err)
	}
	if err := callRestricted(t, posting, "u", graphv1connect.GraphServiceFollowProcedure, nil); err != nil {
		t.Fatalf("Follow under a posting restriction = %v", err)
	}

	messaging := &fixedRestrictions{r: moderation.Restrictions{MessagingUntil: restrictNow.Add(hour)}}
	if err := callRestricted(t, messaging, "u", messagingv1connect.MessagingServiceSendMessageProcedure, nil); err == nil {
		t.Fatal("SendMessage passed a messaging restriction")
	}
	if err := callRestricted(t, messaging, "u", messagingv1connect.MessagingServiceSendMessageProcedure, &messagingv1.SendMessageRequest{ControlMessage: true}); err != nil {
		t.Fatalf("an MLS control message was refused: %v", err)
	}
	if err := callRestricted(t, messaging, "u", postsv1connect.PostServiceCreatePostProcedure, nil); err != nil {
		t.Fatalf("CreatePost under a messaging restriction = %v", err)
	}

	suspended := &fixedRestrictions{r: moderation.Restrictions{SuspendedUntil: restrictNow.Add(hour)}}
	if err := callRestricted(t, suspended, "u", graphv1connect.GraphServiceFollowProcedure, nil); err == nil {
		t.Fatal("Follow passed a temporary suspension")
	}
	for _, p := range append(enforcementReachable(), SuspendedAllowedProcedures()...) {
		if err := callRestricted(t, suspended, "u", p, nil); err != nil {
			t.Fatalf("%s under a suspension = %v", p, err)
		}
	}
	if suspended.n != 1 {
		t.Fatalf("reads = %d: the reachable set must not read restrictions", suspended.n)
	}

	expired := &fixedRestrictions{r: moderation.Restrictions{PostingUntil: restrictNow.Add(-time.Second), SuspendedUntil: restrictNow}}
	if err := callRestricted(t, expired, "u", postsv1connect.PostServiceCreatePostProcedure, nil); err != nil {
		t.Fatalf("an expired restriction still applies: %v", err)
	}
}

func TestRestrictions_FailClosedAndAnonymous(t *testing.T) {
	broken := &fixedRestrictions{err: errors.New("firestore down")}
	if err := callRestricted(t, broken, "u", graphv1connect.GraphServiceFollowProcedure, nil); err == nil {
		t.Fatal("a failed restriction read let the call through")
	}
	if err := callRestricted(t, broken, "", identityv1connect.IdentityServiceCreateProfileProcedure, nil); err != nil {
		t.Fatalf("a call without a uid = %v (the upstream gates own it)", err)
	}
}

// Every procedure the restriction sets name is a registered one, so a rename cannot silently drop a restriction.
// TestRestrictions_EngagementSwitch: by default a posting-restricted account can still like and vote (today's
// behavior); with RESTRICTED_BLOCKS_ENGAGEMENT on both are refused while the restriction lasts, unliking and undoing a
// repost stay open, and an account with no restriction is never affected (Engagement audit E-08).
func TestRestrictions_EngagementSwitch(t *testing.T) {
	posting := &fixedRestrictions{r: moderation.Restrictions{PostingUntil: restrictNow.Add(time.Hour)}}
	expired := &fixedRestrictions{r: moderation.Restrictions{PostingUntil: restrictNow.Add(-time.Hour)}}
	like := engagementv1connect.EngagementServiceLikePostProcedure
	vote := engagementv1connect.EngagementServiceVotePollProcedure
	for _, proc := range []string{like, vote} {
		if err := callRestrictedWith(t, posting, "u", proc, nil, false); err != nil {
			t.Errorf("%s under a posting restriction with the switch off = %v, want allowed", proc, err)
		}
		err := callRestrictedWith(t, posting, "u", proc, nil, true)
		if code, msg := restrictedCode(err); code != connect.CodePermissionDenied || msg == "" {
			t.Errorf("%s under a posting restriction with the switch on = %v %q, want permission denied", proc, code, msg)
		}
		if err := callRestrictedWith(t, expired, "u", proc, nil, true); err != nil {
			t.Errorf("%s after the restriction ended = %v, want allowed", proc, err)
		}
	}
	for _, proc := range []string{engagementv1connect.EngagementServiceUnlikePostProcedure, engagementv1connect.EngagementServiceUndoRepostProcedure} {
		if err := callRestrictedWith(t, posting, "u", proc, nil, true); err != nil {
			t.Errorf("%s under a posting restriction with the switch on = %v, want allowed", proc, err)
		}
	}
	// RepostPost is refused either way: it was already a posting procedure.
	if err := callRestrictedWith(t, posting, "u", engagementv1connect.EngagementServiceRepostPostProcedure, nil, false); err == nil {
		t.Error("RepostPost passed a posting restriction with the switch off")
	}
}

func TestRestrictions_SetsNameRegisteredProcedures(t *testing.T) {
	known := map[string]bool{}
	procs, _ := uidScanProcedures()
	for _, p := range procs {
		known[p] = true
	}
	for _, set := range [][]string{postingProcedures(), messagingProcedures(), enforcementReachable(), SuspendedAllowedProcedures(), engagementProcedures()} {
		for _, p := range set {
			if !known[p] {
				t.Errorf("%s is not a registered procedure", p)
			}
		}
	}
	if !known[moderationv1connect.ModerationServiceSubmitAppealProcedure] {
		t.Fatal("the registered procedure list is broken")
	}
}

// A group's name, description and photo reach every member, so a messaging restriction covers them. Muting a group is the
// caller's own setting and stays open.
func TestRestrictions_MessagingCoversGroupDetails(t *testing.T) {
	messaging := &fixedRestrictions{r: moderation.Restrictions{MessagingUntil: restrictNow.Add(time.Hour)}}
	update := func(msg *messagingv1.UpdateGroupSettingsRequest) error {
		t.Helper()
		return callRestrictedMsg(t, messaging, "u", messagingv1connect.MessagingServiceUpdateGroupSettingsProcedure, msg, false)
	}
	err := callRestrictedMsg(t, messaging, "u", messagingv1connect.MessagingServiceRenameGroupProcedure, &messagingv1.RenameGroupRequest{}, false)
	if code, _ := restrictedCode(err); code != connect.CodePermissionDenied {
		t.Errorf("RenameGroup under a messaging restriction = %v, want permission denied", err)
	}
	text, yes := "buy now", true
	for name, msg := range map[string]*messagingv1.UpdateGroupSettingsRequest{
		"description":          {Description: &text},
		"photo":                {AvatarMediaId: &text},
		"plan":                 {BeaconId: &text},
		"who can edit":         {InfoAdminsOnly: &yes},
		"mute and description": {Muted: &yes, Description: &text},
	} {
		if err := update(msg); err == nil {
			t.Errorf("UpdateGroupSettings (%s) passed a messaging restriction", name)
		} else if code, _ := restrictedCode(err); code != connect.CodePermissionDenied {
			t.Errorf("UpdateGroupSettings (%s) = %v, want permission denied", name, err)
		}
	}
	if err := update(&messagingv1.UpdateGroupSettingsRequest{Muted: &yes}); err != nil {
		t.Errorf("muting a group under a messaging restriction = %v, want allowed", err)
	}
}

// The note of a join request is a message to the organiser, so a messaging restriction covers it. Asking to join without
// one stays open.
func TestRestrictions_MessagingCoversTheJoinNote(t *testing.T) {
	messaging := &fixedRestrictions{r: moderation.Restrictions{MessagingUntil: restrictNow.Add(time.Hour)}}
	join := func(rc restrictionGetter, note string) error {
		t.Helper()
		return callRestrictedMsg(t, rc, "u", beaconsv1connect.BeaconServiceRequestToJoinProcedure, &beaconsv1.RequestToJoinRequest{BeaconId: "1", Note: note}, false)
	}
	if code, _ := restrictedCode(join(messaging, "call me on 98765")); code != connect.CodePermissionDenied {
		t.Errorf("a join request with a note under a messaging restriction = %v, want permission denied", code)
	}
	for _, note := range []string{"", " \n"} {
		if err := join(messaging, note); err != nil {
			t.Errorf("a join request with the note %q under a messaging restriction = %v, want allowed", note, err)
		}
	}
	if err := join(&fixedRestrictions{}, "see you there"); err != nil {
		t.Errorf("a join request with a note and no restriction = %v, want allowed", err)
	}
}
