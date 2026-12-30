//go:build integration

package posts

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const itTTL = 168 * time.Hour

// itMedia is a MediaAttacher over media/{id} docs: it reads them inside the transaction (as the real
// one does), requires the owner to match, and records any Attach call (a scheduled post must never attach).
type itMedia struct {
	client   *firestore.Client
	attached int
}

func (m *itMedia) LoadForPost(ctx context.Context, tx *firestore.Transaction, uid string, ids []string) (MediaClaim, error) {
	return m.LoadForSchedule(ctx, tx, uid, ids, "")
}

func (m *itMedia) LoadForSchedule(ctx context.Context, tx *firestore.Transaction, uid string, ids []string, scheduledID string) (MediaClaim, error) {
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		refs[i] = m.client.Collection("media").Doc(id)
	}
	snaps, err := tx.GetAll(refs)
	if err != nil {
		return nil, err
	}
	out := &itClaim{m: m}
	for i, s := range snaps {
		if !s.Exists() {
			return nil, ErrMediaNotReady
		}
		if owner, _ := s.DataAt("ownerId"); owner != uid {
			return nil, ErrMediaNotReady
		}
		reserved, _ := s.Data()["scheduledId"].(string)
		if reserved != scheduledID {
			return nil, ErrMediaNotReady
		}
		out.refs = append(out.refs, MediaRef{ID: ids[i], Width: 10, Height: 20, ContentType: itContentType(s)})
	}
	return out, nil
}

type itClaim struct {
	refs []MediaRef
	m    *itMedia
}

func (c *itClaim) ReserveSchedule(b store.Batch, id string) {
	for _, ref := range c.refs {
		b.Update(c.m.client.Collection("media").Doc(ref.ID), []firestore.Update{{Path: "scheduledId", Value: id}})
	}
}

func (c *itClaim) Refs() []MediaRef { return c.refs }
func (c *itClaim) HasGIF() bool {
	for _, r := range c.refs {
		if r.ContentType == "image/gif" {
			return true
		}
	}
	return false
}

// itContentType is the media doc's contentType (the real attacher copies it into the ref).
func itContentType(s *firestore.DocumentSnapshot) string {
	v, _ := s.DataAt("contentType")
	ct, _ := v.(string)
	return ct
}
func (c *itClaim) Attach(store.Batch, string) { c.m.attached++ }

type schedEnv struct {
	client *firestore.Client
	repo   *FirestoreRepo
	media  *itMedia
	quotas *quota.Store
}

func newSchedEnv(t *testing.T) *schedEnv {
	t.Helper()
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	media := &itMedia{client: client}
	quotas := quota.New(client)
	repo.SetWriters(WriteDeps{Quotas: quotas, Media: media})
	return &schedEnv{client: client, repo: repo, media: media, quotas: quotas}
}

func (e *schedEnv) seed(t *testing.T, p *ScheduledPost) {
	t.Helper()
	ref := e.client.Collection("users").Doc(p.UID).Collection("scheduled").Doc(p.ID)
	if _, err := ref.Set(context.Background(), toScheduledDoc(p)); err != nil {
		t.Fatalf("seed %s: %v", p.ID, err)
	}
}

func (e *schedEnv) raw(t *testing.T, uid, id string) map[string]any {
	t.Helper()
	snap, err := e.client.Collection("users").Doc(uid).Collection("scheduled").Doc(id).Get(context.Background())
	if err != nil {
		t.Fatalf("raw get: %v", err)
	}
	return snap.Data()
}

func (e *schedEnv) params(t *testing.T, uid string, n int, publishAt time.Time) ScheduledCreateParams {
	t.Helper()
	id, err := ScheduledID(uid, schedKeyFor(n))
	if err != nil {
		t.Fatal(err)
	}
	return ScheduledCreateParams{
		UID: uid, ID: id, PublishAt: publishAt, RequestHash: "hash", Now: schedNow, WindowCap: 3,
		Draft: ScheduledDraft{Text: "hello", ReplyPolicy: ReplyPolicyMentionedOnly, MadeWithAI: true},
	}
}

