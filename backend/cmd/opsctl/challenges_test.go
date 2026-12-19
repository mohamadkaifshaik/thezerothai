package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

type fakeChallengeOp struct {
	items   []moderation.Challenge
	gotID   string
	gotUp   bool
	gotNote string
}

func (f *fakeChallengeOp) ListOperatorChallenges(_ context.Context, _ int) ([]moderation.Challenge, error) {
	return f.items, nil
}

func (f *fakeChallengeOp) ResolveChallengeByOperator(_ context.Context, id string, upheld bool, note string, now time.Time) (moderation.Challenge, error) {
	f.gotID = id
	f.gotUp = upheld
	f.gotNote = note
	st := moderation.ChallengeStatusRejected
	if upheld {
		st = moderation.ChallengeStatusUpheld
	}
	return moderation.Challenge{
		ID:     id,
		PostID: "post-1",
		Status: st,
		Stage:  moderation.ChallengeStageClosed,
	}, nil
}

func TestChallengesCommand_ListAndResolve(t *testing.T) {
	now := func() time.Time { return time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC) }
	fake := &fakeChallengeOp{
		items: []moderation.Challenge{
			{
				ID:            "ch-1",
				PostID:        "post-1",
				CurrentLabel:  posts.ContentLabelFact,
				ProposedLabel: posts.ContentLabelRumor,
				Stage:         moderation.ChallengeStageOperatorReview,
				Status:        moderation.ChallengeStatusOpen,
				UpholdVotes:   1,
				RejectVotes:   1,
				EvidenceLinks: []string{"https://example.org/proof"},
				CreatedAt:     now(),
			},
		},
	}
	open := func(context.Context, string) (*backends, error) {
		return &backends{challenges: fake, close: func() {}}, nil
	}

	var out, errOut bytes.Buffer
	code := run(context.Background(), []string{"challenges", "list", "--project", "dzeroth-dev"}, strings.NewReader(""), &out, &errOut, open, now)
	if code != 0 {
		t.Fatalf("list exit=%d stderr=%s", code, errOut.String())
	}
	if !strings.Contains(out.String(), "id=ch-1") || !strings.Contains(out.String(), "operator_queue: 1 challenge(s)") {
		t.Fatalf("unexpected list output: %s", out.String())
	}

	out.Reset()
	errOut.Reset()
	code = run(context.Background(), []string{"challenges", "resolve", "--project", "dzeroth-dev", "--id", "ch-1", "--resolution", "UPHELD", "--note", "verified"}, strings.NewReader(""), &out, &errOut, open, now)
	if code != 0 {
		t.Fatalf("resolve exit=%d stderr=%s", code, errOut.String())
	}
	if fake.gotID != "ch-1" || !fake.gotUp || fake.gotNote != "verified" {
		t.Fatalf("unexpected resolve args: %+v", fake)
	}
	if !strings.Contains(out.String(), "status=UPHELD") {
		t.Fatalf("unexpected resolve output: %s", out.String())
	}
}
