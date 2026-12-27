//go:build integration

package moderation

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

// The public log of a challenge, step by step: what was asked for, the author's own words, and who decided what. The
// operator's note stays on the challenge.
func TestPostModLog_StepsInPlainFacts(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	at := time.Date(2026, 12, 21, 9, 10, 0, 0, time.UTC)
	const post = "1000000000000000931"
	if _, err := c.Collection("posts").Doc(post).Set(ctx, map[string]any{"contentLabel": "RUMOR"}); err != nil {
		t.Fatal(err)
	}
	open := func(id string, now time.Time) {
		t.Helper()
		if _, _, err := repo.CreateChallenge(ctx, Challenge{ID: id, PostID: post, PostAuthorID: "author", ChallengerID: "reader",
			CurrentLabel: posts.ContentLabelRumor, ProposedLabel: posts.ContentLabelFact, Status: ChallengeStatusOpen,
			Stage: ChallengeStageAuthorResponse, CreatedAt: now, UpdatedAt: now}, nil); err != nil {
			t.Fatal(err)
		}
	}
	open("ch-1", at)
	if _, err := repo.RespondToChallenge(ctx, "ch-1", "author", "respond-key-0001", false, " The notice is linked. ", at.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.ResolveChallengeByOperator(ctx, "ch-1", true, "secret note", at.Add(2*time.Hour)); err != nil {
		t.Fatal(err)
	}

	page, err := repo.GetPostModLog(ctx, post, 10, "")
	log := page.Entries
	if err != nil || page.Active != nil || len(log) != 3 || page.Next != "" {
		t.Fatalf("log = %+v err %v", page, err)
	}
	if e := log[2]; e.Kind != ModLogKindChallengeOpened || e.Label != posts.ContentLabelFact || !e.CreatedAt.Equal(at) {
		t.Errorf("opened = %+v", e)
	}
	if e := log[1]; e.Kind != ModLogKindAuthorReplied || e.Text != "The notice is linked." {
		t.Errorf("replied = %+v", e)
	}
	if e := log[0]; e.Kind != ModLogKindChallengeResolved || e.Label != posts.ContentLabelFact || !e.LabelChanged ||
		e.DecidedBy != ModLogByModerator || e.UpholdVotes != 0 {
		t.Errorf("resolved = %+v", e)
	}
	for _, e := range log {
		if strings.Contains(e.toProto().String(), "secret") {
			t.Errorf("the operator's note is public: %+v", e)
		}
	}
	var stored Challenge
	if s, err := c.Collection(challengesCollection).Doc("ch-1").Get(ctx); err != nil || s.DataTo(&stored) != nil || stored.OperatorNote != "secret note" {
		t.Errorf("the note is lost: %+v %v", stored, err)
	}

	// Accepted by the author: decided at once, no reply entry. The open one is the active challenge.
	open("ch-2", at.Add(3*time.Hour))
	if page, _ := repo.GetPostModLog(ctx, post, 10, ""); page.Active == nil || page.Active.ID != "ch-2" {
		t.Errorf("active = %+v", page.Active)
	}
	if _, err := repo.RespondToChallenge(ctx, "ch-2", "author", "respond-key-0002", true, "", at.Add(4*time.Hour)); err != nil {
		t.Fatal(err)
	}
	if page, _ = repo.GetPostModLog(ctx, post, 1, ""); len(page.Entries) != 1 || page.Next != "" {
		t.Errorf("a page of one without a cursor key = %+v", page)
	}
	if log = page.Entries; len(log) != 1 || log[0].DecidedBy != ModLogByAuthor || !log[0].LabelChanged {
		t.Errorf("accepted = %+v", log)
	}
}

// One post has one open challenge, also when several arrive at once; the one that sent it again gets it back.
func TestCreateChallenge_OneOpenPerPostAndRetrySafe(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	at := time.Date(2026, 12, 21, 9, 10, 0, 0, time.UTC)
	const post = "1000000000000000932"
	make := func(i int) Challenge {
		return Challenge{ID: fmt.Sprintf("race-%d", i), PostID: post, PostAuthorID: "author", ChallengerID: fmt.Sprintf("reader-%d", i),
			IdempotencyKey: fmt.Sprintf("challenge-key-%05d", i), CurrentLabel: posts.ContentLabelRumor, ProposedLabel: posts.ContentLabelFact,
			Status: ChallengeStatusOpen, Stage: ChallengeStageAuthorResponse, CreatedAt: at, UpdatedAt: at}
	}
	const n = 6
	errs := [n]error{}
	var wg sync.WaitGroup
	for i := range n {
		wg.Go(func() { _, _, errs[i] = repo.CreateChallenge(ctx, make(i), nil) })
	}
	wg.Wait()
	won := -1
	for i, err := range errs {
		switch {
		case err == nil && won >= 0:
			t.Fatalf("challenges %d and %d are both open", won, i)
		case err == nil:
			won = i
		}
	}
	if won < 0 {
		t.Fatalf("none was opened: %v", errs)
	}
	again := make(won)
	again.ID = "race-again"
	got, replay, err := repo.CreateChallenge(ctx, again, nil)
	if err != nil || !replay || got.ID != make(won).ID {
		t.Fatalf("sent again: %q, %v; want %q back", got.ID, err, make(won).ID)
	}
}

// Each step can be sent again after a lost answer, also once the challenge is settled, and the label commits with it.
func TestChallenge_StepsAreReplayableAndAtomic(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c)).WithCursorKey([]byte("0123456789abcdef0123456789abcdef"))
	ctx := context.Background()
	at := time.Date(2026, 12, 21, 9, 10, 0, 0, time.UTC)
	const post = "1000000000000000933"
	if _, err := c.Collection("posts").Doc(post).Set(ctx, map[string]any{"contentLabel": "RUMOR"}); err != nil {
		t.Fatal(err)
	}
	for i, uid := range []string{"r1", "r2", "r3", "blocked"} {
		if err := repo.SyncReviewerPool(ctx, uid, 1.5+float64(i)/10, at); err != nil {
			t.Fatal(err)
		}
	}
	ch := Challenge{ID: "ch-r", PostID: post, PostAuthorID: "author", ChallengerID: "reader", IdempotencyKey: "challenge-key-00001",
		CurrentLabel: posts.ContentLabelRumor, ProposedLabel: posts.ContentLabelFact, Status: ChallengeStatusOpen,
		Stage: ChallengeStageAuthorResponse, CreatedAt: at, UpdatedAt: at}
	got, _, err := repo.CreateChallenge(ctx, ch, func(_ context.Context, uid string) (bool, error) { return uid != "blocked", nil })
	if err != nil || len(got.AssignedReviewers) != 3 || slices.Contains(got.AssignedReviewers, "blocked") {
		t.Fatalf("created = %+v, %v", got, err)
	}
	other := ch
	other.ID, other.ProposedLabel = "ch-other", posts.ContentLabelOpinion
	if _, _, err := repo.CreateChallenge(ctx, other, nil); err == nil || !strings.Contains(err.Error(), "idempotency key reused") {
		t.Errorf("the key with another label = %v", err)
	}
	for range 2 {
		if u, err := repo.RespondToChallenge(ctx, "ch-r", "author", "respond-key-0001", false, "no", at); err != nil || u.Stage != ChallengeStagePeerValidation {
			t.Fatalf("respond = %+v, %v", u, err)
		}
	}
	if _, err := repo.RespondToChallenge(ctx, "ch-r", "author", "respond-key-0002", true, "yes", at); err == nil {
		t.Error("a second, different response was taken")
	}
	for _, uid := range []string{"r1", "r2", "r3", "r3", "r1"} {
		if _, err := repo.VoteChallenge(ctx, "ch-r", uid, ChallengeVoteUphold, at.Add(time.Hour)); err != nil {
			t.Fatalf("%s: %v", uid, err)
		}
	}
	if _, err := repo.VoteChallenge(ctx, "ch-r", "r1", ChallengeVoteReject, at); err == nil {
		t.Error("a changed vote was taken")
	}
	settled, err := repo.GetChallenge(ctx, "ch-r")
	if err != nil || settled.UpholdVotes != 3 || settled.Status != ChallengeStatusUpheld {
		t.Fatalf("settled = %+v, %v", settled, err)
	}
	if s, err := c.Collection("posts").Doc(post).Get(ctx); err != nil || s.Data()["contentLabel"] != string(posts.ContentLabelFact) {
		t.Errorf("label = %v, %v", s.Data(), err)
	}
	if again, replay, err := repo.CreateChallenge(ctx, ch, nil); err != nil || !replay || again.Status != ChallengeStatusUpheld {
		t.Errorf("sent again once settled = %+v replay %v, %v", again, replay, err)
	}
	// Opened, replied, resolved: one entry each, two to a page.
	first, err := repo.GetPostModLog(ctx, post, 2, "")
	if err != nil || len(first.Entries) != 2 || first.Next == "" {
		t.Fatalf("first page = %+v, %v", first, err)
	}
	second, err := repo.GetPostModLog(ctx, post, 2, first.Next)
	if err != nil || len(second.Entries) != 1 || second.Next != "" || second.Entries[0].ID == first.Entries[1].ID {
		t.Errorf("second page = %+v, %v", second, err)
	}
	if _, err := repo.GetPostModLog(ctx, "1000000000000000934", 2, first.Next); !errors.Is(err, ErrBadPageToken) {
		t.Errorf("another post's token = %v", err)
	}
}