// TestScheduled_Integration_CreateAndReplay: the schedule transaction stores the documented shape, a repeat of the id is ErrScheduledExists with nothing written and the stored draft
// untouched (Create precondition), and there is no daily cap.
func TestScheduled_Integration_CreateAndReplay(t *testing.T) {
	e := newSchedEnv(t)
	p := e.params(t, "alice", 1, schedBase.Add(30*time.Second)) // not on a whole minute: stored truncated

	ctx := context.Background()
	got, err := e.repo.CreateScheduled(ctx, p)
	if err != nil {
		t.Fatalf("CreateScheduled: %v", err)
	}
	if !got.PublishAt.Equal(schedBase) || got.Status != ScheduledPending {
		t.Errorf("created = %+v, want PENDING at %v", got, schedBase)
	}

	raw := e.raw(t, "alice", p.ID)
	for _, absent := range []string{"expireAt", "failure", "postId"} {
		if _, has := raw[absent]; has {
			t.Errorf("a PENDING document must not carry %s: %v", absent, raw)
		}
	}
	draft, _ := raw["draft"].(map[string]any)
	if raw["status"] != "PENDING" || raw["schemaVersion"] != int64(1) || raw["attempts"] != int64(0) || raw["requestHash"] != "hash" ||
		draft["text"] != "hello" || draft["replyPolicy"] != "MENTIONED_ONLY" || draft["madeWithAi"] != true {
		t.Errorf("stored document = %v", raw)
	}
	if _, has := draft["paidPartnership"]; has {
		t.Errorf("a false disclosure label must be omitted: %v", draft)
	}

	read, err := e.repo.GetScheduled(context.Background(), "alice", p.ID)
	if err != nil || read.UpdateTime.IsZero() || read.Draft == nil || read.Draft.Text != "hello" || read.UID != "alice" {
		t.Fatalf("GetScheduled = %+v err=%v", read, err)
	}

	// A replay (same id, even with a different body) never overwrites.
	again := p
	again.Draft = ScheduledDraft{Text: "overwritten?"}
	rctx := context.Background()
	if _, err := e.repo.CreateScheduled(rctx, again); !errors.Is(err, ErrScheduledExists) {
		t.Fatalf("replay err = %v, want ErrScheduledExists", err)
	}
	if after := e.raw(t, "alice", p.ID); after["draft"].(map[string]any)["text"] != "hello" {
		t.Errorf("the replay changed the stored draft: %v", after)
	}

	t.Run("no daily cap", func(t *testing.T) {
		// A legacy quotas doc showing the old daily schedules quota used up no longer refuses the call.
		if _, err := e.client.Collection("quotas").Doc("alice").Set(context.Background(), map[string]any{"day": quota.Today(), "schedules": int64(50)}); err != nil {
			t.Fatal(err)
		}
		more := e.params(t, "alice", 2, schedBase.Add(time.Hour))
		if _, err := e.repo.CreateScheduled(context.Background(), more); err != nil {
			t.Fatalf("schedule past the old daily quota: %v", err)
		}
	})
}

// TestScheduled_Integration_CreateWithMedia: media are validated and copied with their alt texts, never
// attached; a missing or foreign image is ErrMediaNotReady with nothing written.
func TestScheduled_Integration_CreateWithMedia(t *testing.T) {
	e := newSchedEnv(t)
	ctx := context.Background()
	for _, m := range []struct{ id, owner string }{{"m1", "alice"}, {"m2", "alice"}, {"m3", "bob"}} {
		if _, err := e.client.Collection("media").Doc(m.id).Set(ctx, map[string]any{"ownerId": m.owner}); err != nil {
			t.Fatal(err)
		}
	}
	p := e.params(t, "alice", 1, schedBase)
	p.MediaIDs, p.MediaAlts = []string{"m1", "m2"}, []string{"first", ""}
	got, err := e.repo.CreateScheduled(context.Background(), p)
	if err != nil {
		t.Fatal(err)
	}
	if e.media.attached != 0 {
		t.Errorf("attached = %d, want 0 (reserved, not attached)", e.media.attached)
	}
	if len(got.Draft.Media) != 2 || got.Draft.Media[0].AltText != "first" || got.Draft.Media[0].URL != "" || got.Draft.Media[0].ThumbURL != "" {
		t.Errorf("draft media = %+v", got.Draft.Media)
	}
	stored, err := e.repo.GetScheduled(ctx, "alice", p.ID)
	if err != nil || len(stored.Draft.Media) != 2 || stored.Draft.Media[0].ID != "m1" || stored.Draft.Media[0].AltText != "first" {
		t.Fatalf("stored media = %+v err=%v", stored, err)
	}

	if _, err := e.repo.CreateScheduled(ctx, p); !errors.Is(err, ErrScheduledExists) {
		t.Errorf("same request should replay, got %v", err)
	}
	for name, ids := range map[string][]string{"already reserved": {"m1"}, "someone else's image": {"m3"}, "an unknown image": {"nope"}} {
		bad := e.params(t, "alice", 2, schedBase.Add(time.Hour))
		bad.MediaIDs = ids
		bctx := context.Background()
		if _, err := e.repo.CreateScheduled(bctx, bad); !errors.Is(err, ErrMediaNotReady) {
			t.Errorf("%s: err = %v, want ErrMediaNotReady", name, err)
		}
	}
}

