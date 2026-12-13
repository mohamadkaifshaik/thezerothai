//go:build integration

package posts

import (
	"context"
	"errors"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// withDailyCap turns the daily post cap on for in, the way apiserver wires it (quotas store, limits from config).
func withDailyCap(in *createInstance, client *firestore.Client, perDay, newAccount int64, window time.Duration) {
	in.repo.w.Quotas = quota.New(client)
	in.svc.postsPerDay, in.svc.newAccountPostsPerDay, in.svc.newAccountWindow = perDay, newAccount, window
}

func wantReason(t *testing.T, err error, reason commonv1.ErrorReason) *apierr.Error {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Reason != reason {
		t.Fatalf("err = %v, want reason %v", err, reason)
	}
	return ae
}

// TestCreate_Integration_DailyPostCap: the cap+1th post of the IST day is QUOTA_EXCEEDED and writes nothing, a replay is
// never charged, and an account inside the new-account window gets the lower tier.
func TestCreate_Integration_DailyPostCap(t *testing.T) {
	client := newTestClient(t)
	in := newCreateInstance(t, client)
	withDailyCap(in, client, 3, 3, 0) // window 0: nobody is new
	in.signUp(t, "uid-alice", "alice")

	for i := 1; i <= 3; i++ {
		if _, err := in.create(t, "uid-alice", key(i), "post number "+string(rune('a'+i))); err != nil {
			t.Fatalf("post %d: %v", i, err)
		}
	}
	if _, err := in.create(t, "uid-alice", key(1), "post number b"); err != nil { // replay of the first: not charged
		t.Fatalf("replay: %v", err)
	}
	_, err := in.create(t, "uid-alice", key(9), "one too many")
	ae := wantReason(t, err, commonv1.ErrorReason_ERROR_REASON_QUOTA_EXCEEDED)
	if ae.Metadata["quota"] != string(quota.Posts) || ae.RetryAfter <= 0 {
		t.Errorf("quota error = %+v, want quota=posts and a retry-after", ae)
	}
	if got := fieldInt(t, client, "users/uid-alice", "postsCount"); got != 3 {
		t.Errorf("postsCount = %d, want 3", got)
	}
	if got := fieldInt(t, client, "quotas/uid-alice", "posts"); got != 3 {
		t.Errorf("quotas.posts = %d, want 3 (the replay and the refusal charge nothing)", got)
	}

	// A new account (window 1 h) gets the lower tier: 1 here.
	fresh := newCreateInstance(t, client)
	withDailyCap(fresh, client, 3, 1, time.Hour)
	fresh.signUp(t, "uid-newbie", "newbie")
	if _, err := fresh.create(t, "uid-newbie", key(1), "first post"); err != nil {
		t.Fatal(err)
	}
	_, err = fresh.create(t, "uid-newbie", key(2), "second post")
	wantReason(t, err, commonv1.ErrorReason_ERROR_REASON_QUOTA_EXCEEDED)
}

// TestCreate_Integration_RepeatedRootText: the same root-post text again the same IST day (case and spacing aside) is
// VALIDATION rule=duplicate and writes nothing; short texts, replies and another user's identical text pass.
func TestCreate_Integration_RepeatedRootText(t *testing.T) {
	client := newTestClient(t)
	in := newCreateInstance(t, client)
	withDailyCap(in, client, 50, 50, 0)
	in.signUp(t, "uid-alice", "alice")
	in.signUp(t, "uid-bob", "bob")

	const text = "Buy cheap followers now at my profile link"
	first, err := in.create(t, "uid-alice", key(1), text)
	if err != nil {
		t.Fatal(err)
	}
	_, err = in.create(t, "uid-alice", key(2), "buy cheap   FOLLOWERS now at my profile link")
	ae := wantReason(t, err, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	if ae.Metadata["rule"] != "duplicate" || ae.Metadata["field"] != "text" {
		t.Errorf("duplicate error metadata = %v", ae.Metadata)
	}
	if got := fieldInt(t, client, "users/uid-alice", "postsCount"); got != 1 {
		t.Errorf("postsCount = %d, want 1 after the refused repeat", got)
	}

	for i, short := range []string{"gm", "gm"} { // under postTextMinRunes: never a repeat
		if _, err := in.create(t, "uid-alice", key(10+i), short); err != nil {
			t.Fatalf("short text %d: %v", i, err)
		}
	}
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-alice", SignInProvider: authn.SignInProviderGoogle})
	if _, err := in.svc.directory.GetProfiles(ctx, []string{"uid-alice"}); err != nil {
		t.Fatal(err)
	}
	if _, err := in.svc.Create(ctx, "uid-alice", CreateInput{IdempotencyKey: key(20), Text: text, ReplyToPostID: first.ID, RepliesEnabled: true}); err != nil {
		t.Fatalf("reply with the same text: %v", err)
	}
	if _, err := in.create(t, "uid-bob", key(1), text); err != nil {
		t.Fatalf("another user's identical text: %v", err)
	}
	snap, err := client.Doc("quotas/uid-alice").Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var rec quota.Record
	if err := snap.DataTo(&rec); err != nil {
		t.Fatal(err)
	}
	if len(rec.RecentPostKeys) != 1 || rec.RecentPostKeys[0] != postTextKey(text) {
		t.Errorf("recentPostKeys = %v, want only the root post's key (never the text)", rec.RecentPostKeys)
	}
}
