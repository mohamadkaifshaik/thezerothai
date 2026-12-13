//go:build integration

package posts

import (
	"context"
	"encoding/json"
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// counterReleaseEnv seeds a parent (replyCount 3, quoteCount 4) and a reply to it by a fresh author, and deletes the
// reply with its pending replyCount release staged in the delete batch, as DeletePost does.
func counterReleaseEnv(t *testing.T) (r *FirestoreRepo, parent, reply, uid string) {
	t.Helper()
	ctx := context.Background()
	client := newTestClient(t)
	r = NewFirestoreRepo(client)
	r.SetWriters(WriteDeps{Counters: countersStub{client}})
	uid = fmt.Sprintf("release-%d", rand.Int64())
	if _, err := client.Collection("users").Doc(uid).Set(ctx, map[string]any{"postsCount": 1}); err != nil {
		t.Fatal(err)
	}
	base := 7_000_000 + rand.IntN(1_000_000)*2
	parent, reply = pid(base), pid(base+1)
	seedPost(t, client, parent, "parent-author", false, 1_700_000_000_000)
	p := seedPost(t, client, reply, uid, true, 1_700_000_000_001)
	p.ReplyToID = parent
	if _, err := r.ref(reply).Set(ctx, toDoc(p)); err != nil {
		t.Fatal(err)
	}
	deleted, err := r.DeleteOwn(ctx, reply, uid, func(b store.Batch) {
		for k, target := range counterReleasesOf(p) {
			r.stageCounterRelease(b, reply, k, target)
		}
	})
	if err != nil || !deleted {
		t.Fatalf("DeleteOwn = %v, %v", deleted, err)
	}
	if target, ok, err := r.pendingCounterRelease(ctx, reply, releaseReply); err != nil || !ok || target != parent {
		t.Fatalf("pending release after the delete = %q, %v, %v; want the parent", target, ok, err)
	}
	return r, parent, reply, uid
}

func postDeleteJob(t *testing.T, uid, postID string) []byte {
	t.Helper()
	data, err := json.Marshal(map[string]any{"kind": "post_delete", "uid": uid, "postId": postID, "mediaIds": []string{}})
	if err != nil {
		t.Fatal(err)
	}
	return data
}

// The inline release applies once; a second attempt and the post_delete job then find nothing to do.
func TestCounterRelease_Integration_InlineThenJobIsOnce(t *testing.T) {
	ctx := context.Background()
	r, parent, reply, uid := counterReleaseEnv(t)

	if out, err := r.releaseCounter(ctx, reply, releaseReply, parent, "", uid); err != nil || out != releaseApplied {
		t.Fatalf("inline release = %v, %v; want applied", out, err)
	}
	if out, err := r.releaseCounter(ctx, reply, releaseReply, parent, "", uid); err != nil || out != releaseNothingToDo {
		t.Fatalf("second release = %v, %v; want nothing to do", out, err)
	}
	if out, err := NewCounterReleaseJobs(r).Handle(ctx, postDeleteJob(t, uid, reply)); err != nil || out != "noop" {
		t.Fatalf("job after the inline release = %q, %v; want noop", out, err)
	}
	if got := intField(t, r, parent, "replyCount"); got != 2 {
		t.Fatalf("replyCount = %d, want 2 (3 minus one release)", got)
	}
}

// An inline release that never ran (a crash, a failed write) is finished by the post_delete job, once.
func TestCounterRelease_Integration_JobFinishesAMissedRelease(t *testing.T) {
	ctx := context.Background()
	r, parent, reply, uid := counterReleaseEnv(t)
	jobs := NewCounterReleaseJobs(r)

	if out, err := jobs.Handle(ctx, postDeleteJob(t, uid, reply)); err != nil || out != "counts_released" {
		t.Fatalf("job = %q, %v; want counts_released", out, err)
	}
	if out, err := jobs.Handle(ctx, postDeleteJob(t, uid, reply)); err != nil || out != "noop" {
		t.Fatalf("redelivered job = %q, %v; want noop", out, err)
	}
	if got := intField(t, r, parent, "replyCount"); got != 2 {
		t.Fatalf("replyCount = %d, want 2", got)
	}
	if _, ok, _ := r.pendingCounterRelease(ctx, reply, releaseReply); ok {
		t.Fatal("pending release left behind")
	}
}

// A parent that is gone clears the pending release without writing anything else.
func TestCounterRelease_Integration_TargetGoneClearsPending(t *testing.T) {
	ctx := context.Background()
	r, parent, reply, uid := counterReleaseEnv(t)
	if _, err := r.ref(parent).Delete(ctx); err != nil {
		t.Fatal(err)
	}
	if out, err := r.releaseCounter(ctx, reply, releaseReply, parent, "", uid); err != nil || out != releaseTargetGone {
		t.Fatalf("release with the parent gone = %v, %v; want target gone", out, err)
	}
	if _, ok, _ := r.pendingCounterRelease(ctx, reply, releaseReply); ok {
		t.Fatal("pending release left behind")
	}
	if _, err := r.ref(parent).Get(ctx); err == nil {
		t.Fatal("the release recreated the parent")
	}
}

// Malformed and foreign messages are dropped and acknowledged.
func TestCounterReleaseJobs_DropsBadMessages(t *testing.T) {
	jobs := NewCounterReleaseJobs(nil)
	for name, data := range map[string]string{
		"not json":   "{",
		"other kind": `{"kind":"profile_media_retired","uid":"u1","postId":"0000000000000000001"}`,
		"bad uid":    `{"kind":"post_delete","uid":"a_b","postId":"0000000000000000001"}`,
		"bad post":   `{"kind":"post_delete","uid":"u1","postId":"12"}`,
	} {
		out, err := jobs.Handle(context.Background(), []byte(data))
		if err != nil || !strings.HasPrefix(out, "dropped:") {
			t.Errorf("%s: %q, %v; want dropped", name, out, err)
		}
	}
}