// TestScheduled_Integration_ListPagination: PENDING and FAILED items interleaved by publishAt page across the status
// boundary in (publishAt, id) order, PUBLISHED and CANCELLED never appear, another user's items never appear, and a
// short page carries no token.
func TestScheduled_Integration_ListPagination(t *testing.T) {
	e := newSchedEnv(t)
	var want []string
	statuses := []ScheduledStatus{ScheduledPending, ScheduledFailed, ScheduledPublished, ScheduledPending, ScheduledCancelled, ScheduledFailed, ScheduledPending}
	for n, st := range statuses {
		p := newSched(t, "alice", n, st)
		e.seed(t, p)
		if st == ScheduledPending || st == ScheduledFailed {
			want = append(want, p.ID)
		}
	}
	// Two items share one publishAt: the id breaks the tie.
	t1, t2 := newSched(t, "alice", 100, ScheduledPending), newSched(t, "alice", 101, ScheduledFailed)
	t2.PublishAt = t1.PublishAt
	e.seed(t, t1)
	e.seed(t, t2)
	if t1.ID < t2.ID {
		want = append(want, t1.ID, t2.ID)
	} else {
		want = append(want, t2.ID, t1.ID)
	}
	e.seed(t, newSched(t, "bob", 0, ScheduledPending))

	var got []string
	token := ""
	for pages := 0; pages < 10; pages++ {
		ctx := context.Background()
		page, err := ListScheduledPage(ctx, e.repo, schedKey, "alice", 3, token, schedNow)
		if err != nil {
			t.Fatal(err)
		}
		for _, p := range page.Items {
			got = append(got, p.ID)
			if p.Status != ScheduledPending && p.Status != ScheduledFailed {
				t.Errorf("a %s item in the list", p.Status)
			}
		}
		if page.NextPageToken == "" {
			break
		}
		token = page.NextPageToken
	}
	if fmt.Sprint(got) != fmt.Sprint(want) {
		t.Errorf("listed %v\nwant   %v", got, want)
	}

	// A token from alice opens nothing for bob.
	first, _ := ListScheduledPage(context.Background(), e.repo, schedKey, "alice", 2, "", schedNow)
	if _, err := ListScheduledPage(context.Background(), e.repo, schedKey, "bob", 2, first.NextPageToken, schedNow); !errors.Is(err, ErrInvalidScheduledToken) {
		t.Errorf("foreign token: %v", err)
	}
	// An empty list is an empty page.
	if page, err := ListScheduledPage(context.Background(), e.repo, schedKey, "carol", 20, "", schedNow); err != nil || len(page.Items) != 0 || page.NextPageToken != "" {
		t.Errorf("empty list = %d items err=%v token=%q, want an empty page", len(page.Items), err, page.NextPageToken)
	}
}

// TestScheduled_Integration_Counts: the pending count stops at its limit, counts only the caller's PENDING items.
func TestScheduled_Integration_Counts(t *testing.T) {
	e := newSchedEnv(t)
	for n := 0; n < 5; n++ {
		e.seed(t, newSched(t, "alice", n, ScheduledPending))
	}
	e.seed(t, newSched(t, "alice", 20, ScheduledFailed))
	e.seed(t, newSched(t, "alice", 21, ScheduledPublished))
	e.seed(t, newSched(t, "bob", 0, ScheduledPending))

	for limit, want := range map[int]int64{26: 5, 5: 5, 3: 3, 1: 1} {
		got, err := e.repo.CountPending(context.Background(), "alice", limit)
		if err != nil || got != want {
			t.Errorf("CountPending(limit %d) = %d err=%v, want %d", limit, got, err, want)
		}
	}
}

// TestScheduled_Integration_WindowCap: the window count inside the schedule transaction covers +/-4 min inclusive and
// only PENDING items of the caller; a full window is ErrScheduledWindowFull with nothing written;
// windowQuery honours its limit.
func TestScheduled_Integration_WindowCap(t *testing.T) {
	e := newSchedEnv(t)
	w := newSched(t, "carol", 0, ScheduledPending).PublishAt // the centre
	offsets := []time.Duration{-5 * time.Minute, -4 * time.Minute, -time.Minute, 0, 4 * time.Minute, 5 * time.Minute}
	for i, off := range offsets {
		p := newSched(t, "carol", 50+i, ScheduledPending)
		p.PublishAt = w.Add(off)
		e.seed(t, p)
	}
	failedInside := newSched(t, "carol", 60, ScheduledFailed)
	failedInside.PublishAt = w
	e.seed(t, failedInside)
	otherUser := newSched(t, "dave", 61, ScheduledPending)
	otherUser.PublishAt = w
	e.seed(t, otherUser)
	// Four PENDING items of carol are inside [-4m, +4m]: -4, -1, 0, +4. The -5 and +5 items, the FAILED one and dave's are not.

	// The query stops at its limit (the transaction passes WindowCap+1).
	col := e.client.Collection("users").Doc("carol").Collection("scheduled")
	for limit, want := range map[int]int64{26: 4, 4: 4, 3: 3, 2: 2, 1: 1} {
		got, err := countQuery(context.Background(), windowQuery(col, w, limit), nil)
		if err != nil || got != want {
			t.Errorf("window count (limit %d) = %d err=%v, want %d", limit, got, err, want)
		}
	}

	try := func(n int, at time.Time, windowCap int) (*ScheduledPost, error) {
		p := e.params(t, "carol", n, at)
		p.WindowCap = windowCap
		return e.repo.CreateScheduled(context.Background(), p)
	}
	for _, windowCap := range []int{1, 2, 3, 4} {
		_, err := try(100+windowCap, w, windowCap)
		if !errors.Is(err, ErrScheduledWindowFull) {
			t.Errorf("cap %d with 4 inside: err = %v, want ErrScheduledWindowFull", windowCap, err)
		}
	}
	if _, err := e.repo.GetScheduled(context.Background(), "carol", e.params(t, "carol", 101, w).ID); !errors.Is(err, ErrScheduledNotFound) {
		t.Errorf("a rejected call stored a document: %v", err)
	}

	// Room: a window far away (nothing inside) and a cap above the four inside.
	for name, tc := range map[string]struct {
		n         int
		at        time.Time
		windowCap int
	}{"far away, cap 1": {110, w.Add(24 * time.Hour), 1}, "four inside, cap 5": {111, w, 5}} {
		_, err := try(tc.n, tc.at, tc.windowCap)
		if err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}

	// A window cap below 1 is refused, never read as "no cap".
	if _, err := try(120, w.Add(48*time.Hour), 0); err == nil || errors.Is(err, ErrScheduledWindowFull) {
		t.Errorf("cap 0: err = %v, want a configuration error", err)
	}
}

