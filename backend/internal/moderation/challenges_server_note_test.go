package moderation

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type noteStore struct{ responds int }

func (s *noteStore) CreateChallenge(context.Context, Challenge, ReviewerFilter) (Challenge, bool, error) {
	return Challenge{}, false, nil
}
func (s *noteStore) GetChallenge(context.Context, string) (Challenge, error) {
	return Challenge{}, nil
}
func (s *noteStore) RespondToChallenge(context.Context, string, string, string, bool, string, time.Time) (Challenge, error) {
	s.responds++
	return Challenge{}, nil
}
func (s *noteStore) VoteChallenge(context.Context, string, string, ChallengeVoteValue, time.Time) (Challenge, error) {
	return Challenge{}, nil
}
func (s *noteStore) GetPostModLog(context.Context, string, int, string) (ModLogPage, error) {
	return ModLogPage{}, nil
}

func (s *noteStore) ListPendingChallenges(context.Context, string, int) ([]Challenge, error) {
	return nil, nil
}

type allFlags struct{}

func (allFlags) Enabled(string, string) bool { return true }

// Audit L13: the author's response note is shown publicly, so it is bounded before it is stored.
func TestRespondToChallenge_NoteIsBounded(t *testing.T) {
	store := &noteStore{}
	s := NewChallengeServer(store, nil, allFlags{})
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "uid-author", SignInProvider: authn.SignInProviderGoogle})
	req := func(note string) *connect.Request[moderationv1.RespondToChallengeRequest] {
		return connect.NewRequest(&moderationv1.RespondToChallengeRequest{
			IdempotencyKey: "key-0123456789abcdef", ChallengeId: "1234567890123456789", ResponseNote: note,
		})
	}
	_, err := s.RespondToChallenge(ctx, req(strings.Repeat("x", maxChallengeNoteRunes+1)))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
		t.Fatalf("err = %v, want a validation error", err)
	}
	if store.responds != 0 {
		t.Fatal("an over-long note reached the store")
	}
	if _, err := s.RespondToChallenge(ctx, req(strings.Repeat("é", maxChallengeNoteRunes))); err != nil {
		t.Fatalf("a note at the limit was refused: %v", err)
	}
	if store.responds != 1 {
		t.Fatalf("store calls = %d, want 1", store.responds)
	}
}
