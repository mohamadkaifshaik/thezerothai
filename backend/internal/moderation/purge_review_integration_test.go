//go:build integration

package moderation

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// Every case that is resolved scores its reporters, whatever the flags say, so the score and the reviewer place go with the
// account, and a challenge keeps its decision but no longer names the account as challenger, author, reviewer or voter.
func TestPurgeReporter_ErasesScoresAndChallengeNames(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, nil)
	ctx := context.Background()
	at := time.Date(2026, 12, 31, 9, 0, 0, 0, time.UTC)
	for _, uid := range []string{"u-gone", "u-stays"} {
		if err := repo.UpdateReporterOutcome(ctx, uid, true, at); err != nil {
			t.Fatal(err)
		}
		if err := repo.SyncReviewerPool(ctx, uid, 1.1, at); err != nil {
			t.Fatal(err)
		}
	}
	col := c.Collection(challengesCollection)
	challenge := func(id, author, challenger string, stage ChallengeStage, reviewers ...string) {
		t.Helper()
		if _, err := col.Doc(id).Set(ctx, Challenge{PostID: "1000000000000000941", PostAuthorID: author, ChallengerID: challenger,
			AuthorResponse: "words of " + author, Status: ChallengeStatusOpen, Stage: stage, AssignedReviewers: reviewers, CreatedAt: at, UpdatedAt: at}); err != nil {
			t.Fatal(err)
		}
	}
	challenge("asked", "u-stays", "u-gone", ChallengeStageAuthorResponse, "r1", "r2", "r3")
	challenge("wrote", "u-gone", "u-stays", ChallengeStageOperatorReview, "r1", "r2", "r3")
	challenge("enough", "u-stays", "x", ChallengeStagePeerValidation, "r1", "r2", "r3", "u-gone")
	challenge("short", "u-stays", "x", ChallengeStagePeerValidation, "r1", "r2", "u-gone")
	if _, err := repo.VoteChallenge(ctx, "enough", "u-gone", ChallengeVoteUphold, at); err != nil {
		t.Fatal(err)
	}

	for range 2 { // a second run finds nothing left to do
		if _, done, err := repo.PurgeReporter(ctx, "u-gone", Checkpoint{}); err != nil || !done {
			t.Fatalf("purge: done=%v err=%v", done, err)
		}
	}

	for _, ref := range []*firestore.DocumentRef{
		c.Collection(reporterStatsCollection).Doc("u-gone"), c.Collection(reviewersCollection).Doc("u-gone"),
		col.Doc("enough").Collection(votesSubcollection).Doc("u-gone"),
	} {
		if _, err := ref.Get(ctx); status.Code(err) != codes.NotFound {
			t.Errorf("%s survived the account: %v", ref.Path, err)
		}
	}
	for _, name := range []string{reporterStatsCollection, reviewersCollection} {
		if _, err := c.Collection(name).Doc("u-stays").Get(ctx); err != nil {
			t.Errorf("%s of another account is gone: %v", name, err)
		}
	}
	docs, err := col.Documents(ctx).GetAll()
	if err != nil || len(docs) != 4 {
		t.Fatalf("%d challenges, %v; the records must stay", len(docs), err)
	}
	for _, d := range docs {
		if strings.Contains(fmt.Sprint(d.Data()), "u-gone") {
			t.Errorf("challenge %s still names the account: %v", d.Ref.ID, d.Data())
		}
	}
	if ch, _ := repo.GetChallenge(ctx, "enough"); ch.Stage != ChallengeStagePeerValidation || ch.UpholdVotes != 1 {
		t.Errorf("enough reviewers left: %+v, want the vote kept and the panel to go on", ch)
	}
	if ch, _ := repo.GetChallenge(ctx, "short"); ch.Stage != ChallengeStageOperatorReview {
		t.Errorf("too few reviewers left: stage %s, want an operator to decide", ch.Stage)
	}
}