// TestScheduled_Integration_WindowFullByTheSameKey: a full window that holds the document of this very id is a
// replay (ErrScheduledExists), not a full window; that is what a duplicate of a call that just committed finds when it
// retries after the winner's commit, with the window at its cap.
func TestScheduled_Integration_WindowFullByTheSameKey(t *testing.T) {
	e := newSchedEnv(t)
	at := newSched(t, "carol", 0, ScheduledPending).PublishAt
	for n := 0; n < 2; n++ {
		p := newSched(t, "carol", n, ScheduledPending)
		p.PublishAt = at
		e.seed(t, p)
	}
	mine := e.params(t, "carol", 9, at)
	winner := newSched(t, "carol", 9, ScheduledPending)
	winner.ID, winner.PublishAt = mine.ID, at
	e.seed(t, winner)

	if _, err := e.repo.CreateScheduled(context.Background(), mine); !errors.Is(err, ErrScheduledExists) {
		t.Fatalf("err = %v, want ErrScheduledExists", err)
	}
}

// TestScheduled_Integration_WindowCapIsEvaluatedPerAttempt drives the real transaction through a retry. The attemptHook
// runs at the start of every attempt: on attempt 1 a concurrent winner commits into the window and the attempt is aborted
// (ABORTED, as a conflicting commit would); attempt 2 must count the winner and reject, with nothing written. A window
// check made once before the transaction would not see the winner and would store a 4th item. (Emulator behaviour: an
// attempt that has counted the window blocks a write into it until the attempt ends, "Transaction lock timeout", so the
// winner has to commit before the attempt's reads. Dev and prod run Firestore in OPTIMISTIC mode, where the loser is
// instead rejected ABORTED at commit; this test does not prove that path, only that every attempt counts afresh.)
func TestScheduled_Integration_WindowCapIsEvaluatedPerAttempt(t *testing.T) {
	e := newSchedEnv(t)
	at := newSched(t, "carol", 0, ScheduledPending).PublishAt
	for n := 0; n < 2; n++ {
		p := newSched(t, "carol", n, ScheduledPending)
		p.PublishAt = at
		e.seed(t, p)
	}
	mine := e.params(t, "carol", 9, at)

	t.Run("a winner commits between the attempts", func(t *testing.T) {
		var attempts []int
		e.repo.attemptHook = func(attempt int, id string) error {
			attempts = append(attempts, attempt)
			if id != mine.ID {
				t.Errorf("hook id = %s, want the scheduled id", id)
			}
			if attempt == 1 {
				w := newSched(t, "carol", 30, ScheduledPending)
				w.PublishAt = at
				e.seed(t, w)
				return status.Error(codes.Aborted, "conflict")
			}
			return nil
		}
		ctx := context.Background()
		if _, err := e.repo.CreateScheduled(ctx, mine); !errors.Is(err, ErrScheduledWindowFull) {
			t.Fatalf("err = %v, want ErrScheduledWindowFull from the retried attempt", err)
		}
		if fmt.Sprint(attempts) != "[1 2]" {
			t.Errorf("attempts = %v, want [1 2]", attempts)
		}
		// attempt 1 aborted before its first read; attempt 2: quotas + count + the document of this id.
		if _, err := e.repo.GetScheduled(context.Background(), "carol", mine.ID); !errors.Is(err, ErrScheduledNotFound) {
			t.Errorf("the loser stored a document: %v", err)
		}
	})

	t.Run("control: an abort without a winner is retried and succeeds", func(t *testing.T) {
		e.repo.attemptHook = func(attempt int, _ string) error {
			if attempt == 1 {
				return status.Error(codes.Aborted, "conflict")
			}
			return nil
		}
		// 3 items sit in the window now (2 seeded + the winner above), so use a quiet minute.
		quiet := e.params(t, "carol", 10, at.Add(6*time.Hour))
		ctx := context.Background()
		if _, err := e.repo.CreateScheduled(ctx, quiet); err != nil {
			t.Fatalf("err = %v, want success on the retried attempt", err)
		}
	})
	e.repo.attemptHook = nil
}

