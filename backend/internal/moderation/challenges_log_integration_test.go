//go:build integration

package moderation

import (
	"context"
	"strings"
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
		if _, err := repo.CreateChallenge(ctx, Challenge{ID: id, PostID: post, PostAuthorID: "author", ChallengerID: "reader",
			CurrentLabel: posts.ContentLabelRumor, ProposedLabel: posts.ContentLabelFact, Status: ChallengeStatusOpen,
			Stage: ChallengeStageAuthorResponse, CreatedAt: now, UpdatedAt: now}); err != nil {
			t.Fatal(err)
		}
	}
	open("ch-1", at)
	if _, err := repo.RespondToChallenge(ctx, "ch-1", "author", false, " The notice is linked. ", at.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.ResolveChallengeByOperator(ctx, "ch-1", true, "secret note", at.Add(2*time.Hour)); err != nil {
		t.Fatal(err)
	}

	log, active, err := repo.GetPostModLog(ctx, post, 10)
	if err != nil || active != nil || len(log) != 3 {
		t.Fatalf("log = %+v active %v err %v", log, active, err)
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
	if _, active, _ := repo.GetPostModLog(ctx, post, 10); active == nil || active.ID != "ch-2" {
		t.Errorf("active = %+v", active)
	}
	if _, err := repo.RespondToChallenge(ctx, "ch-2", "author", true, "", at.Add(4*time.Hour)); err != nil {
		t.Fatal(err)
	}
	if log, _, _ = repo.GetPostModLog(ctx, post, 1); len(log) != 1 || log[0].DecidedBy != ModLogByAuthor || !log[0].LabelChanged {
		t.Errorf("accepted = %+v", log)
	}
}