// TestScheduled_Integration_Cancel: PENDING and FAILED become CANCELLED, clearing the draft;
// PUBLISHED and CANCELLED are returned unchanged; another user's id is not found.
func TestScheduled_Integration_Cancel(t *testing.T) {
	e := newSchedEnv(t)
	pending, failed, published := newSched(t, "alice", 1, ScheduledPending), newSched(t, "alice", 2, ScheduledFailed), newSched(t, "alice", 3, ScheduledPublished)
	failed.Failure = FailureMediaUnavailable
	published.PostID = "1234567890123456789"
	for _, p := range []*ScheduledPost{pending, failed, published} {
		e.seed(t, p)
	}

	for _, p := range []*ScheduledPost{pending, failed} {
		got, changed, err := e.repo.CancelScheduled(context.Background(), "alice", p.ID, schedNow, itTTL)
		if err != nil || !changed || got.Status != ScheduledCancelled || got.Draft != nil {
			t.Fatalf("cancel %s = %+v changed=%v err=%v", p.Status, got, changed, err)
		}
		raw := e.raw(t, "alice", p.ID)
		exp, _ := raw["expireAt"].(time.Time)
		if _, has := raw["draft"]; has || raw["status"] != "CANCELLED" || !exp.Equal(schedNow.Add(itTTL)) || raw["requestHash"] != "h" {
			t.Errorf("stored after cancel = %v", raw)
		}
	}
	if raw := e.raw(t, "alice", failed.ID); raw["failure"] != "MEDIA_UNAVAILABLE" {
		t.Errorf("a dismissed FAILED item keeps its failure: %v", raw)
	}

	for name, id := range map[string]string{"already cancelled": pending.ID, "published (too late)": published.ID} {
		got, changed, err := e.repo.CancelScheduled(context.Background(), "alice", id, schedNow.Add(time.Hour), itTTL)
		if err != nil || changed {
			t.Errorf("%s: changed=%v err=%v, want unchanged", name, changed, err)
		}
		if got.Draft != nil {
			t.Errorf("%s: the draft came back", name)
		}
	}
	if got, _, _ := e.repo.CancelScheduled(context.Background(), "alice", published.ID, schedNow, itTTL); got.Status != ScheduledPublished || got.PostID != published.PostID {
		t.Errorf("a cancel of a PUBLISHED item must report PUBLISHED with its post: %+v", got)
	}

	if _, _, err := e.repo.CancelScheduled(context.Background(), "bob", pending.ID, schedNow, itTTL); !errors.Is(err, ErrScheduledNotFound) {
		t.Errorf("another user's id: %v, want ErrScheduledNotFound", err)
	}
	missing, _ := ScheduledID("alice", schedKeyFor(999))
	if _, _, err := e.repo.CancelScheduled(context.Background(), "alice", missing, schedNow, itTTL); !errors.Is(err, ErrScheduledNotFound) {
		t.Errorf("unknown id: %v", err)
	}
	if _, _, err := e.repo.CancelScheduled(context.Background(), "alice", "../users/bob", schedNow, itTTL); !errors.Is(err, ErrInvalidScheduledID) {
		t.Errorf("malformed id: %v", err)
	}
	if _, _, err := e.repo.CancelScheduled(context.Background(), "a/b", pending.ID, schedNow, itTTL); !errors.Is(err, ErrInvalidScheduledID) {
		t.Errorf("malformed uid: %v", err)
	}
	if _, err := e.client.Collection("users").Doc("alice").Collection("scheduled").Doc(missing).Get(context.Background()); err == nil {
		t.Error("a cancel of an unknown id created a document")
	}
}

// TestScheduled_Integration_Transitions: sweep-side writes are conditional on the snapshot they were read from. A
// stale reference, a document that moved on, or one the eraser deleted yields applied=false and writes nothing, and
// nothing is ever recreated.
func TestScheduled_Integration_Transitions(t *testing.T) {
	e := newSchedEnv(t)
	ctx := context.Background()
	mk := func(n int) *ScheduledPost {
		p := newSched(t, "alice", n, ScheduledPending)
		e.seed(t, p)
		got, err := e.repo.GetScheduled(ctx, "alice", p.ID)
		if err != nil {
			t.Fatal(err)
		}
		return got
	}

	t.Run("fail clears the draft and stamps the ttl", func(t *testing.T) {
		p := mk(1)
		wctx := context.Background()
		next, applied, err := e.repo.TransitionScheduled(wctx, p.Ref(), ScheduledTransition{To: ScheduledFailed, Failure: FailureExpired}, schedNow, itTTL)
		if err != nil || !applied || next.UpdateTime.IsZero() || next.UpdateTime.Equal(p.UpdateTime) {
			t.Fatalf("applied=%v err=%v next=%+v", applied, err, next)
		}
		raw := e.raw(t, "alice", p.ID)
		exp, _ := raw["expireAt"].(time.Time)
		if raw["status"] != "FAILED" || raw["failure"] != "EXPIRED" || raw["draft"] != nil || !exp.Equal(schedNow.Add(itTTL)) {
			t.Errorf("stored = %v", raw)
		}
		// The old reference is now stale: a second write with it is a no-op.
		if _, again, err := e.repo.TransitionScheduled(ctx, p.Ref(), ScheduledTransition{To: ScheduledCancelled}, schedNow, itTTL); err != nil || again {
			t.Errorf("stale reference applied=%v err=%v, want false", again, err)
		}
		// The new reference is current.
		if _, ok, err := e.repo.TransitionScheduled(ctx, next, ScheduledTransition{To: ScheduledCancelled}, schedNow, itTTL); err != nil || !ok {
			t.Errorf("current reference applied=%v err=%v, want true", ok, err)
		}
	})

	t.Run("needs-Plus keeps the text until it is dismissed", func(t *testing.T) {
		p := mk(7)
		if len(p.Draft.Media) == 0 {
			t.Fatal("the seeded draft has no media to lose")
		}
		tr := ScheduledTransition{To: ScheduledFailed, Failure: FailureNeedsPlus, KeepText: p.Draft.Text}
		if _, ok, err := e.repo.TransitionScheduled(ctx, p.Ref(), tr, schedNow, itTTL); err != nil || !ok {
			t.Fatalf("applied=%v err=%v", ok, err)
		}
		raw := e.raw(t, "alice", p.ID)
		draft, _ := raw["draft"].(map[string]any)
		exp, _ := raw["expireAt"].(time.Time)
		if len(draft) != 1 || draft["text"] != p.Draft.Text || raw["failure"] != "NEEDS_PLUS" || !exp.Equal(schedNow.Add(itTTL)) {
			t.Errorf("stored = %v", raw)
		}
		listed, err := e.repo.ListScheduled(ctx, "alice", nil, MaxLimit)
		if err != nil {
			t.Fatal(err)
		}
		found := false
		for _, it := range listed {
			if it.ID == p.ID {
				found = it.Draft != nil && it.Draft.Text == p.Draft.Text && len(it.Draft.Media) == 0
			}
		}
		if !found {
			t.Error("the list does not return the kept text")
		}
		if _, changed, err := e.repo.CancelScheduled(ctx, "alice", p.ID, schedNow, itTTL); err != nil || !changed {
			t.Fatalf("dismiss: changed=%v err=%v", changed, err)
		}
		if raw := e.raw(t, "alice", p.ID); raw["draft"] != nil || raw["status"] != "CANCELLED" {
			t.Errorf("dismissed = %v, want the text gone", raw)
		}
	})

	t.Run("published clears the draft and sets the post id", func(t *testing.T) {
		p := mk(2)
		if _, ok, err := e.repo.TransitionScheduled(ctx, p.Ref(), ScheduledTransition{To: ScheduledPublished, PostID: "1234567890123456789"}, schedNow, itTTL); err != nil || !ok {
			t.Fatalf("applied=%v err=%v", ok, err)
		}
		raw := e.raw(t, "alice", p.ID)
		if _, has := raw["draft"]; has || raw["postId"] != "1234567890123456789" || raw["status"] != "PUBLISHED" {
			t.Errorf("stored = %v", raw)
		}
	})

	t.Run("attempts", func(t *testing.T) {
		p := mk(3)
		cur := p.Ref()
		for i := 1; i <= 2; i++ {
			next, ok, err := e.repo.BumpScheduledAttempts(ctx, cur, schedNow)
			if err != nil || !ok {
				t.Fatalf("bump %d: applied=%v err=%v", i, ok, err)
			}
			cur = next
			if got, _ := e.repo.GetScheduled(ctx, "alice", p.ID); got.Attempts != i || got.Status != ScheduledPending || got.Draft == nil {
				t.Errorf("after bump %d: %+v", i, got)
			}
		}
		if _, ok, _ := e.repo.BumpScheduledAttempts(ctx, p.Ref(), schedNow); ok {
			t.Error("a bump through a stale reference was applied")
		}
		// FAILED after the attempts limit goes through the fresh reference the bump returned.
		if _, ok, err := e.repo.TransitionScheduled(ctx, cur, ScheduledTransition{To: ScheduledFailed, Failure: FailureInternal}, schedNow, itTTL); err != nil || !ok {
			t.Errorf("fail after bumps: applied=%v err=%v", ok, err)
		}
	})

	t.Run("a document the eraser deleted is not recreated", func(t *testing.T) {
		p := mk(4)
		ref := p.Ref()
		if _, err := e.repo.PurgeScheduledPage(ctx, "alice"); err != nil {
			t.Fatal(err)
		}
		for name, run := range map[string]func() (bool, error){
			"transition": func() (bool, error) {
				_, ok, err := e.repo.TransitionScheduled(ctx, ref, ScheduledTransition{To: ScheduledFailed, Failure: FailureInternal}, schedNow, itTTL)
				return ok, err
			},
			"bump": func() (bool, error) { _, ok, err := e.repo.BumpScheduledAttempts(ctx, ref, schedNow); return ok, err },
		} {
			if ok, err := run(); err != nil || ok {
				t.Errorf("%s after the eraser: applied=%v err=%v, want false and no error", name, ok, err)
			}
		}
		if _, err := e.repo.GetScheduled(ctx, "alice", p.ID); !errors.Is(err, ErrScheduledNotFound) {
			t.Errorf("the eraser's document came back: %v", err)
		}
		if _, _, err := e.repo.CancelScheduled(ctx, "alice", p.ID, schedNow, itTTL); !errors.Is(err, ErrScheduledNotFound) {
			t.Errorf("cancel after the eraser: %v", err)
		}
	})

	t.Run("invalid inputs", func(t *testing.T) {
		p := mk(5)
		if _, _, err := e.repo.TransitionScheduled(ctx, ScheduledRef{UID: "alice", ID: p.ID}, ScheduledTransition{To: ScheduledCancelled}, schedNow, itTTL); err == nil {
			t.Error("a reference without an update time was accepted")
		}
		if _, _, err := e.repo.TransitionScheduled(ctx, p.Ref(), ScheduledTransition{To: ScheduledPublished}, schedNow, itTTL); !errors.Is(err, errScheduledTransition) {
			t.Errorf("PUBLISHED without a post id: %v", err)
		}
	})

	t.Run("inside the publish transaction", func(t *testing.T) {
		p := mk(6)
		run := func() (*ScheduledPost, error) {
			var seen *ScheduledPost
			_, err := store.RunTransaction(ctx, e.client, func(ctx context.Context, tx *firestore.Transaction) error {
				cur, err := e.repo.GetScheduledInTx(ctx, tx, "alice", p.ID)
				if err != nil {
					return err
				}
				seen = cur
				if cur.Status != ScheduledPending {
					return nil // the publish transaction ends here: another run, a cancel or the eraser won
				}
				b := store.NewFirestoreTxBatch(tx)
				if err := e.repo.StageScheduledTransition(b, "alice", p.ID, ScheduledTransition{To: ScheduledPublished, PostID: "1234567890123456789"}, schedNow, itTTL); err != nil {
					return err
				}
				return b.Err()
			})
			return seen, err
		}
		first, err := run()
		if err != nil || first.Status != ScheduledPending {
			t.Fatalf("first run: %+v %v", first, err)
		}
		second, err := run()
		if err != nil || second.Status != ScheduledPublished || second.Draft != nil || second.PostID != "1234567890123456789" {
			t.Fatalf("second run saw %+v %v, want PUBLISHED without a draft", second, err)
		}
		missing, _ := ScheduledID("alice", schedKeyFor(998))
		_, err = store.RunTransaction(ctx, e.client, func(ctx context.Context, tx *firestore.Transaction) error {
			_, err := e.repo.GetScheduledInTx(ctx, tx, "alice", missing)
			return err
		})
		if !errors.Is(err, ErrScheduledNotFound) {
			t.Errorf("unknown id in a transaction: %v", err)
		}
	})
}

// TestScheduled_Integration_DueQuery: the collection-group query returns PENDING documents due at or before now in
// (publishAt, path) order, carries the UpdateTime for preconditions, takes the uid from the path, and skips every
// result whose path is not exactly users/{uid}/scheduled/{32 hex}.
func TestScheduled_Integration_DueQuery(t *testing.T) {
	e := newSchedEnv(t)
	ctx := context.Background()
	now := schedBase.Add(10 * time.Minute)

	for _, c := range []struct {
		uid string
		n   int
	}{{"alice", 3}, {"bob", 1}, {"alice", 2}, {"carol", 5}} {
		p := newSched(t, c.uid, c.n, ScheduledPending)
		e.seed(t, p)
	}
	// Not due, or not PENDING: never returned.
	e.seed(t, newSched(t, "alice", 30, ScheduledPending)) // publishAt in the future
	e.seed(t, newSched(t, "alice", 4, ScheduledPublished))
	e.seed(t, newSched(t, "bob", 5, ScheduledFailed))
	e.seed(t, newSched(t, "bob", 6, ScheduledCancelled))
	// Misplaced documents that match the filters: all must be skipped by the path-shape check.
	hex := "0123456789abcdef0123456789abcdef"
	bad := []string{
		"users/alice/scheduled/not-a-scheduled-id",
		"other/x/scheduled/" + hex,
		"users/alice/scheduled/" + hex + "/scheduled/" + hex,
		"users/alice/folder/sub/scheduled/" + hex,
	}
	for _, path := range bad {
		doc := toScheduledDoc(newSched(t, "alice", 1, ScheduledPending))
		if _, err := e.client.Doc(path).Set(ctx, doc); err != nil {
			t.Fatalf("seed %s: %v", path, err)
		}
	}

	dctx := context.Background()
	page, err := e.repo.DueScheduled(dctx, now, 50, nil)
	if err != nil {
		t.Fatal(err)
	}
	if page.SkippedBadPath != len(bad) || page.Undecodable != 0 || page.Next != nil {
		t.Errorf("skipped %d (want %d), undecodable %d, next %v", page.SkippedBadPath, len(bad), page.Undecodable, page.Next)
	}
	// 4 valid + 4 misplaced results, read once each.
	var gotUIDs []string
	prev := time.Time{}
	for _, p := range page.Items {
		gotUIDs = append(gotUIDs, p.UID)
		if p.UpdateTime.IsZero() || p.Status != ScheduledPending || p.PublishAt.After(now) || p.PublishAt.Before(prev) || !ValidScheduledID(p.ID) {
			t.Errorf("bad item %+v", p)
		}
		prev = p.PublishAt
	}
	if len(page.Items) != 4 {
		t.Fatalf("items = %v, want 4 valid ones", gotUIDs)
	}
	for _, p := range page.Items {
		if p.UID == "" || p.Draft == nil {
			t.Errorf("item without uid or draft: %+v", p)
		}
	}

	t.Run("paging resumes after the last raw result", func(t *testing.T) {
		var ids []string
		var cursor *ScheduledDueCursor
		pages := 0
		skipped := 0
		for {
			pg, err := e.repo.DueScheduled(ctx, now, 3, cursor)
			if err != nil {
				t.Fatal(err)
			}
			pages++
			skipped += pg.SkippedBadPath
			for _, p := range pg.Items {
				ids = append(ids, p.ID)
			}
			if pg.Next == nil {
				break
			}
			cursor = pg.Next
			if pages > 10 {
				t.Fatal("paging does not terminate")
			}
		}
		seen := map[string]bool{}
		for _, id := range ids {
			if seen[id] {
				t.Errorf("%s returned twice across pages", id)
			}
			seen[id] = true
		}
		if len(ids) != 4 || skipped != len(bad) {
			t.Errorf("paged items = %d (want 4), skipped = %d (want %d)", len(ids), skipped, len(bad))
		}
	})

	t.Run("a precondition write through a due item", func(t *testing.T) {
		item := page.Items[0]
		if _, ok, err := e.repo.TransitionScheduled(ctx, item.Ref(), ScheduledTransition{To: ScheduledFailed, Failure: FailureExpired}, schedNow, itTTL); err != nil || !ok {
			t.Fatalf("applied=%v err=%v", ok, err)
		}
		again, err := e.repo.DueScheduled(ctx, now, 50, nil)
		if err != nil || len(again.Items) != 3 {
			t.Errorf("after failing one item: %d items err=%v, want 3", len(again.Items), err)
		}
	})
}

// TestScheduled_Integration_EraseAndExport: the export lists every document with the draft where one is held; the
// eraser deletes the owner's documents only, in pages, and the same call on an empty account is done.
func TestScheduled_Integration_EraseAndExport(t *testing.T) {
	e := newSchedEnv(t)
	ctx := context.Background()
	pending, failed := newSched(t, "alice", 1, ScheduledPending), newSched(t, "alice", 2, ScheduledFailed)
	failed.Failure = FailureInvalidContent
	published, cancelled := newSched(t, "alice", 3, ScheduledPublished), newSched(t, "alice", 4, ScheduledCancelled)
	published.PostID = "1234567890123456789"
	bobs := newSched(t, "bob", 1, ScheduledPending)
	for _, p := range []*ScheduledPost{pending, failed, published, cancelled, bobs} {
		e.seed(t, p)
	}

	var buf bytes.Buffer
	xctx := context.Background()
	if err := NewScheduledExporter(e.repo).ExportUser(xctx, "alice", &buf); err != nil {
		t.Fatal(err)
	}
	var out struct {
		UserID    string `json:"userId"`
		Scheduled []struct {
			ID     string         `json:"id"`
			Status string         `json:"status"`
			Draft  map[string]any `json:"draft"`
			PostID string         `json:"postId"`
		} `json:"scheduled"`
	}
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil || out.UserID != "alice" || len(out.Scheduled) != 4 {
		t.Fatalf("export = %s err=%v", buf.String(), err)
	}
	for _, it := range out.Scheduled {
		wantDraft := it.Status == "PENDING" || it.Status == "FAILED"
		if (it.Draft != nil) != wantDraft {
			t.Errorf("%s item: draft present = %v, want %v", it.Status, it.Draft != nil, wantDraft)
		}
		if wantDraft && it.Draft["text"] == "" {
			t.Errorf("%s item lost its draft text", it.Status)
		}
	}

	eraser := NewScheduledEraser(e.repo)
	cp, done, err := eraser.PurgeUser(ctx, "alice", ScheduledCheckpoint{})
	if err != nil || !done || cp.Deleted != 4 {
		t.Fatalf("erase = %+v done=%v err=%v, want 4 deleted and done", cp, done, err)
	}
	if _, err := e.repo.GetScheduled(ctx, "alice", pending.ID); !errors.Is(err, ErrScheduledNotFound) {
		t.Errorf("alice's document survived: %v", err)
	}
	if _, err := e.repo.GetScheduled(ctx, "bob", bobs.ID); err != nil {
		t.Errorf("bob's document was erased: %v", err)
	}
	// An empty account: done with nothing deleted.
	if cp, done, err := eraser.PurgeUser(ctx, "alice", ScheduledCheckpoint{}); err != nil || !done || cp.Deleted != 0 {
		t.Errorf("erase of an empty account = %+v done=%v err=%v", cp, done, err)
	}
	// The export of an erased account is a valid empty section.
	buf.Reset()
	if err := NewScheduledExporter(e.repo).ExportUser(ctx, "alice", &buf); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil || len(out.Scheduled) != 0 {
		t.Errorf("export after erase = %s err=%v", buf.String(), err)
	}
}

// TestScheduled_Integration_GIFRefused: a draft naming a GIF is ErrGifNotSchedulable with nothing written; the daily schedule count is not charged.
func TestScheduled_Integration_GIFRefused(t *testing.T) {
	e := newSchedEnv(t)
	ctx := context.Background()
	if _, err := e.client.Collection("media").Doc("g1").Set(ctx, map[string]any{"ownerId": "alice", "contentType": "image/gif"}); err != nil {
		t.Fatal(err)
	}
	p := e.params(t, "alice", 1, schedBase)
	p.MediaIDs = []string{"g1"}
	if _, err := e.repo.CreateScheduled(ctx, p); !errors.Is(err, ErrGifNotSchedulable) {
		t.Fatalf("err = %v, want ErrGifNotSchedulable", err)
	}
}
